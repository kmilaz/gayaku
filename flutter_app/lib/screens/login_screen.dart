import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../navigation.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/auth_widgets.dart';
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

  Future<void> _showForgotPasswordDialog(
    BuildContext context,
    AppPalette palette,
  ) async {
    final resetEmailController = TextEditingController();
    bool isSubmitting = false;

    final isId = isIndonesian;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: palette.sheet,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadius.panel,
              ),
              title: Text(
                isId ? 'Reset Kata Sandi' : 'Reset Password',
                style: GoogleFonts.bricolageGrotesque(
                  fontWeight: FontWeight.bold,
                  color: palette.ink,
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
                    style: TextStyle(color: palette.inkMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(color: palette.ink),
                    decoration: authInputDecoration(
                      palette: palette,
                      hintText: 'Email',
                      icon: Icons.email_outlined,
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
                      color: palette.inkMuted,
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
                    backgroundColor: palette.action,
                    foregroundColor: palette.onAction,
                    elevation: 0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.field,
                    ),
                  ),
                  child: isSubmitting
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.onAction,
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
    return ValueListenableBuilder<String>(
      valueListenable: globalLanguage,
      builder: (context, langCode, _) {
        final isId = langCode == 'id';
        return AuthScaffold(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthBrand(),
              const SizedBox(height: 24),
              AuthFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isId ? 'Masuk' : 'Sign In',
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 24,
                        height: 30 / 24,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isId
                          ? 'Masuk untuk temukan padu padan terbaikmu.'
                          : 'Sign in to discover amazing outfits around you.',
                      style: TextStyle(
                        color: palette.inkMuted,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        height: 22 / 15,
                        color: palette.ink,
                      ),
                      decoration: authInputDecoration(
                        palette: palette,
                        hintText: 'Email',
                        icon: Icons.email_outlined,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        height: 22 / 15,
                        color: palette.ink,
                      ),
                      decoration: authInputDecoration(
                        palette: palette,
                        hintText: isId ? 'Kata Sandi' : 'Password',
                        icon: Icons.lock_outline,
                      ),
                    ),
                    const SizedBox(height: 2),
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
                          style: TextStyle(
                            color: palette.actionInk,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _busy ? null : _signIn,
                      style: authPrimaryButtonStyle(palette),
                      child: Text(
                        isId ? 'Masuk' : 'Sign In',
                        style: TextStyle(
                          color: palette.onAction,
                          fontSize: 15,
                          height: 20 / 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: Divider(color: palette.surfaceMuted)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            isId ? 'Atau masuk dengan' : 'Or connect using',
                            style: TextStyle(
                              color: palette.inkMuted,
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: palette.surfaceMuted)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AuthGoogleButton(
                      label: isId
                          ? 'Masuk dengan Google'
                          : 'Continue with Google',
                      onTap: _busy ? () {} : _signInWithGoogle,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isId ? 'Belum punya akun? ' : "Don't have an account? ",
                    style: TextStyle(
                      fontSize: 15,
                      height: 22 / 15,
                      color: palette.inkMuted,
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
                      style: TextStyle(
                        fontSize: 15,
                        height: 22 / 15,
                        fontWeight: FontWeight.w700,
                        color: palette.actionInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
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
                    color: palette.inkMuted,
                  ),
                  label: Text(
                    isId ? 'Lihat Panduan Aplikasi' : 'View App Guide',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.inkMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
