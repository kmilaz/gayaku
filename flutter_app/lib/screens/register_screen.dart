import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_widgets.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  /// True while the sign-up request is in flight, so a double tap cannot send two.
  bool _busy = false;

  String _password = '';

  bool get _hasMinLength => _password.length >= 8;
  bool get _hasUppercase => RegExp(r'[A-Z]').hasMatch(_password);
  bool get _hasLowercase => RegExp(r'[a-z]').hasMatch(_password);
  bool get _hasDigit => RegExp(r'\d').hasMatch(_password);

  bool get _isPasswordValid =>
      _hasMinLength && _hasUppercase && _hasLowercase && _hasDigit;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() {
    setState(() {
      _password = _passwordController.text;
    });
  }

  @override
  void dispose() {
    _passwordController.removeListener(_onPasswordChanged);
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _backToSignIn() {
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  Future<void> _signUp() async {
    final isId = isIndonesian;
    if (!_isPasswordValid) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isId
                  ? 'Kata sandi harus minimal 8 karakter, ada huruf besar, huruf kecil, dan angka.'
                  : 'Password must be at least 8 characters with uppercase, lowercase, and a number.',
            ),
          ),
        );
      return;
    }

    setState(() => _busy = true);
    try {
      final user = await authService.signUp(
        email: _emailController.text,
        password: _passwordController.text,
        displayName: _nameController.text,
      );
      if (!mounted) return;
      if (user == null) {
        // The project wants the email confirmed first, so there is no session
        // to open Home with. Say so and go back to Sign In.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isId
                  ? 'Periksa email kamu untuk konfirmasi akun.'
                  : 'Check your email to confirm the account.',
            ),
          ),
        );
        Navigator.of(context).pop();
        return;
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OnboardingScreen()),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildRuleItem(bool met, String label, AppPalette palette) {
    final color = met ? palette.accentInk : palette.inkMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 12,
                height: 16 / 12,
                color: color,
                fontWeight: met ? FontWeight.w500 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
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
          onBack: _backToSignIn,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthBrand(),
              const SizedBox(height: 20),
              AuthFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isId ? 'Daftar' : 'Sign Up',
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 24,
                        height: 30 / 24,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isId ? 'Daftar untuk mulai menata lemarimu.' : 'Sign up to discover amazing things near around you.',
                      style: TextStyle(
                        color: palette.inkMuted,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _nameController,
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        height: 22 / 15,
                        color: palette.ink,
                      ),
                      decoration: authInputDecoration(
                        palette: palette,
                        hintText: isId ? 'Nama Lengkap' : 'Full Name',
                        icon: Icons.person_outline,
                      ),
                    ),
                    const SizedBox(height: 14),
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
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                      decoration: BoxDecoration(
                        color: palette.canvas.withValues(alpha: 0.65),
                        borderRadius: AppRadius.field,
                        border: Border.all(
                          color: palette.surfaceMuted.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        children: [
                          _buildRuleItem(
                            _hasMinLength,
                            isId
                                ? 'Minimal 8 karakter'
                                : 'At least 8 characters',
                            palette,
                          ),
                          _buildRuleItem(
                            _hasUppercase,
                            isId
                                ? 'Mengandung minimal 1 huruf besar (A-Z)'
                                : 'Contains at least 1 uppercase letter (A-Z)',
                            palette,
                          ),
                          _buildRuleItem(
                            _hasLowercase,
                            isId
                                ? 'Mengandung minimal 1 huruf kecil (a-z)'
                                : 'Contains at least 1 lowercase letter (a-z)',
                            palette,
                          ),
                          _buildRuleItem(
                            _hasDigit,
                            isId
                                ? 'Mengandung minimal 1 angka (0-9)'
                                : 'Contains at least 1 number (0-9)',
                            palette,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _busy ? null : _signUp,
                      style: authPrimaryButtonStyle(palette),
                      child: Text(
                        isId ? 'Daftar' : 'Sign Up',
                        style: TextStyle(
                          color: palette.onAction,
                          fontSize: 15,
                          height: 20 / 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isId ? 'Sudah punya akun? ' : 'Already have an account? ',
                    style: TextStyle(
                      fontSize: 15,
                      height: 22 / 15,
                      color: palette.inkMuted,
                    ),
                  ),
                  GestureDetector(
                    onTap: _backToSignIn,
                    child: Text(
                      isId ? 'Masuk' : 'Sign In',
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
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}
