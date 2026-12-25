import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Four circular shortcuts; each one opens a real destination.
class QuickActions extends StatelessWidget {
  const QuickActions({
    super.key,
    required this.onScanTap,
    required this.onFavoriteTap,
    required this.onStyleStudioTap,
    required this.onPlannerTap,
  });

  final VoidCallback onScanTap;
  final VoidCallback onFavoriteTap;
  final VoidCallback onStyleStudioTap;
  final VoidCallback onPlannerTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: globalLanguage,
      builder: (context, langCode, _) {
        final isId = langCode == 'id';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isId ? 'Aksi Cepat' : 'Quick Actions',
              style: GoogleFonts.bricolageGrotesque(
                fontSize: 24,
                height: 30 / 24,
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).ink,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _QuickActionButton(
                    label: isId ? 'Tambah Item' : 'Add Item',
                    icon: Icons.add_rounded,
                    background: AppColors.of(context).action,
                    foreground: AppColors.of(context).onAction,
                    onTap: onScanTap,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    label: isId ? 'Favoritmu' : 'Your Favorite',
                    icon: Icons.favorite_outline,
                    background: AppColors.of(context).accentTint,
                    foreground: AppColors.of(context).accentInk,
                    onTap: onFavoriteTap,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    label: isId ? 'Tanya Gaya' : 'Style Studio',
                    icon: Icons.auto_awesome_outlined,
                    background: AppColors.of(context).surfaceMuted,
                    foreground: AppColors.of(context).accentInk,
                    onTap: onStyleStudioTap,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _QuickActionButton(
                    label: isId ? 'Atur Jadwal' : 'Plan Week',
                    icon: Icons.calendar_month_outlined,
                    background: AppColors.of(context).accentTint,
                    foreground: AppColors.of(context).accentInk,
                    onTap: onPlannerTap,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.panel,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: background,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: foreground, size: 24),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 18,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
