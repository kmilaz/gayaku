import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/wardrobe.dart';
import '../navigation.dart';
import '../state/outfit_store.dart';
import '../state/planner_store.dart';
import '../state/wardrobe_store.dart';
import '../state/wardrobe_sync.dart';
import '../theme/app_theme.dart';
import '../widgets/home_bottom_nav.dart';
import '../widgets/note.dart';
import '../widgets/placeholder_image.dart';
import '../widgets/app_snackbar.dart';

DateTime _mondayOf(DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

class WeeklyPlanner extends StatefulWidget {
  const WeeklyPlanner({super.key, this.showNav = true});

  /// False inside `NavShell`, which draws the one shared bar.
  final bool showNav;

  @override
  State<WeeklyPlanner> createState() => _WeeklyPlannerState();
}

class _WeeklyPlannerState extends State<WeeklyPlanner> {
  static List<String> get _fullDayNames => isIndonesian
      ? const ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu']
      : const [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ];

  static List<String> get _monthNames => isIndonesian
      ? const [
          'JANUARI',
          'FEBRUARI',
          'MARET',
          'APRIL',
          'MEI',
          'JUNI',
          'JULI',
          'AGUSTUS',
          'SEPTEMBER',
          'OKTOBER',
          'NOVEMBER',
          'DESEMBER',
        ]
      : const [
          'JANUARY',
          'FEBRUARY',
          'MARCH',
          'APRIL',
          'MAY',
          'JUNE',
          'JULY',
          'AUGUST',
          'SEPTEMBER',
          'OCTOBER',
          'NOVEMBER',
          'DECEMBER',
        ];

  DateTime _weekStart = _mondayOf(DateTime.now());
  int _selectedDay = 0;

  /// The plan as look cards. Rows come from Supabase and are re-rendered when
  /// the plan, the combinations or the catalog change.
  Map<DateTime, _PlannedOutfit> get _outfits => _renderPlan(
    plannerEntries.value,
    savedOutfits.value,
    wardrobeItems.value,
  );

  @override
  void initState() {
    super.initState();
    _selectedDay = _dayIndexFor(DateTime.now(), _weekStart);
    plannerEntries.addListener(_refresh);
    savedOutfits.addListener(_refresh);
    wardrobeItems.addListener(_refresh);
    unawaited(_initBackendData());
  }

  Future<void> _initBackendData() async {
    try {
      await loadWardrobeFromBackend();
      await loadOutfitsFromBackend();
      await loadPlannerFromBackend();
    } catch (error) {
      _showBackendError(error);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _showBackendError(Object error) {
    if (!mounted) return;
    final message = error is OutfitException
        ? error.message
        : 'Gagal memuat data planner. Coba lagi.';
    showNote(context, message);
  }

  @override
  void dispose() {
    plannerEntries.removeListener(_refresh);
    savedOutfits.removeListener(_refresh);
    wardrobeItems.removeListener(_refresh);
    super.dispose();
  }

  List<DateTime> get _weekDates =>
      List.generate(7, (index) => _weekStart.add(Duration(days: index)));

  /// Index 0..6 for [date] in [weekStart], or 0 when it is another week.
  int _dayIndexFor(DateTime date, DateTime weekStart) {
    final day = DateTime(date.year, date.month, date.day);
    final diff = day.difference(weekStart).inDays;
    return diff >= 0 && diff < 7 ? diff : 0;
  }

  void _changeWeek(int amount) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: amount * 7));
    });
  }

  void _jumpToToday() {
    final today = DateTime.now();
    setState(() {
      _weekStart = _mondayOf(today);
      _selectedDay = _dayIndexFor(today, _weekStart);
    });
  }

  String _weekHeader(List<DateTime> dates) {
    final start = dates.first;
    final end = dates.last;
    final startMonth = _monthNames[start.month - 1];
    final endMonth = _monthNames[end.month - 1];
    if (start.year == end.year && start.month == end.month) {
      return '$startMonth ${start.year}';
    }
    final startLabel = '$startMonth ${start.year}';
    final endLabel = start.year == end.year
        ? endMonth
        : '$endMonth ${end.year}';
    return '$startLabel - $endLabel';
  }

  Future<void> _editOutfit(DateTime date) async {
    final current = _outfits[date];
    final result = await showDialog<PlannerEntry>(
      context: context,
      builder: (_) => _PlanOutfitDialog(day: date, current: current),
    );
    if (result == null || !mounted) return;
    try {
      await savePlannerEntry(result);
      if (mounted) {
        showSuccessSnackBar(
          context,
          isIndonesian
              ? 'Jadwal outfit berhasil disimpan'
              : 'Outfit schedule saved',
        );
      }
    } catch (error) {
      _showBackendError(error);
    }
  }

  Future<void> _toggleComplete(DateTime date) async {
    final outfit = _outfits[date];
    if (outfit == null) return;
    try {
      await savePlannerEntry(
        PlannerEntry(
          day: date,
          outfitId: outfit.outfitId,
          occasion: outfit.occasion,
          complete: !outfit.complete,
        ),
      );
    } catch (error) {
      _showBackendError(error);
    }
  }

  Future<void> _confirmClearOutfit(DateTime date) async {
    final palette = AppColors.of(context);
    final shouldClear = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: palette.sheet,
        title: Text(
          isIndonesian ? 'Hapus jadwal hari ini?' : 'Clear this day?',
          style: GoogleFonts.bricolageGrotesque(
            fontSize: 24,
            height: 30 / 24,
            fontWeight: FontWeight.bold,
            color: palette.ink,
          ),
        ),
        content: Text(
          isIndonesian
              ? 'Tindakan ini akan menghapus outfit yang dijadwalkan untuk hari ini.'
              : 'This will remove the outfit planned for this day.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isIndonesian ? 'Batal' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.action,
              foregroundColor: palette.onAction,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(isIndonesian ? 'Hapus' : 'Clear'),
          ),
        ],
      ),
    );
    if (shouldClear != true || !mounted) return;
    try {
      await deletePlannerEntry(date);
      if (mounted) {
        showSuccessSnackBar(
          context,
          isIndonesian
              ? 'Jadwal outfit berhasil dihapus'
              : 'Outfit schedule cleared',
        );
      }
    } catch (error) {
      _showBackendError(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final dates = _weekDates;
    final selectedDate = dates[_selectedDay];
    final outfit = _outfits[selectedDate];
    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                color: palette.action,
                backgroundColor: palette.sheet,
                onRefresh: () async {
                  try {
                    await loadWardrobeFromBackend();
                    await loadOutfitsFromBackend();
                    await loadPlannerFromBackend();
                  } catch (error) {
                    _showBackendError(error);
                  }
                },
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final heroHeight = (constraints.maxHeight - 248).clamp(
                      240.0,
                      520.0,
                    );
                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 20).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                _PlannerRoundButton(
                                  icon: Icons.today_outlined,
                                  tooltip: isIndonesian ? 'Hari ini' : 'Today',
                                  onTap: _jumpToToday,
                                ),
                                Expanded(
                                  child: Text(
                                    isIndonesian
                                        ? 'Kalender Outfit'
                                        : 'Outfit Calendar',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.bricolageGrotesque(
                                      fontSize: 20,
                                      height: 26 / 20,
                                      fontWeight: FontWeight.bold,
                                      color: palette.ink,
                                    ),
                                  ),
                                ),
                                _PlannerRoundButton(
                                  icon: Icons.person_outline,
                                  tooltip: isIndonesian ? 'Profil' : 'Profile',
                                  background: palette.surfaceMuted,
                                  onTap: () => openNavDestination(context, 4),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: isIndonesian
                                      ? 'Minggu lalu'
                                      : 'Previous week',
                                  onPressed: () => _changeWeek(-1),
                                  icon: const Icon(
                                    Icons.chevron_left,
                                    size: 20,
                                  ),
                                  color: palette.accentInk,
                                  visualDensity: VisualDensity.compact,
                                ),
                                Expanded(
                                  child: Text(
                                    _weekHeader(dates),
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      height: 18 / 13,
                                      fontWeight: FontWeight.w600,
                                      color: palette.inkMuted,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: isIndonesian
                                      ? 'Minggu depan'
                                      : 'Next week',
                                  onPressed: () => _changeWeek(1),
                                  icon: const Icon(
                                    Icons.chevron_right,
                                    size: 20,
                                  ),
                                  color: palette.accentInk,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _fullDayNames[selectedDate.weekday - 1],
                                        style: GoogleFonts.bricolageGrotesque(
                                          fontSize: 24,
                                          height: 30 / 24,
                                          fontWeight: FontWeight.bold,
                                          color: palette.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${selectedDate.day} ${_monthTitle(selectedDate.month)}',
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          height: 18 / 13,
                                          color: palette.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_isSameDay(selectedDate, DateTime.now()))
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.accentTint,
                                      borderRadius: AppRadius.pill,
                                    ),
                                    child: Text(
                                      isIndonesian ? 'Hari ini' : 'Today',
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        height: 18 / 13,
                                        fontWeight: FontWeight.w600,
                                        color: palette.ink,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: heroHeight,
                              child: outfit == null
                                  ? _PlannerEmptyHero(
                                      dayName:
                                          _fullDayNames[selectedDate.weekday -
                                              1],
                                      onPlan: () => _editOutfit(selectedDate),
                                    )
                                  : _FeaturedOutfit(
                                      outfit: outfit,
                                      onEdit: () => _editOutfit(selectedDate),
                                      onToggleComplete: () =>
                                          _toggleComplete(selectedDate),
                                      onClear: () =>
                                          _confirmClearOutfit(selectedDate),
                                    ),
                            ),
                            const SizedBox(height: 14),
                            _WeekDateStrip(
                              dates: dates,
                              selectedDay: _selectedDay,
                              monthNames: _monthNames,
                              onSelect: (index) =>
                                  setState(() => _selectedDay = index),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (widget.showNav)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: HomeBottomNav(
                  currentIndex: 3,
                  onTap: (index) => openNavDestination(context, index),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _monthTitle(int month) {
    final raw = _monthNames[month - 1].toLowerCase();
    return '${raw[0].toUpperCase()}${raw.substring(1)}';
  }
}

class _PlanOutfitDialog extends StatefulWidget {
  const _PlanOutfitDialog({required this.day, required this.current});

  final DateTime day;
  final _PlannedOutfit? current;

  @override
  State<_PlanOutfitDialog> createState() => _PlanOutfitDialogState();
}

class _PlanOutfitDialogState extends State<_PlanOutfitDialog> {
  late final TextEditingController _occasionController = TextEditingController(
    text: widget.current?.occasion ?? '',
  );
  String? _selectedOutfitId;

  @override
  void initState() {
    super.initState();
    _selectedOutfitId = widget.current?.outfitId;
    _occasionController.addListener(_refresh);
    if (savedOutfits.value.isEmpty) {
      loadOutfitsFromBackend().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _refresh() {
    setState(() {});
  }

  @override
  void dispose() {
    _occasionController.removeListener(_refresh);
    _occasionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final current = widget.current;
    return AlertDialog(
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      title: Text(
        current == null
            ? (isIndonesian ? 'Rencanakan outfit' : 'Plan outfit')
            : (isIndonesian ? 'Edit outfit' : 'Edit outfit'),
        style: GoogleFonts.bricolageGrotesque(
          fontSize: 24,
          height: 30 / 24,
          fontWeight: FontWeight.bold,
          color: palette.ink,
        ),
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 410,
        child: Column(
          children: [
            TextField(
              controller: _occasionController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: isIndonesian ? 'Acara' : 'Occasion',
                hintText: isIndonesian
                    ? 'mis. Kerja, makan malam, atau akhir pekan'
                    : 'e.g. Work, dinner, or weekend',
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: savedOutfits.value.isEmpty
                  ? Center(
                      child: Text(
                        isIndonesian
                            ? 'Belum ada kombinasi. Simpan satu di tab Kombinasi.'
                            : 'No combinations yet. Save one in the Combinations tab.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: palette.inkMuted,
                        ),
                      ),
                    )
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 158,
                          ),
                      itemCount: savedOutfits.value.length,
                      itemBuilder: (context, index) {
                        final outfit = savedOutfits.value[index];
                        final look = lookFromOutfit(
                          outfit,
                          wardrobeItems.value,
                        );
                        final isSelected = _selectedOutfitId == outfit.id;
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            side: BorderSide(
                              color: isSelected
                                  ? palette.accentInk
                                  : Colors.transparent,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: InkWell(
                            onTap: () => setState(() {
                              _selectedOutfitId = outfit.id;
                            }),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      PlaceholderImage(
                                        imagePath: look.imagePath,
                                        icon: Icons.checkroom_outlined,
                                      ),
                                      if (isSelected)
                                        Positioned(
                                          top: 8,
                                          right: 8,
                                          child: Icon(
                                            Icons.check_circle,
                                            color: palette.accentInk,
                                            shadows: [
                                              Shadow(
                                                color: palette.ink.withValues(
                                                  alpha: 0.35,
                                                ),
                                                blurRadius: 5,
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    look.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: palette.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(isIndonesian ? 'Batal' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: palette.action,
            foregroundColor: palette.onAction,
          ),
          onPressed:
              _selectedOutfitId == null ||
                  _occasionController.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  PlannerEntry(
                    day: widget.day,
                    outfitId: _selectedOutfitId!,
                    occasion: _occasionController.text.trim(),
                    complete: current?.complete ?? false,
                  ),
                ),
          child: Text(isIndonesian ? 'Simpan' : 'Save'),
        ),
      ],
    );
  }
}

class _FeaturedOutfit extends StatelessWidget {
  const _FeaturedOutfit({
    required this.outfit,
    required this.onEdit,
    required this.onToggleComplete,
    required this.onClear,
  });

  final _PlannedOutfit outfit;
  final VoidCallback onEdit;
  final VoidCallback onToggleComplete;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final items = outfit.look.items;
    return ClipRRect(
      borderRadius: AppRadius.hero,
      child: Container(
        color: palette.surfaceMuted,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (items.isEmpty)
              Center(
                child: Icon(
                  Icons.checkroom_outlined,
                  size: 96,
                  color: palette.accentInk,
                ),
              )
            else
              _OutfitCollage(items: items),
            Positioned(
              top: 14,
              left: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.sheet,
                  borderRadius: AppRadius.pill,
                  boxShadow: const [AppDecorations.panelShadow],
                ),
                child: Text(
                  outfit.occasion.isEmpty ? outfit.look.title : outfit.occasion,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ),
            ),
            if (outfit.complete)
              Positioned(
                top: 14,
                right: 14,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: palette.accentTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: palette.accentInk,
                  ),
                ),
              ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 14,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _RoundActionButton(
                    key: const ValueKey('mark-complete'),
                    icon: outfit.complete
                        ? Icons.check_circle
                        : Icons.check_circle_outline,
                    tooltip: outfit.complete
                        ? (isIndonesian
                              ? 'Tandai belum selesai'
                              : 'Mark as planned')
                        : (isIndonesian ? 'Tandai selesai' : 'Mark complete'),
                    background: outfit.complete
                        ? palette.accentTint
                        : palette.sheet,
                    foreground: outfit.complete
                        ? palette.accentInk
                        : palette.ink,
                    onTap: onToggleComplete,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FilledButton(
                      onPressed: onEdit,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.action,
                        foregroundColor: palette.onAction,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.pill,
                        ),
                        textStyle: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(
                        isIndonesian ? 'Atur outfit' : 'Edit outfit',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: palette.sheet,
                    shape: const CircleBorder(),
                    elevation: 2,
                    shadowColor: palette.ink.withValues(alpha: 0.25),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: PopupMenuButton<_PlannerAction>(
                        tooltip: isIndonesian
                            ? 'Opsi outfit'
                            : 'Outfit options',
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.more_horiz, color: palette.ink),
                        color: palette.sheet,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadius.panel,
                        ),
                        onSelected: (action) {
                          switch (action) {
                            case _PlannerAction.edit:
                              onEdit();
                            case _PlannerAction.clear:
                              onClear();
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: _PlannerAction.edit,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: palette.ink,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  isIndonesian ? 'Edit outfit' : 'Edit outfit',
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: _PlannerAction.clear,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: palette.actionInk,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  isIndonesian
                                      ? 'Hapus jadwal'
                                      : 'Clear schedule',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _PlannerAction { edit, clear }

class _PlannerEmptyHero extends StatelessWidget {
  const _PlannerEmptyHero({required this.dayName, required this.onPlan});

  final String dayName;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: AppRadius.hero,
      ),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checkroom_outlined, size: 64, color: palette.accentInk),
            const SizedBox(height: 12),
            Text(
              isIndonesian
                  ? 'Belum ada rencana untuk $dayName'
                  : 'Nothing planned for $dayName',
              textAlign: TextAlign.center,
              style: GoogleFonts.bricolageGrotesque(
                fontSize: 20,
                height: 26 / 20,
                fontWeight: FontWeight.bold,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onPlan,
              icon: const Icon(Icons.add, size: 18),
              label: Text(isIndonesian ? 'Rencanakan outfit' : 'Plan outfit'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.action,
                foregroundColor: palette.onAction,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.pill,
                ),
                textStyle: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutfitCollage extends StatelessWidget {
  const _OutfitCollage({required this.items});

  final List<LookItem> items;

  static const _tilts = [-0.035, 0.03, -0.02, 0.04, -0.03];

  List<Rect> _rectsFor(Size size, int count) {
    final w = size.width;
    final h = size.height;
    if (count == 1) {
      return [Rect.fromLTWH(w * 0.18, h * 0.08, w * 0.64, h * 0.62)];
    }
    final slots = [
      Rect.fromLTWH(w * 0.22, h * 0.04, w * 0.56, h * 0.40),
      Rect.fromLTWH(w * 0.05, h * 0.28, w * 0.43, h * 0.35),
      Rect.fromLTWH(w * 0.55, h * 0.36, w * 0.40, h * 0.32),
      Rect.fromLTWH(w * 0.34, h * 0.54, w * 0.32, h * 0.25),
      Rect.fromLTWH(w * 0.73, h * 0.60, w * 0.23, h * 0.19),
    ];
    if (count == 2) return [slots[0], slots[1]];
    return slots.take(count).toList();
  }

  IconData _iconFor(LookItem item) {
    return switch (item.icon) {
      'shoe' || 'shoes' => Icons.directions_walk_outlined,
      'accessory' || 'accessories' => Icons.diamond_outlined,
      _ => Icons.checkroom_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final rects = _rectsFor(constraints.biggest, items.length);
        return Stack(
          children: [
            for (var i = 0; i < rects.length && i < items.length; i++)
              Positioned.fromRect(
                rect: rects[i],
                child: Transform.rotate(
                  angle: _tilts[i % _tilts.length],
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      borderRadius: AppRadius.panel,
                      boxShadow: [AppDecorations.panelShadow],
                    ),
                    child: ClipRRect(
                      borderRadius: AppRadius.panel,
                      child: PlaceholderImage(
                        imagePath: items[i].imagePath,
                        icon: _iconFor(items[i]),
                        color: palette.sheet,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WeekDateStrip extends StatelessWidget {
  const _WeekDateStrip({
    required this.dates,
    required this.selectedDay,
    required this.monthNames,
    required this.onSelect,
  });

  final List<DateTime> dates;
  final int selectedDay;
  final List<String> monthNames;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < dates.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Semantics(
                button: true,
                selected: i == selectedDay,
                label: '${dates[i].day} ${monthNames[dates[i].month - 1]}',
                child: GestureDetector(
                  onTap: () => onSelect(i),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: AppMotion.state,
                    height: i == selectedDay ? 64 : 52,
                    decoration: BoxDecoration(
                      color: i == selectedDay
                          ? palette.accentTint
                          : palette.sheet,
                      borderRadius: AppRadius.field,
                      border: i == selectedDay
                          ? Border.all(color: palette.accentInk, width: 1.5)
                          : null,
                      boxShadow: i == selectedDay
                          ? const [AppDecorations.cardShadow]
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          monthNames[dates[i].month - 1].substring(0, 3),
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            height: 13 / 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                            color: i == selectedDay
                                ? palette.accentInk
                                : palette.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${dates[i].day}',
                          style: GoogleFonts.bricolageGrotesque(
                            fontSize: i == selectedDay ? 18 : 15,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                            color: palette.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PlannerRoundButton extends StatelessWidget {
  const _PlannerRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Material(
      color: background ?? palette.accentTint,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, size: 22, color: palette.accentInk),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      ),
    );
  }
}

class _RoundActionButton extends StatelessWidget {
  const _RoundActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Material(
      color: background,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: palette.ink.withValues(alpha: 0.25),
      child: SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 22, color: foreground),
        ),
      ),
    );
  }
}

class _PlannedOutfit {
  const _PlannedOutfit({
    required this.outfitId,
    required this.look,
    required this.occasion,
    required this.complete,
  });

  /// `outfit_looks.id`, the row the plan points at.
  final String outfitId;
  final Look look;
  final String occasion;
  final bool complete;
}

/// Joins planner rows with the combinations they point at. A row whose
/// combination is gone (or not loaded yet) is skipped, not faked.
Map<DateTime, _PlannedOutfit> _renderPlan(
  Map<DateTime, PlannerEntry> entries,
  List<SavedOutfit> outfits,
  List<WardrobeItem> catalog,
) {
  final byId = {for (final outfit in outfits) outfit.id: outfit};
  final plan = <DateTime, _PlannedOutfit>{};
  for (final entry in entries.entries) {
    final outfit = byId[entry.value.outfitId];
    if (outfit == null) continue;
    plan[dayKey(entry.key)] = _PlannedOutfit(
      outfitId: outfit.id,
      look: lookFromOutfit(outfit, catalog),
      occasion: entry.value.occasion,
      complete: entry.value.complete,
    );
  }
  return plan;
}
