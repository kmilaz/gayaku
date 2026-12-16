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
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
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
                            IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                Icons.arrow_back,
                                size: 24,
                                color: inkColor,
                              ),
                              onPressed: _backToSignIn,
                            ),
                            const SizedBox(width: 14),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: terracotta.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.checkroom,
                                color: terracotta,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'GayaKu',
                              style: GoogleFonts.bricolageGrotesque(
                                fontSize: 22,
                                height: 28 / 22,
                                fontWeight: FontWeight.bold,
                                color: inkColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          isId ? 'Daftar' : 'Sign Up',
                          style: GoogleFonts.bricolageGrotesque(
                            fontSize: 32,
                            height: 38 / 32,
                            fontWeight: FontWeight.bold,
                            color: inkColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isId ? 'Daftar untuk mulai menata lemarimu.' : 'Sign up to discover amazing things near around you.',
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
                        // Full Name
                        TextField(
                          controller: _nameController,
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            height: 22 / 15,
                            color: inkColor,
                          ),
                          decoration: _authInputDecoration(
                            hintText: isId ? 'Nama Lengkap' : 'Full Name',
                            icon: Icons.person_outline,
                            isLight: isLight,
                            palette: palette,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Email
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

                        // Password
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
                        const SizedBox(height: 12),

                        // Indikator Aturan Sandi Real-Time
                        _buildRuleItem(
                          _hasMinLength,
                          isId ? 'Minimal 8 karakter' : 'At least 8 characters',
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

                        const SizedBox(height: 18),

                        // Tombol Sign Up
                        ElevatedButton(
                          onPressed: _busy ? null : _signUp,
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
                            isId ? 'Daftar' : 'Sign Up',
                            style: const TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 15,
                              height: 20 / 15,
                              fontWeight: FontWeight.bold,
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
                          fontSize: 15,
                          height: 22 / 15,
                          color: mutedColor,
                        ),
                      ),
                      GestureDetector(
                        onTap: _backToSignIn,
                        child: Text(
                          isId ? 'Masuk' : 'Sign In',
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
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
