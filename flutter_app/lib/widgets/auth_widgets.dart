import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

const gayakuLogoAsset = 'assets/images/gayaku_logo.png';

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child, this.onBack});

  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Scaffold(
      backgroundColor: palette.canvas,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              palette.accentTint.withValues(alpha: 0.65),
              palette.canvas.withValues(alpha: 0.0),
              palette.action.withValues(alpha: 0.06),
            ],
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
        child: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  onBack == null ? 28 : 76,
                  24,
                  28,
                ),
                child: child,
              ),
              if (onBack != null)
                Positioned(
                  top: 8,
                  left: 20,
                  child: Material(
                    color: palette.sheet.withValues(alpha: 0.85),
                    shape: const CircleBorder(),
                    elevation: 1,
                    shadowColor: palette.ink.withValues(alpha: 0.18),
                    child: IconButton(
                      tooltip: isIndonesian ? 'Kembali' : 'Back',
                      onPressed: onBack,
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: palette.ink,
                        size: 21,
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

class AuthBrand extends StatelessWidget {
  const AuthBrand({super.key, this.logoSize = 88});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Column(
      children: [
        Container(
          width: logoSize,
          height: logoSize,
          decoration: BoxDecoration(
            borderRadius: AppRadius.panel,
            boxShadow: const [AppDecorations.panelShadow],
          ),
          child: ClipRRect(
            borderRadius: AppRadius.panel,
            child: Image.asset(
              gayakuLogoAsset,
              key: const ValueKey('auth-logo'),
              fit: BoxFit.cover,
              semanticLabel: 'GayaKu',
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'GayaKu',
          style: GoogleFonts.bricolageGrotesque(
            fontSize: 26,
            height: 32 / 26,
            fontWeight: FontWeight.w700,
            color: palette.ink,
          ),
        ),
      ],
    );
  }
}

class AuthFormCard extends StatelessWidget {
  const AuthFormCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: palette.sheet.withValues(alpha: 0.92),
        borderRadius: AppRadius.hero,
        border: Border.all(color: palette.surfaceMuted.withValues(alpha: 0.55)),
        boxShadow: const [AppDecorations.panelShadow],
      ),
      child: child,
    );
  }
}

InputDecoration authInputDecoration({
  required AppPalette palette,
  required String hintText,
  required IconData icon,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: GoogleFonts.inter(
      fontSize: 15,
      height: 22 / 15,
      color: palette.inkMuted,
    ),
    prefixIcon: Icon(icon, size: 22, color: palette.inkMuted),
    filled: true,
    fillColor: palette.canvas.withValues(alpha: 0.72),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: OutlineInputBorder(
      borderRadius: AppRadius.field,
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: AppRadius.field,
      borderSide: BorderSide(
        color: palette.surfaceMuted.withValues(alpha: 0.7),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: AppRadius.field,
      borderSide: BorderSide(color: palette.action, width: 1.5),
    ),
  );
}

ButtonStyle authPrimaryButtonStyle(AppPalette palette) {
  return ElevatedButton.styleFrom(
    backgroundColor: palette.action,
    foregroundColor: palette.onAction,
    elevation: 0,
    minimumSize: const Size(double.infinity, 54),
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.pill),
    textStyle: GoogleFonts.inter(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w700,
    ),
  );
}

class AuthGoogleButton extends StatelessWidget {
  const AuthGoogleButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: palette.canvas.withValues(alpha: 0.55),
        foregroundColor: palette.ink,
        minimumSize: const Size(double.infinity, 52),
        side: BorderSide(
          color: palette.surfaceMuted.withValues(alpha: 0.9),
          width: 1.2,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.field),
      ),
      icon: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: palette.sheet,
          borderRadius: AppRadius.chip,
          border: Border.all(
            color: palette.surfaceMuted.withValues(alpha: 0.8),
          ),
        ),
        child: Text(
          'G',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: palette.ink,
          ),
        ),
      ),
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: palette.ink,
        ),
      ),
    );
  }
}
