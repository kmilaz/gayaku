import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/color_extraction.dart';
import '../logic/garment_defaults.dart';
import '../logic/rule_based_recommender.dart';
import '../logic/scan_pipeline.dart';
import '../models/wardrobe.dart';
import '../services/wardrobe_service.dart';
import '../state/wardrobe_store.dart';
import '../state/wardrobe_sync.dart';
import '../navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/app_snackbar.dart';

/// Runs the models over one photo. Injectable so widget tests can drive the
/// screen without loading real `.tflite` files.
typedef GarmentScanner = Future<ScanResult> Function(Uint8List photoBytes);

/// Runs the models over one photo and returns garments plus any refusal messages.
typedef GarmentScannerAll = Future<ScanBatch> Function(Uint8List photoBytes);

/// Gets photo bytes from the camera or the gallery.
typedef PhotoPicker = Future<Uint8List?> Function(ImageSource source);

/// Turns one photo of a garment into a wardrobe entry.
///
/// Mirrors the intended flow in `design/scanning_page.png`: pick a photo, watch
/// the matte and the classifier run, correct Category / Dominant colour / name,
/// then save the Cutout into the wardrobe (see docs/adr/0005-classify-the-cutout.md).
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    this.scanner,
    this.scannerAll,
    this.picker,
    this.documentsDirectory,
  });

  /// Defaults to the real on-device pipeline.
  final GarmentScanner? scanner;

  /// Preferred over [scanner]: one photo, several garments. [scanner] stays for the
  /// single-item tests that predate detection.
  final GarmentScannerAll? scannerAll;
  final PhotoPicker? picker;

  /// Where Cutouts are written. Injectable so tests do not need the platform
  /// channel behind `getApplicationDocumentsDirectory`.
  final Future<Directory> Function()? documentsDirectory;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  /// Models are loaded once per process: both are bundled assets, and loading
  /// them per scan would add a visible stall to every photo.
  static ScanPipeline? _pipeline;

  final _picker = ImagePicker();

  Uint8List? _photo;

  /// Width over height of [_photo], so a box can be drawn where its fractions land.
  ///
  /// `BoxFit.cover` crops, so positioning a box by container fractions alone put it in the
  /// wrong place on any photo whose aspect differs from the card.
  double? _photoAspect;

  /// One entry per garment the detector found, in the order the pipeline returned it:
  /// largest box first (`docs/multi-item-scan.md`).
  final List<_Draft> _drafts = [];
  int _index = 0;
  String? _error;
  String? _notice;

  static const _scanGuideSeenKey = 'has_seen_scan_guide';

  _Draft? get _current =>
      _drafts.isEmpty ? null : _drafts[_index.clamp(0, _drafts.length - 1)];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowScanGuide());
  }

  Future<void> _maybeShowScanGuide() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool(_scanGuideSeenKey) ?? false;
      if (!seen && mounted) {
        await _showScanGuideSheet();
        await prefs.setBool(_scanGuideSeenKey, true);
      }
    } catch (_) {
      // Ignore storage errors in unmocked test environments.
    }
  }

  Future<void> _showScanGuideSheet() async {
    if (!mounted) return;
    final palette = AppColors.of(context);
    final isId = isIndonesian;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.sheet,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.surfaceMuted,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isId ? 'Panduan Foto Pakaian' : 'Photo Capture Guide',
                  style: Theme.of(sheetContext).textTheme.titleLarge!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 16),
                _GuidePointRow(
                  icon: Icons.stay_current_portrait_rounded,
                  title: isId
                      ? 'Posisi HP Potret (Tegak)'
                      : 'Hold Phone Upright (Portrait)',
                  description: isId
                      ? 'Gunakan orientasi vertikal agar proporsi pakaian terbaca akurat.'
                      : 'Use vertical orientation so garment proportions are read accurately.',
                ),
                const SizedBox(height: 14),
                _GuidePointRow(
                  icon: Icons.wb_sunny_outlined,
                  title: isId
                      ? 'Pencahayaan Jelas & Terang'
                      : 'Bright & Clear Lighting',
                  description: isId
                      ? 'Pastikan pakaian terlihat jelas tanpa bayangan gelap atau silau.'
                      : 'Make sure the garment is clearly lit without harsh shadows or glare.',
                ),
                const SizedBox(height: 14),
                _GuidePointRow(
                  icon: Icons.fit_screen_outlined,
                  title: isId
                      ? 'Jarak Ideal (Pas di Bingkai)'
                      : 'Ideal Distance (Fit in Frame)',
                  description: isId
                      ? 'Jangan terlalu jauh atau terlalu dekat; pastikan seluruh pakaian masuk utuh di dalam kotak panduan.'
                      : 'Not too far or too close; fit the entire garment inside the guide frame.',
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.action,
                      foregroundColor: palette.onAction,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.panel,
                      ),
                    ),
                    child: Text(
                      isId ? 'Mengerti, Mulai Scan' : 'Got It, Start Scanning',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<ScanBatch> _scan(Uint8List bytes) async {
    final many = widget.scannerAll;
    if (many != null) return many(bytes);
    final single = widget.scanner;
    if (single != null) return ScanBatch(items: [await single(bytes)]);
    final pipeline = _pipeline ??= await ScanPipeline.load();
    return pipeline.scanPhoto(bytes);
  }

  /// Width over height of [bytes], decoded from the header rather than the pixels.
  static Future<double?> _aspectOf(Uint8List bytes) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final aspect = descriptor.width / descriptor.height;
      descriptor.dispose();
      buffer.dispose();
      return aspect;
    } on Object {
      return null;
    }
  }

  Future<Uint8List?> _pick(ImageSource source) async {
    final injected = widget.picker;
    if (injected != null) return injected(source);
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
    );
    return file?.readAsBytes();
  }

  Future<void> _capture(ImageSource source) async {
    try {
      final bytes = await _pick(source);
      if (bytes == null) return;
      if (!mounted) return;
      final aspect = await _aspectOf(bytes);
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _photoAspect = aspect;
        for (final draft in _drafts) {
          draft.dispose();
        }
        _drafts.clear();
        _index = 0;
        _error = null;
        _notice = null;
      });
      await _run(bytes);
    } on ScanFailure catch (failure) {
      _fail(failure.message);
    } on Exception {
      _fail(
        isIndonesian
            ? 'Foto gagal dibuka. Coba pilih foto lain.'
            : 'Failed to open photo. Please choose another one.',
      );
    }
  }

  Future<void> _run(Uint8List bytes) async {
    try {
      final batch = await _scan(bytes);
      if (!mounted) return;
      setState(() {
        for (final draft in _drafts) {
          draft.dispose();
        }
        _drafts
          ..clear()
          ..addAll(batch.items.map(_Draft.new));
        _index = 0;
        if (batch.items.isEmpty) {
          _error = batch.refusals.isNotEmpty
              ? batch.refusals.first
              : (isIndonesian
                    ? 'Pakaian tidak terdeteksi. Coba foto ulang dengan latar yang lebih polos.'
                    : 'No garment detected. Try again with a plainer background.');
        } else {
          _error = null;
        }
        _notice = batch.items.isNotEmpty && batch.refusals.isNotEmpty
            ? batch.refusals.join('\n')
            : null;
      });
    } on ScanFailure catch (failure) {
      _fail(failure.message);
    } on Object catch (error, stack) {
      // A genuine defect rather than a user-actionable state: keep the trace in
      // the logs, show the user something honest.
      debugPrint('Scan failed: $error');
      debugPrint('$stack');
      _fail(
        isIndonesian
            ? 'Pemindaian gagal. Coba lagi.'
            : 'Scan failed. Please try again.',
      );
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _notice = null;
      for (final draft in _drafts) {
        draft.dispose();
      }
      _drafts.clear();
      _index = 0;
    });
  }

  /// Writes every remaining item: one cutout file and one row each, in the order the
  /// carousel showed them. Deleting an item first is the way to leave one out
  /// (`docs/multi-item-scan.md`).
  Future<void> _save() async {
    if (_drafts.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final label = _drafts.length == 1
        ? _nameOf(_drafts.single)
        : '${_drafts.length} item';
    try {
      final directory =
          await (widget.documentsDirectory ??
              getApplicationDocumentsDirectory)();
      final folder = Directory('${directory.path}/$wardrobeCutoutDirName');
      await folder.create(recursive: true);
      for (final draft in _drafts) {
        final id = newWardrobeItemId();
        final cutout = File('${folder.path}/$id.png');
        await cutout.writeAsBytes(draft.result.cutoutPng);

        await saveWardrobeItem(
          WardrobeItem(
            id: id,
            name: _nameOf(draft),
            category: draft.category,
            subcategory: draft.result.label,
            imagePath: cutout.path,
            colorName: draft.colorName,
            color: draft.color,
            formality: draft.formality,
            occasions: [
              for (final occasion in RuleBasedRecommender.occasions)
                if (draft.occasions.contains(occasion)) occasion,
            ],
          ),
        );
      }
      // Inside the shell the scanner is a page, not a pushed route: popping it
      // would tear down the only route (black screen, and the next back press
      // leaves the app). Hand the user back to the wardrobe instead.
      if (mounted) {
        showSuccessSnackBar(
          context,
          isIndonesian
              ? '$label tersimpan di Lemari'
              : '$label saved to Wardrobe',
        );
      }
      if (navigator.canPop()) {
        navigator.pop();
      } else if (mounted) {
        openNavDestination(context, 1);
      }
    } on FileSystemException {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isIndonesian
                ? 'Gagal menyimpan gambar potongan.'
                : 'Failed to save cutout image.',
          ),
        ),
      );
    } on WardrobeException catch (e) {
      // Backend menolak (RLS, sesi habis): jangan pura-pura tersimpan.
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on Object catch (error, stack) {
      debugPrint('Wardrobe save failed: $error');
      debugPrint('$stack');
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isIndonesian
                ? 'Gagal mengunggah dan menyimpan item.'
                : 'Failed to upload and save item.',
          ),
        ),
      );
    }
  }

  String _nameOf(_Draft draft) {
    final typed = draft.name.text.trim();
    return typed.isEmpty ? draft.result.suggestedName : typed;
  }

  Future<void> _editCategory() async {
    final draft = _current;
    if (draft == null) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.of(context).sheet,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (context) => _OptionSheet<String>(
        title: isIndonesian ? 'Pilih kategori' : 'Select category',
        options: [
          for (final slot in wardrobeSlots)
            (label: wardrobeCategoryLabel(slot), value: slot),
        ],
        selected: draft.category,
      ),
    );
    if (picked == null) return;
    setState(() {
      draft.category = picked;
      // The seeded values came from the Category the model guessed. Correcting
      // it makes those seeds stale, so re-derive them from the settled Category.
      draft.formality = defaultFormality(
        picked,
        subcategory: draft.result.label,
      );
      draft.occasions
        ..clear()
        ..addAll(defaultOccasions(picked, subcategory: draft.result.label));
    });
  }

  Future<void> _editColor() async {
    final draft = _current;
    if (draft == null) return;
    final picked = await showModalBottomSheet<(String, Color)>(
      context: context,
      backgroundColor: AppColors.of(context).sheet,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (context) => _OptionSheet<(String, Color)>(
        title: isIndonesian ? 'Pilih warna' : 'Select color',
        options: [
          for (final (name, color) in colorNames)
            (label: name, value: (name, color)),
        ],
        selected: (draft.colorName, draft.color),
        swatches: true,
      ),
    );
    if (picked != null) {
      setState(() {
        draft.colorName = picked.$1;
        draft.color = picked.$2;
      });
    }
  }

  /// Drops the garment on screen. Only possible before saving: a wrongly named row in the
  /// wardrobe is worse than one the user threw away.
  void _deleteCurrent() {
    final draft = _current;
    if (draft == null) return;
    setState(() {
      _drafts.remove(draft);
      draft.dispose();
      if (_index >= _drafts.length) {
        _index = _drafts.isEmpty ? 0 : _drafts.length - 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final draft = _current;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TopBar(
                      title: draft == null
                          ? (isIndonesian ? 'Pindai Pakaian' : 'Scan a piece')
                          : (isIndonesian ? 'Pratinjau' : 'Preview'),
                    ),
                    const SizedBox(height: 16),
                    _ScanCard(
                      photo: _photo,
                      photoAspect: _photoAspect,
                      cutoutPng: draft?.result.cutoutPng,
                      box: draft?.result.box,
                      status: _status(),
                    ),
                    if (draft != null && _drafts.length > 1) ...[
                      const SizedBox(height: 10),
                      _CarouselBar(
                        index: _index,
                        total: _drafts.length,
                        onPrevious: _index == 0
                            ? null
                            : () => setState(() => _index -= 1),
                        onNext: _index >= _drafts.length - 1
                            ? null
                            : () => setState(() => _index += 1),
                      ),
                    ],
                    if (draft == null) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _PickButton(
                            icon: Icons.photo_library_outlined,
                            tooltip: isIndonesian
                                ? 'Pilih dari galeri'
                                : 'Choose from gallery',
                            onTap: () => _capture(ImageSource.gallery),
                          ),
                          const SizedBox(width: 24),
                          _ShutterButton(
                            tooltip: isIndonesian ? 'Ambil foto' : 'Take photo',
                            onTap: () => _capture(ImageSource.camera),
                          ),
                          const SizedBox(width: 24),
                          _PickButton(
                            icon: Icons.help_outline_rounded,
                            tooltip: isIndonesian
                                ? 'Panduan foto'
                                : 'Photo guide',
                            onTap: _showScanGuideSheet,
                          ),
                        ],
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _ErrorNote(message: _error!),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: 12),
                      _ErrorNote(message: _notice!),
                    ],
                    if (draft != null) ...[
                      const SizedBox(height: 20),
                      if (draft.flagged) ...[
                        _FlagNote(name: _nameOf(draft)),
                        const SizedBox(height: 10),
                      ],
                      Text(
                        isIndonesian
                            ? 'DETAIL TERDETEKSI AI'
                            : 'AI DETECTED DETAILS',
                        style: Theme.of(context).textTheme.labelSmall!.copyWith(
                          letterSpacing: 1.1,
                          color: palette.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: palette.sheet,
                          borderRadius: AppRadius.panel,
                          boxShadow: const [AppDecorations.panelShadow],
                        ),
                        child: Column(
                          children: [
                            _DetailRow(
                              icon: Icons.checkroom_outlined,
                              label: isIndonesian ? 'Kategori' : 'Category',
                              value: wardrobeCategoryLabel(draft.category),
                              onEdit: _editCategory,
                            ),
                            Divider(height: 1, color: palette.canvas),
                            _DetailRow(
                              icon: Icons.palette_outlined,
                              label: isIndonesian ? 'Warna' : 'Color',
                              value: draft.colorName,
                              swatch: draft.color,
                              onEdit: _editColor,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: draft.name,
                        style: Theme.of(context).textTheme.bodyMedium,
                        decoration: InputDecoration(
                          labelText: isIndonesian ? 'Nama item' : 'Item name',
                          filled: true,
                          fillColor: palette.sheet,
                          border: const OutlineInputBorder(
                            borderRadius: AppRadius.field,
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        isIndonesian
                            ? 'Terdeteksi: ${draft.result.label} • ${(draft.result.confidence * 100).round()}% yakin'
                            : 'Detected: ${draft.result.label} • ${(draft.result.confidence * 100).round()}% confident',
                        style: Theme.of(context).textTheme.labelMedium!
                            .copyWith(color: palette.inkMuted),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        decoration: BoxDecoration(
                          color: palette.sheet,
                          borderRadius: AppRadius.panel,
                          boxShadow: const [AppDecorations.panelShadow],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    isIndonesian ? 'Formalitas' : 'Formality',
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      height: 18 / 13,
                                      fontWeight: FontWeight.w600,
                                      color: palette.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${draft.formality}/5',
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    height: 18 / 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: draft.formality.toDouble(),
                              min: 1,
                              max: 5,
                              divisions: 4,
                              label: '${draft.formality}',
                              activeColor: palette.actionInk,
                              inactiveColor: palette.accentTint,
                              onChanged: (value) => setState(
                                () => draft.formality = value.round(),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  isIndonesian ? 'Santai' : 'Casual',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    height: 15 / 11,
                                    color: palette.inkMuted,
                                  ),
                                ),
                                Text(
                                  'Formal',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    height: 15 / 11,
                                    color: palette.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isIndonesian ? 'Acara' : 'Occasion',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                height: 18 / 13,
                                fontWeight: FontWeight.w600,
                                color: palette.ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final occasion
                                    in RuleBasedRecommender.occasions)
                                  FilterChip(
                                    label: Text(_occasionLabel(occasion)),
                                    selected: draft.occasions.contains(
                                      occasion,
                                    ),
                                    showCheckmark: false,
                                    selectedColor: palette.action,
                                    backgroundColor: palette.sheet,
                                    labelStyle: GoogleFonts.inter(
                                      fontSize: 13,
                                      height: 18 / 13,
                                      fontWeight: FontWeight.w600,
                                      color: draft.occasions.contains(occasion)
                                          ? palette.onAction
                                          : palette.ink,
                                    ),
                                    side: BorderSide(color: palette.canvas),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: AppRadius.chip,
                                    ),
                                    onSelected: (selected) => setState(() {
                                      if (selected) {
                                        draft.occasions.add(occasion);
                                      } else {
                                        draft.occasions.remove(occasion);
                                      }
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _deleteCurrent,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: Text(
                            isIndonesian
                                ? 'Hapus item ini'
                                : 'Delete this item',
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: palette.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (draft != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(
                      _drafts.length == 1
                          ? (isIndonesian
                                ? 'Simpan ke Lemari'
                                : 'Save to Wardrobe')
                          : (isIndonesian
                                ? 'Simpan ${_drafts.length} item'
                                : 'Save ${_drafts.length} items'),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.action,
                      foregroundColor: palette.onAction,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadius.panel,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _status() {
    if (_error != null) {
      return isIndonesian ? 'Pemindaian gagal' : 'Scan failed';
    }
    if (_drafts.length > 1) {
      return isIndonesian
          ? '${_drafts.length} pakaian terdeteksi'
          : '${_drafts.length} garments detected';
    }
    if (_drafts.length == 1) {
      return isIndonesian ? 'Pakaian terdeteksi' : 'Garment detected';
    }
    if (_photo != null) {
      return isIndonesian ? 'Memindai item...' : 'Scanning item...';
    }
    return isIndonesian ? 'Siap memindai' : 'Ready to scan';
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: isIndonesian ? 'Kembali' : 'Back',
          // Inside the shell there is no route to pop: back means home.
          onPressed: () => navEmbedded(context)
              ? openNavDestination(context, 0)
              : Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 22),
          color: palette.accentInk,
          style: IconButton.styleFrom(
            backgroundColor: palette.accentTint,
            minimumSize: const Size(44, 44),
          ),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.bricolageGrotesque(
              fontSize: 20,
              height: 26 / 20,
              fontWeight: FontWeight.bold,
              color: palette.ink,
            ),
          ),
        ),
        const SizedBox(width: 44),
      ],
    );
  }
}

class _GuidePointRow extends StatelessWidget {
  const _GuidePointRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: palette.action.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: palette.action, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall!
                    .copyWith(fontWeight: FontWeight.w600, color: palette.ink),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall!
                    .copyWith(color: palette.inkMuted, height: 1.35),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The photo under the corner guides, swapping to the Cutout once it exists.
class _ScanCard extends StatelessWidget {
  const _ScanCard({
    required this.photo,
    required this.cutoutPng,
    required this.status,
    this.photoAspect,
    this.box,
  });

  final Uint8List? photo;
  final double? photoAspect;
  final Uint8List? cutoutPng;

  /// The garment on screen, in fractions of [photo]. Present once the detector has run;
  /// the photo stays visible so the user can see which garment the carousel is on.
  final Rect? box;
  final String status;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final image = box == null ? (cutoutPng ?? photo) : photo;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final isId = isIndonesian;
    final frameHeight = (MediaQuery.sizeOf(context).height * 0.56).clamp(
      330.0,
      540.0,
    );

    return Container(
      height: frameHeight,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: AppRadius.hero,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: AppRadius.panel,
            child: image == null
                ? Center(
                    child: Icon(
                      Icons.checkroom_outlined,
                      size: 120,
                      color: palette.accentInk,
                    ),
                  )
                : _BoxedPhoto(photo: image, aspect: photoAspect, box: box),
          ),
          CustomPaint(
            painter: _CornerGuides(
              color: photo != null
                  ? palette.sheet.withValues(alpha: 0.9)
                  : palette.accentInk.withValues(alpha: 0.5),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: palette.sheet.withValues(alpha: 0.94),
                borderRadius: AppRadius.pill,
                boxShadow: const [AppDecorations.panelShadow],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 13, color: palette.accentInk),
                  const SizedBox(width: 6),
                  Text(
                    status,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (photo == null || isLandscape)
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8, left: 8, right: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isLandscape
                      ? palette.surfaceMuted
                      : palette.sheet.withValues(alpha: 0.92),
                  borderRadius: AppRadius.pill,
                  border: isLandscape
                      ? Border.all(color: palette.actionInk)
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isLandscape
                          ? Icons.screen_rotation_outlined
                          : Icons.wb_sunny_outlined,
                      size: 13,
                      color: isLandscape
                          ? palette.actionInk
                          : palette.accentInk,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isLandscape
                            ? (isId
                                  ? 'Posisikan HP secara potret (tegak) untuk hasil scan terbaik'
                                  : 'Hold phone upright (portrait) for best scan results')
                            : (isId
                                  ? 'Pastikan cahaya terang & seluruh pakaian masuk di dalam bingkai'
                                  : 'Ensure bright lighting & fit the entire garment inside the frame'),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isLandscape ? palette.actionInk : palette.ink,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Four L-shaped brackets, as drawn in the scanning mockup.
class _CornerGuides extends CustomPainter {
  const _CornerGuides({this.color = Colors.white70});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const arm = 22.0;
    final w = size.width;
    final h = size.height;
    for (final (corner, dx, dy) in [
      (Offset.zero, 1.0, 1.0),
      (Offset(w, 0), -1.0, 1.0),
      (Offset(0, h), 1.0, -1.0),
      (Offset(w, h), -1.0, -1.0),
    ]) {
      canvas.drawLine(corner, corner.translate(arm * dx, 0), paint);
      canvas.drawLine(corner, corner.translate(0, arm * dy), paint);
    }
  }

  @override
  bool shouldRepaint(_CornerGuides oldDelegate) => false;
}

class _PickButton extends StatelessWidget {
  const _PickButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 24),
      color: palette.accentInk,
      style: IconButton.styleFrom(
        backgroundColor: palette.accentTint,
        minimumSize: const Size(56, 56),
        shape: const CircleBorder(),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.tooltip, required this.onTap});

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      width: 72,
      height: 72,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: palette.sheet,
        shape: BoxShape.circle,
        boxShadow: const [AppDecorations.cardShadow],
      ),
      child: Material(
        color: palette.action,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(
            Icons.photo_camera_outlined,
            size: 28,
            color: palette.onAction,
          ),
        ),
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: AppRadius.field,
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: palette.actionInk),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.labelMedium!
                  .copyWith(color: palette.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onEdit,
    this.swatch,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? swatch;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: palette.accentTint,
            child: Icon(icon, size: 19, color: palette.accentInk),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: text.labelSmall!.copyWith(color: palette.inkMuted),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    if (swatch != null) ...[
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.inkMuted,
                            width: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onEdit,
            child: Text(isIndonesian ? 'Ubah' : 'Edit'),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet of single-choice options, radio styled like the wardrobe's.
class _OptionSheet<T> extends StatelessWidget {
  const _OptionSheet({
    required this.title,
    required this.options,
    required this.selected,
    this.swatches = false,
  });

  final String title;
  final List<({String label, T value})> options;
  final T selected;
  final bool swatches;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.accentTint,
                      borderRadius: AppRadius.pill,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge!
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, index) {
                final option = options[index];
                final isSelected = option.value == selected;
                return ListTile(
                  onTap: () => Navigator.of(context).pop(option.value),
                  leading: swatches
                      ? Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: (option.value as (String, Color)).$2,
                            shape: BoxShape.circle,
                            border: Border.all(color: palette.inkMuted),
                          ),
                        )
                      : Icon(
                          isSelected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          color: isSelected
                              ? palette.actionInk
                              : palette.inkMuted,
                        ),
                  title: Text(option.label),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The photo with the current garment outlined, so a multi-item scan shows which box the
/// details below belong to.
class _BoxedPhoto extends StatelessWidget {
  const _BoxedPhoto({required this.photo, required this.box, this.aspect});

  final Uint8List photo;
  final Rect? box;

  /// Width over height of [photo]; assumes square when unknown.
  final double? aspect;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final rect = box;
    return LayoutBuilder(
      builder: (context, constraints) {
        final containerWidth = constraints.maxWidth;
        final containerHeight = constraints.maxHeight;
        final imageAspect = aspect ?? 1;
        // Draw the whole photo, letterboxed into the card, so a box given as fractions of
        // the photo maps onto the pixels it was measured on.
        final scale = math.min(containerWidth / imageAspect, containerHeight);
        final drawnWidth = imageAspect * scale;
        final drawnHeight = scale;
        final left = (containerWidth - drawnWidth) / 2;
        final top = (containerHeight - drawnHeight) / 2;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: Rect.fromLTWH(left, top, drawnWidth, drawnHeight),
              child: Image.memory(photo, fit: BoxFit.fill),
            ),
            if (rect != null)
              Positioned(
                left: left + rect.left * drawnWidth,
                top: top + rect.top * drawnHeight,
                width: rect.width * drawnWidth,
                height: rect.height * drawnHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: palette.accentInk, width: 3),
                    borderRadius: AppRadius.field,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// One scanned garment plus the edits the user is making before saving.
class _Draft {
  _Draft(this.result)
    : name = TextEditingController(text: result.suggestedName),
      category = result.category,
      color = result.dominantColor,
      colorName = result.colorName,
      formality = defaultFormality(result.category, subcategory: result.label),
      occasions = {
        ...defaultOccasions(result.category, subcategory: result.label),
      };

  final ScanResult result;
  final TextEditingController name;
  String category;
  Color color;
  String colorName;

  /// Seeded from the garment type and corrected before the item is saved.
  ///
  /// Formality and occasions are not in the pixels: the type row is a starting
  /// point, and the user is the only one who knows a sandal from an oxford.
  int formality;
  final Set<String> occasions;

  /// Worth a second look: the classifier was unsure, or the category is an accessory.
  ///
  /// Accessories are flagged whatever the score says, because small accessories are easy
  /// to confuse and the user should confirm the name before saving.
  bool get flagged =>
      result.confidence < flagConfidenceThreshold ||
      result.category == 'Accessories' ||
      result.detectedCategory == 'Accessories';

  void dispose() => name.dispose();
}

/// Provisional, and deliberately conservative: the contract keeps the real threshold pending
/// until it is measured per class on a phone.
const flagConfidenceThreshold = 0.6;

/// Chip label for an occasion tag: `Smart-Casual` reads as `Smart Casual`.
String _occasionLabel(String occasion) =>
    occasion == 'Smart-Casual' ? 'Smart Casual' : occasion;

/// Previous / next through the scanned garments, with "n of m" between them.
class _CarouselBar extends StatelessWidget {
  const _CarouselBar({
    required this.index,
    required this.total,
    required this.onPrevious,
    required this.onNext,
  });

  final int index;
  final int total;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: isIndonesian ? 'Item sebelumnya' : 'Previous item',
          onPressed: onPrevious,
          icon: const Icon(Icons.chevron_left, size: 22),
          color: palette.ink,
          style: IconButton.styleFrom(
            backgroundColor: palette.sheet,
            minimumSize: const Size(40, 40),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            isIndonesian
                ? '${index + 1} dari $total'
                : '${index + 1} of $total',
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(color: palette.inkMuted),
          ),
        ),
        IconButton(
          tooltip: isIndonesian ? 'Item berikutnya' : 'Next item',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right, size: 22),
          color: palette.ink,
          style: IconButton.styleFrom(
            backgroundColor: palette.sheet,
            minimumSize: const Size(40, 40),
          ),
        ),
      ],
    );
  }
}

/// Says the name may be wrong without blocking the save, per the review contract.
class _FlagNote extends StatelessWidget {
  const _FlagNote({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: AppRadius.field,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: palette.accentInk),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isIndonesian
                  ? 'Nama "$name" mungkin belum tepat. Kamu tetap bisa menyimpannya, dan '
                        'mengubah nama atau Kategorinya nanti di Lemari.'
                  : 'The name "$name" might not be exact. You can still save it, and '
                        'edit its name or Category later in Wardrobe.',
              style: Theme.of(context).textTheme.labelMedium!
                  .copyWith(color: palette.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}
