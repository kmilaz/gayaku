import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../navigation.dart';
import '../widgets/app_snackbar.dart';
import 'onboarding_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  /// True while a sign-in request is in flight, so a double tap cannot send two.
  bool _busy = false;

  StreamSubscription<AuthUser?>? _authSubscription;
  bool _navigatedToHome = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = authService.onAuthStateChange.listen((user) {
      if (user != null) {
        _navigateToHome();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (authService.currentUser != null) {
        _navigateToHome();
      }
    });
  }

  void _navigateToHome() {
    if (!mounted || _navigatedToHome) return;
    _navigatedToHome = true;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const NavShell()));
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await authService.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      _navigateToHome();
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await authService.signInWithGoogle();
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isIndonesian
                ? 'Gagal membuka login Google.'
                : 'Failed to open Google sign-in.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _authInputDecoration({
    required String hintText,
    required IconData icon,
    required bool isLight,
    required AppPalette palette,
  }) {
    final mutedColor = isLight ? const Color(0xFF64748B) : palette.inkMuted;
    final fillColor = isLight
        ? const Color(0xFFF1F5F9)
        : palette.canvas.withValues(alpha: 0.5);
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.inter(
        fontSize: 15,
        height: 22 / 15,
        color: mutedColor,
      ),
      prefixIcon: Icon(icon, size: 22, color: mutedColor),
      filled: true,
      fillColor: fillColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFC93B2B), width: 1.5),
      ),
    );
  }

  Future<void> _showForgotPasswordDialog(
    BuildContext context,
    AppPalette palette,
  ) async {
    final resetEmailController = TextEditingController();
    bool isSubmitting = false;

    final isId = isIndonesian;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final dialogBg = isLight ? const Color(0xFFFFFFFF) : palette.sheet;
    final titleColor = isLight ? const Color(0xFF0F172A) : palette.ink;
    final bodyColor = isLight ? const Color(0xFF64748B) : palette.inkMuted;
    final cancelColor = isLight ? const Color(0xFF475569) : palette.inkMuted;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: dialogBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                isId ? 'Reset Kata Sandi' : 'Reset Password',
                style: GoogleFonts.bricolageGrotesque(
                  fontWeight: FontWeight.bold,
                  color: titleColor,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isId
                        ? 'Masukkan email akunmu. Kami akan mengirimkan tautan untuk mereset kata sandi ke email tersebut.'
                        : 'Enter your account email. We will send a password reset link to that email.',
                    style: TextStyle(color: bodyColor, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(color: titleColor),
                    decoration: _authInputDecoration(
                      hintText: 'Email',
                      icon: Icons.email_outlined,
                      isLight: isLight,
                      palette: palette,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(
                    isId ? 'Batal' : 'Cancel',
                    style: TextStyle(
                      color: cancelColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          final email = resetEmailController.text.trim();
                          if (email.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isId
                                      ? 'Email tidak boleh kosong.'
                                      : 'Email cannot be empty.',
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSubmitting = true);

                          try {
                            await authService.requestPasswordReset(email);

                            if (!dialogContext.mounted) return;
                            Navigator.of(dialogContext).pop();

                            if (!mounted) return;
                            showSuccessSnackBar(
                              context,
                              isId
                                  ? 'Tautan reset kata sandi telah dikirim ke email.'
                                  : 'Password reset link has been sent to your email.',
                            );
                          } on AuthException catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (!dialogContext.mounted) return;
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(e.message)));
                          } catch (e) {
                            setDialogState(() => isSubmitting = false);
                            if (!dialogContext.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isId
                                      ? 'Terjadi kesalahan. Coba lagi.'
                                      : 'An error occurred. Please try again.',
                                ),
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC93B2B),
                    foregroundColor: const Color(0xFFFFFFFF),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFFFFFFF),
                          ),
                        )
                      : Text(
                          isId ? 'Kirim' : 'Send',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? const Color(0xFFF8FAFC) : palette.canvas;
    final inkColor = isLight ? const Color(0xFF0F172A) : palette.ink;
    final mutedColor = isLight ? const Color(0xFF64748B) : palette.inkMuted;
    final cardColor = isLight ? const Color(0xFFFFFFFF) : palette.sheet;
    final borderColor = isLight
        ? const Color(0xFFE2E8F0)
        : palette.inkMuted.withValues(alpha: 0.25);
    const terracotta = Color(0xFFC93B2B);

    return ValueListenableBuilder<String>(
      valueListenable: globalLanguage,
      builder: (context, langCode, _) {
        final isId = langCode == 'id';
        return Scaffold(
          backgroundColor: bgColor,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Header Bagian Atas (Light Minimalist)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: terracotta.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.checkroom,
                                color: terracotta,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              "GayaKu",
                              style: GoogleFonts.bricolageGrotesque(
                                fontSize: 24,
                                height: 30 / 24,
                                fontWeight: FontWeight.bold,
                                color: inkColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text(
                          isId ? 'Masuk' : 'Sign In',
                          style: GoogleFonts.bricolageGrotesque(
                            fontSize: 32,
                            height: 38 / 32,
                            fontWeight: FontWeight.bold,
                            color: inkColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isId ? 'Masuk untuk temukan padu padan terbaikmu.' : 'Sign in to discover amazing outfits around you.',
                          style: TextStyle(
                            color: mutedColor,
                            fontSize: 14,
                            height: 20 / 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 2. Card Form Bersih
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: borderColor),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isLight ? 0.05 : 0.25,
                          ),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Input Email
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 22 / 15,
                            color: inkColor,
                          ),
                          decoration: _authInputDecoration(
                            hintText: 'Email',
                            icon: Icons.email_outlined,
                            isLight: isLight,
                            palette: palette,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Input Password
                        TextField(
                          controller: _passwordController,
                          obscureText: true,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 22 / 15,
                            color: inkColor,
                          ),
                          decoration: _authInputDecoration(
                            hintText: isId ? 'Kata Sandi' : 'Password',
                            icon: Icons.lock_outline,
                            isLight: isLight,
                            palette: palette,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Forgot Password Link
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () =>
                                _showForgotPasswordDialog(context, palette),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              isId ? 'Lupa Kata Sandi?' : 'Forgot Password?',
                              style: const TextStyle(
                                color: terracotta,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Tombol Sign In
                        ElevatedButton(
                          onPressed: _busy ? null : _signIn,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: terracotta,
                            foregroundColor: const Color(0xFFFFFFFF),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: Text(
                            isId ? 'Masuk' : 'Sign In',
                            style: const TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 15,
                              height: 20 / 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Pembatas "Or connect using"
                        Row(
                          children: [
                            Expanded(child: Divider(color: borderColor)),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                isId ? 'Atau masuk dengan' : 'Or connect using',
                                style: TextStyle(
                                  color: mutedColor,
                                  fontSize: 12,
                                  height: 16 / 12,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: borderColor)),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Tombol Google Sign-In
                        _buildGoogleButton(
                          label: isId
                              ? 'Masuk dengan Google'
                              : 'Continue with Google',
                          inkColor: inkColor,
                          borderColor: borderColor,
                          cardColor: cardColor,
                          onTap: _busy ? () {} : _signInWithGoogle,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Link ke Registrasi
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        isId ? 'Belum punya akun? ' : "Don't have an account? ",
                        style: TextStyle(
                          fontSize: 15,
                          height: 22 / 15,
                          color: mutedColor,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: Text(
                          isId ? 'Daftar' : 'Sign Up',
                          style: const TextStyle(
                            fontSize: 15,
                            height: 22 / 15,
                            fontWeight: FontWeight.bold,
                            color: terracotta,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const OnboardingScreen(),
                          ),
                        );
                      },
                      icon: Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: mutedColor,
                      ),
                      label: Text(
                        isId ? 'Lihat Panduan Aplikasi' : 'View App Guide',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: mutedColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGoogleButton({
    required String label,
    required Color inkColor,
    required Color borderColor,
    required Color cardColor,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        backgroundColor: cardColor,
        foregroundColor: inkColor,
        minimumSize: const Size(double.infinity, 52),
        side: BorderSide(color: borderColor, width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Text(
          'G',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: inkColor,
        ),
      ),
    );
  }
}
