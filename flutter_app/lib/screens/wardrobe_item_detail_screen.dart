import 'package:flutter/material.dart';

import '../logic/outfit_matcher.dart';
import '../logic/rule_based_recommender.dart';
import '../models/wardrobe.dart';
import '../services/wardrobe_service.dart';
import '../state/outfit_store.dart';
import '../state/wardrobe_store.dart';
import '../state/wardrobe_sync.dart';
import '../theme/app_theme.dart';
import '../widgets/placeholder_image.dart';
import '../widgets/note.dart';
import '../widgets/app_snackbar.dart';

/// Detail of one wardrobe item plus the pieces it pairs with.
///
/// The ranking comes from [outfitFor] (color harmony, formality, occasion);
/// saving the suggestion writes a row through the outfit backend. Editing
/// upserts the same id; deleting is refused while a combination still lists it.
class WardrobeItemDetailScreen extends StatefulWidget {
  const WardrobeItemDetailScreen({super.key, required this.item, this.catalog});

  final WardrobeItem item;

  /// Partner pieces: the live catalog, or an injected one under test.
  final List<WardrobeItem>? catalog;

  @override
  State<WardrobeItemDetailScreen> createState() =>
      _WardrobeItemDetailScreenState();
}

class _WardrobeItemDetailScreenState extends State<WardrobeItemDetailScreen> {
  /// The row as it stands now; edits replace it without a round trip.
  late WardrobeItem _item = widget.item;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final catalog = widget.catalog ?? wardrobeItems.value;
    final matches = outfitFor(_item, catalog);
    final alternatives =
        recommendMatches(_item, catalog).length - matches.length;
    final uses = [
      for (final outfit in savedOutfits.value)
        if (outfit.itemIds.contains(_item.id)) outfit,
    ].length;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(item: _item, onEdit: _edit, onDelete: _delete),
              const SizedBox(height: 16),
              _Hero(item: _item),
              const SizedBox(height: 16),
              _AttributeRow(item: _item, uses: uses),
              const SizedBox(height: 24),
              _SectionTitle(
                title: 'Cocok Dipadukan Dengan',
                subtitle: matches.isEmpty
                    ? 'Belum ada item lain di lemarimu.'
                    : 'Diurutkan dari harmoni warna, formalitas, dan acara.',
              ),
              const SizedBox(height: 16),
              for (final match in matches) ...[
                _MatchCard(match: match),
                const SizedBox(height: 12),
              ],
              if (alternatives > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '+$alternatives pilihan lain dengan skor lebih rendah',
                    style: textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w400,
                      color: palette.inkMuted,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              _CombineButton(item: _item, matches: matches),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit() async {
    final edited = await showModalBottomSheet<WardrobeItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).sheet,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (_) => WardrobeEditSheet(item: _item),
    );
    if (edited == null || !mounted) return;
    try {
      await saveWardrobeItem(edited);
      if (!mounted) return;
      setState(() => _item = edited);
      showSuccessSnackBar(context, 'Perubahan tersimpan');
    } on WardrobeException catch (e) {
      if (mounted) showNote(context, e.message);
    }
  }

  Future<void> _delete() async {
    final used = [
      for (final outfit in savedOutfits.value)
        if (outfit.itemIds.contains(_item.id)) outfit,
    ];
    if (used.isNotEmpty) {
      showNote(
        context,
        'Masih dipakai di ${used.length} kombinasi. Hapus kombinasinya dulu.',
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus baju?'),
        content: Text('${_item.name} akan dihapus dari lemarimu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await removeWardrobeItem(_item.id);
      if (mounted) Navigator.of(context).pop();
    } on WardrobeException catch (e) {
      if (mounted) showNote(context, e.message);
    }
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final WardrobeItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, size: 22),
          color: palette.ink,
          style: IconButton.styleFrom(
            backgroundColor: palette.sheet,
            minimumSize: const Size(44, 44),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.w600,
              color: palette.ink,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Edit baju',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 20),
          color: palette.ink,
          style: IconButton.styleFrom(
            backgroundColor: palette.sheet,
            minimumSize: const Size(44, 44),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Hapus baju',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline, size: 20),
          color: palette.ink,
          style: IconButton.styleFrom(
            backgroundColor: palette.sheet,
            minimumSize: const Size(44, 44),
          ),
        ),
      ],
    );
  }
}

/// Name, brand, category, formality and occasions of one garment. Pops the
/// edited copy.
///
/// Shared: the detail page edits one item with it, and the catalog's selection
/// mode reuses it for a single selected tile.
///
/// Formality and occasions are user decisions, not pixels: the scanner seeds
/// them from the garment type, and two items of one type can sit far apart on
/// the scale (a sandal and an oxford are both `Alas_Kaki`). Leaving every
/// occasion unselected is allowed; the score then leans on colour and
/// formality alone.
class WardrobeEditSheet extends StatefulWidget {
  const WardrobeEditSheet({super.key, required this.item});

  final WardrobeItem item;

  @override
  State<WardrobeEditSheet> createState() => _WardrobeEditSheetState();
}

class _WardrobeEditSheetState extends State<WardrobeEditSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.item.name,
  );
  late final TextEditingController _brand = TextEditingController(
    text: widget.item.brand,
  );
  late String _category = widget.item.category;

  /// Seeded from the item, so a scan's type default survives until the user
  /// changes it. A wardrobe of one number per type cannot be right: a sandal
  /// and an oxford are both `Alas_Kaki`, and formality is what the matcher
  /// weighs against the target of the requested occasion.
  late int _formality = widget.item.formality;
  late final Set<String> _occasions = {...widget.item.occasions};

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit baju',
              style: textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _brand,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Brand (opsional)'),
            ),
            const SizedBox(height: 16),
            Text(
              'Kategori',
              style: textTheme.labelLarge!.copyWith(
                fontWeight: FontWeight.w500,
                color: palette.inkMuted,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final slot in wardrobeSlots)
                  ChoiceChip(
                    label: Text(slot),
                    selected: _category == slot,
                    onSelected: (_) => setState(() => _category = slot),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Formalitas',
                  style: textTheme.labelLarge!.copyWith(
                    fontWeight: FontWeight.w500,
                    color: palette.inkMuted,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _formality.toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '$_formality',
                    activeColor: palette.actionInk,
                    inactiveColor: palette.accentTint,
                    onChanged: (value) =>
                        setState(() => _formality = value.round()),
                  ),
                ),
                Text(
                  '$_formality/5',
                  style: textTheme.labelLarge!.copyWith(
                    fontWeight: FontWeight.w500,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Acara',
              style: textTheme.labelLarge!.copyWith(
                fontWeight: FontWeight.w500,
                color: palette.inkMuted,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final occasion in RuleBasedRecommender.occasions)
                  FilterChip(
                    label: Text(occasionLabel(occasion)),
                    selected: _occasions.contains(occasion),
                    onSelected: (selected) => setState(() {
                      if (selected) {
                        _occasions.add(occasion);
                      } else {
                        _occasions.remove(occasion);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: palette.action,
                  foregroundColor: palette.onAction,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadius.panel,
                  ),
                ),
                child: const Text('Simpan Perubahan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showNote(context, 'Nama baju tidak boleh kosong');
      return;
    }
    Navigator.of(context).pop(
      widget.item.copyWith(
        name: name,
        brand: _brand.text.trim(),
        category: _category,
        formality: _formality,
        occasions: [
          for (final occasion in RuleBasedRecommender.occasions)
            if (_occasions.contains(occasion)) occasion,
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: AppRadius.hero,
        boxShadow: const [AppDecorations.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: AppRadius.panel,
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: PlaceholderImage(
                imagePath: item.imagePath,
                icon: Icons.checkroom_outlined,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: textTheme.titleLarge!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.brand.isEmpty
                      ? item.category
                      : '${item.category} • ${item.brand}',
                  style: textTheme.labelLarge!.copyWith(
                    fontWeight: FontWeight.w500,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Color swatch, formality dots and occasion pills for the selected item.
class _AttributeRow extends StatelessWidget {
  const _AttributeRow({required this.item, this.uses = 0});

  final WardrobeItem item;

  /// How many saved combinations list this garment.
  final int uses;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (item.colorName.isNotEmpty)
          _Pill(
            leading: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: item.color,
                shape: BoxShape.circle,
                border: Border.all(color: palette.inkMuted),
              ),
            ),
            label: item.colorName,
          ),
        _Pill(
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.circle,
                    size: 8,
                    color: i <= item.formality
                        ? palette.ink
                        : palette.surfaceMuted,
                  ),
                ),
            ],
          ),
          label: 'Formalitas ${item.formality}/5',
        ),
        for (final occasion in item.occasions) _Pill(label: occasion),
        _Pill(
          leading: Icon(
            uses == 0 ? Icons.bookmark_border : Icons.bookmark,
            size: 14,
            color: palette.inkMuted,
          ),
          label: uses == 0 ? 'Belum dikombinasi' : 'Dipakai di $uses kombinasi',
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.leading});

  final String label;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: AppRadius.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Text(
            label,
            style: textTheme.labelLarge!.copyWith(
              fontWeight: FontWeight.w500,
              color: palette.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: textTheme.headlineSmall!.copyWith(
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: textTheme.labelMedium!.copyWith(
            fontWeight: FontWeight.w400,
            color: palette.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// One recommended partner: thumbnail, name, reason chips, score badge.
class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match});

  final MatchSuggestion match;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final item = match.item;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: AppRadius.panel,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: AppRadius.field,
            child: SizedBox(
              width: 72,
              height: 72,
              child: PlaceholderImage(
                imagePath: item.imagePath,
                icon: Icons.checkroom_outlined,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium!.copyWith(
                    fontWeight: FontWeight.w500,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.category} • ${item.colorName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.w400,
                    color: palette.inkMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final reason in match.reasons)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accentTint,
                          borderRadius: AppRadius.chip,
                        ),
                        child: Text(
                          reason,
                          style: textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.w400,
                            color: palette.ink,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: palette.accentTint,
              borderRadius: AppRadius.chip,
            ),
            child: Text(
              '${match.percent}%',
              style: textTheme.labelMedium!.copyWith(
                fontWeight: FontWeight.w600,
                color: palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CombineButton extends StatelessWidget {
  const _CombineButton({required this.item, required this.matches});

  final WardrobeItem item;
  final List<MatchSuggestion> matches;

  /// Stores the base item plus its recommended partners as a saved combination.
  Future<void> _save(BuildContext context) async {
    // Same rules as the outfit builder: overall score must meet the threshold
    // and the name is asked for, not auto-generated.
    final outfit = [item, ...matches.map((m) => m.item)];
    final score = outfitScore(outfit);
    const threshold = 0.6;
    if (matches.isEmpty) {
      showNote(context, 'Belum ada item untuk dikombinasikan');
      return;
    }
    final hasTop = outfit.any((i) => i.category == 'Tops');
    final hasBottom = outfit.any((i) => i.category == 'Bottoms');
    if (!hasTop || !hasBottom) {
      showNote(
        context,
        'Pastikan atasan (Tops) dan bawahan (Bottoms) terisi sebelum menyimpan',
      );
      return;
    }
    if (score < threshold) {
      showNote(context, 'Skor kombinasi belum memenuhi batas minimum');
      return;
    }
    var enteredName = 'Kombinasi ${item.name}';
    final chosenName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nama Kombinasi'),
        content: TextFormField(
          initialValue: enteredName,
          autofocus: true,
          onChanged: (value) => enteredName = value,
          decoration: const InputDecoration(
            hintText: 'Nama kombinasi, mis. Kuliah Senin',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(enteredName),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (chosenName == null) return;
    final name = chosenName.trim();
    try {
      await saveOutfit(
        SavedOutfit(
          id: newOutfitId(),
          name: name.isEmpty ? 'Kombinasi ${item.name}' : name,
          itemIds: outfit.map((i) => i.id).toList(),
          threshold: threshold,
        ),
      );
      if (context.mounted) {
        showSuccessSnackBar(context, 'Kombinasi tersimpan di tab Kombinasi');
      }
    } on OutfitException catch (e) {
      if (context.mounted) showNote(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => _save(context),
        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
        label: Text(
          'Simpan Kombinasi',
          style: textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w600),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: palette.action,
          foregroundColor: palette.onAction,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.panel),
        ),
      ),
    );
  }
}
