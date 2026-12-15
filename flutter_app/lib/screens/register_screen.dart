import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../navigation.dart';
import 'login_screen.dart';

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
      Navigator.of(context)
          .pushReplacement(MaterialPageRoute(builder: (_) => const NavShell()));
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildRuleItem(bool met, String label, AppPalette palette) {
    final color = met ? Colors.green.shade400 : palette.inkMuted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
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
        return Scaffold(
          backgroundColor: palette.canvas,
          body: Stack(
            children: [
              // 1. Header Bagian Atas
              Container(
                // A fixed 35% header overflowed on short screens; a min height
                // lets it grow instead.
                constraints: BoxConstraints(
                  minHeight: MediaQuery.sizeOf(context).height * 0.35,
                ),
                width: double.infinity,
                color: palette.action,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 48,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 34),
                    Text(
                      isId ? 'Daftar' : 'Sign Up',
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 32,
                        height: 38 / 32,
                        fontWeight: FontWeight.bold,
                        color: palette.onAction,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isId ? 'Daftar untuk mulai menata lemarimu.' : 'Sign up to discover amazing things near around you.',
                      style: TextStyle(
                        color: palette.onAction.withValues(alpha: 0.85),
                        fontSize: 13,
                        height: 18 / 13,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Card Form Melayang
              SingleChildScrollView(
                child: Column(
                  children: [
                    SizedBox(height: MediaQuery.of(context).size.height * 0.28),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: palette.sheet,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [AppDecorations.cardShadow],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Full Name
                          TextField(
                            controller: _nameController,
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              height: 23 / 16,
                              color: palette.ink,
                            ),
                            decoration: InputDecoration(
                              hintText: isId ? 'Nama Lengkap' : 'Full Name',
                              hintStyle: GoogleFonts.inter(
                                fontSize: 16,
                                height: 23 / 16,
                                color: palette.inkMuted,
                              ),
                              prefixIcon: Icon(
                                Icons.person_outline,
                                size: 22,
                                color: palette.inkMuted,
                              ),
                              filled: true,
                              fillColor: palette.canvas.withValues(alpha: 0.5),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Email
                          TextField(
                            controller: _emailController,
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              height: 23 / 16,
                              color: palette.ink,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Email',
                              hintStyle: GoogleFonts.inter(
                                fontSize: 16,
                                height: 23 / 16,
                                color: palette.inkMuted,
                              ),
                              prefixIcon: Icon(
                                Icons.email_outlined,
                                size: 22,
                                color: palette.inkMuted,
                              ),
                              filled: true,
                              fillColor: palette.canvas.withValues(alpha: 0.5),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Password
                          TextField(
                            controller: _passwordController,
                            obscureText: true,
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              height: 23 / 16,
                              color: palette.ink,
                            ),
                            decoration: InputDecoration(
                              hintText: isId ? 'Kata Sandi' : 'Password',
                              hintStyle: GoogleFonts.inter(
                                fontSize: 16,
                                height: 23 / 16,
                                color: palette.inkMuted,
                              ),
                              prefixIcon: Icon(
                                Icons.lock_outline,
                                size: 22,
                                color: palette.inkMuted,
                              ),
                              filled: true,
                              fillColor: palette.canvas.withValues(alpha: 0.5),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Indikator Aturan Sandi Real-Time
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

                          const SizedBox(height: 16),

                          // Tombol Sign Up
                          ElevatedButton(
                            onPressed: _busy ? null : _signUp,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: palette.action,
                              foregroundColor: palette.onAction,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              isId ? 'Daftar' : 'Sign Up',
                              style: TextStyle(
                                color: palette.onAction,
                                fontSize: 13,
                                height: 18 / 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Link Kembali ke Sign In
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isId
                              ? 'Sudah punya akun? '
                              : 'Already have an account? ',
                          style: TextStyle(
                            fontSize: 16,
                            height: 23 / 16,
                            color: palette.inkMuted,
                          ),
                        ),
                        GestureDetector(
                          onTap: _backToSignIn,
                          child: Text(
                            isId ? 'Masuk' : 'Sign In',
                            style: TextStyle(
                              fontSize: 16,
                              height: 23 / 16,
                              fontWeight: FontWeight.bold,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),

              // 3. Tombol Panah Kembali di Atas Agar Tidak Terhalang ScrollView
              Positioned(
                top: 48,
                left: 24,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    Icons.arrow_back,
                    size: 22,
                    color: palette.onAction,
                  ),
                  onPressed: _backToSignIn,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
