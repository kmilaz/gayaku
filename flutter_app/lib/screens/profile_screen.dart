import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../navigation.dart';
import '../models/wardrobe.dart';
import '../services/auth_service.dart';
import '../state/outfit_store.dart';
import '../state/planner_store.dart';
import '../state/wardrobe_store.dart';
import '../theme/app_theme.dart';
import '../widgets/home_bottom_nav.dart';
import '../widgets/app_snackbar.dart';
import 'login_screen.dart';
import 'onboarding_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.showNav = true});

  /// False inside `NavShell`, which draws the one shared bar.
  final bool showNav;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _userName = '';
  String? _photoUrl;
  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  // --- AMBIL DATA PROFIL DARI SUPABASE ---
  Future<void> _loadUserProfile() async {
    final user = authService.currentUser;
    if (user == null) return;

    final initialName = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : user.email.split('@').first;

    setState(() {
      _userName = initialName;
    });
    globalUserName.value = initialName; // Sinkronisasi awal state reaktif

    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('display_name, photo_url')
          .eq('id', user.id)
          .maybeSingle();

      if (data != null && mounted) {
        final dbName = data['display_name'] as String?;
        final fetchedName = (dbName != null && dbName.trim().isNotEmpty)
            ? dbName.trim()
            : _userName;

        setState(() {
          _userName = fetchedName;
          _photoUrl = data['photo_url'] as String?;
        });

        // Update juga nilai global agar Home langsung mengikuti data dari database
        globalUserName.value = fetchedName;
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
    }
  }

  void _showNotificationsBottomSheet(AppPalette palette, bool isId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return ValueListenableBuilder<bool>(
          valueListenable: globalNotificationsEnabled,
          builder: (context, isEnabled, _) {
            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isId ? 'Pengaturan Notifikasi' : 'Notification Settings',
                    style: GoogleFonts.bricolageGrotesque(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isId
                        ? 'Terima pengingat harian untuk mengecek atau merencanakan outfit.'
                        : 'Receive daily reminders to check or plan your outfits.',
                    style: TextStyle(fontSize: 13, color: palette.inkMuted),
                  ),
                  const SizedBox(height: 24),
                  SwitchListTile(
                    title: Text(
                      isId ? 'Pengingat Harian' : 'Daily Reminder',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    subtitle: Text(
                      isId
                          ? 'Notifikasi pukul 07:00 pagi'
                          : 'Notification at 07:00 AM',
                      style: TextStyle(fontSize: 12, color: palette.inkMuted),
                    ),
                    value: isEnabled,
                    activeThumbColor: palette.accent,
                    onChanged: (val) {
                      globalNotificationsEnabled.value = val;
                    },
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showDataPrivacyBottomSheet(AppPalette palette, bool isId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isId ? 'Data & Kebijakan Privasi' : 'Data & Privacy Policy',
                style: GoogleFonts.bricolageGrotesque(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isId
                    ? 'Aplikasi ini menjaga kerahasiaan data lemari pakaian dan profil Anda. Seluruh data disimpan secara aman menggunakan sistem penyimpanan lokal dan *cloud*, serta hanya digunakan untuk mendukung fitur rekomendasi OOTD Anda.'
                    : 'This app protects the confidentiality of your wardrobe and profile data. All data is securely stored using local and cloud storage, and is used solely to support your OOTD recommendation features.',
                style: TextStyle(
                  fontSize: 13,
                  color: palette.inkMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    isId ? 'Mengerti' : 'Got It',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // --- FUNGSI UNGGAH FOTO DARI GALERI KE SUPABASE STORAGE ---
  Future<void> _pickAndUploadPhoto() async {
    final user = authService.currentUser;
    if (user == null) return;

    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (pickedFile == null) return;

      setState(() => _isUploadingPhoto = true);
      _showSnackBar('Mengunggah foto profil...');

      final file = File(pickedFile.path);
      final fileExt = pickedFile.path.split('.').last;
      final filePath = '${user.id}/avatar.$fileExt';

      final supabase = Supabase.instance.client;

      // 1. Upload ke Storage Bucket 'avatars'
      await supabase.storage
          .from('avatars')
          .upload(filePath, file, fileOptions: const FileOptions(upsert: true));

      // 2. Ambil Public URL
      final imageUrl = supabase.storage.from('avatars').getPublicUrl(filePath);

      // 3. Simpan URL ke Tabel Profiles
      await supabase
          .from('profiles')
          .update({
            'photo_url': imageUrl,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', user.id);

      if (mounted) {
        setState(() {
          _photoUrl = imageUrl;
          _isUploadingPhoto = false;
        });
        showSuccessSnackBar(context, 'Foto profil berhasil diperbarui!');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
        _showSnackBar('Gagal mengunggah foto profil.');
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  // Widget Tampilan Avatar (Foto Profil / Inisial Nama)
  Widget _buildAvatarWidget(
    AppPalette palette, {
    double size = 72,
    double fontSize = 32,
  }) {
    if (_isUploadingPhoto) {
      return SizedBox(
        width: size,
        height: size,
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: palette.surface,
        image: (_photoUrl != null && _photoUrl!.isNotEmpty)
            ? DecorationImage(
                image: NetworkImage(_photoUrl!),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: (_photoUrl == null || _photoUrl!.isEmpty)
          ? Center(
              child: Text(
                _userName.isNotEmpty ? _userName[0].toUpperCase() : 'I',
                style: GoogleFonts.bricolageGrotesque(
                  fontSize: fontSize,
                  color: palette.accentInk,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : null,
    );
  }

  // --- MODAL EDIT PROFILE ---
  void _showEditProfileBottomSheet(AppPalette palette) {
    final TextEditingController nameController = TextEditingController(
      text: _userName,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 24,
            bottom: MediaQuery.of(modalContext).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit Profile',
                style: GoogleFonts.bricolageGrotesque(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Stack(
                  children: [
                    _buildAvatarWidget(palette, size: 80, fontSize: 36),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: () async {
                          Navigator.pop(modalContext);
                          await _pickAndUploadPhoto();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: palette.accent,
                            shape: BoxShape.circle,
                            border: Border.all(color: palette.canvas, width: 2),
                          ),
                          child: Icon(
                            Icons.camera_alt,
                            size: 16,
                            color: palette.onAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Nama Pengguna',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: palette.canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
                style: TextStyle(color: palette.ink, fontSize: 16),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: palette.accent,
                    foregroundColor: palette.onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () async {
                    final name = nameController.text.trim();
                    if (name.isEmpty) {
                      Navigator.pop(modalContext);
                      return;
                    }
                    try {
                      final updated = await authService.updateDisplayName(name);
                      if (!mounted || !modalContext.mounted) return;

                      setState(() => _userName = updated.displayName);

                      // [PENTING] Update nilai global agar Home langsung ikut berubah reaktif!
                      globalUserName.value = updated.displayName;

                      Navigator.pop(modalContext);
                      showSuccessSnackBar(
                        context,
                        'Profil berhasil diperbarui!',
                      );
                    } catch (_) {
                      if (!modalContext.mounted) return;
                      _showSnackBar('Gagal menyimpan profil.');
                    }
                  },
                  child: const Text(
                    'Simpan Perubahan',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- MODAL 2: ACCOUNT & UBAH PASSWORD ---
  void _showAccountBottomSheet(AppPalette palette) {
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Account Info',
                style: GoogleFonts.bricolageGrotesque(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(Icons.email_outlined, color: palette.accentInk),
                title: Text(
                  'Email',
                  style: TextStyle(fontSize: 12, color: palette.inkMuted),
                ),
                subtitle: Text(
                  authService.currentUser?.email ?? '',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  Icons.lock_reset_outlined,
                  color: palette.accentInk,
                ),
                title: Text(
                  'Ubah Kata Sandi',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(modalContext); // Tutup account sheet
                  _showChangePasswordBottomSheet(
                    palette,
                  ); // Buka form password baru
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPasswordRuleItem(bool met, String label, AppPalette palette) {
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

  // --- MODAL FORM INPUT PASSWORD BARU ---
  void _showChangePasswordBottomSheet(AppPalette palette) {
    final TextEditingController passwordController = TextEditingController();
    String? errorMessage;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final pw = passwordController.text;
            final hasMinLength = pw.length >= 8;
            final hasUppercase = RegExp(r'[A-Z]').hasMatch(pw);
            final hasLowercase = RegExp(r'[a-z]').hasMatch(pw);
            final hasDigit = RegExp(r'\d').hasMatch(pw);
            final isPasswordValid =
                hasMinLength && hasUppercase && hasLowercase && hasDigit;

            return SingleChildScrollView(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ubah Kata Sandi Baru',
                    style: GoogleFonts.bricolageGrotesque(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    onChanged: (_) => setSheetState(() {
                      errorMessage = null;
                    }),
                    decoration: InputDecoration(
                      hintText: 'Masukkan password baru',
                      filled: true,
                      fillColor: palette.canvas,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                    style: TextStyle(color: palette.ink, fontSize: 16),
                  ),
                  const SizedBox(height: 10),
                  _buildPasswordRuleItem(
                    hasMinLength,
                    'Minimal 8 karakter',
                    palette,
                  ),
                  _buildPasswordRuleItem(
                    hasUppercase,
                    'Mengandung minimal 1 huruf besar (A-Z)',
                    palette,
                  ),
                  _buildPasswordRuleItem(
                    hasLowercase,
                    'Mengandung minimal 1 huruf kecil (a-z)',
                    palette,
                  ),
                  _buildPasswordRuleItem(
                    hasDigit,
                    'Mengandung minimal 1 angka (0-9)',
                    palette,
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.red.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        errorMessage!,
                        style: TextStyle(
                          color: Colors.red.shade200,
                          fontSize: 12.5,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: palette.onAccent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      onPressed: () async {
                        final newPassword = passwordController.text.trim();
                        if (!isPasswordValid) {
                          setSheetState(() {
                            errorMessage = 'Password harus minimal 8 karakter, ada huruf besar, huruf kecil, dan angka.';
                          });
                          return;
                        }
                        try {
                          await authService.updatePassword(newPassword);
                          if (!mounted || !modalContext.mounted) return;
                          Navigator.pop(modalContext);
                          showSuccessSnackBar(
                            context,
                            'Kata sandi berhasil diperbarui di database!',
                          );
                        } catch (e) {
                          if (!modalContext.mounted) return;
                          setSheetState(() {
                            errorMessage = 'Gagal memperbarui kata sandi: $e';
                          });
                        }
                      },
                      child: const Text(
                        'Simpan Kata Sandi',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // --- MODAL PREFERENCES (TEMA & BAHASA) ---
  void _showPreferencesBottomSheet(AppPalette palette) {
    showModalBottomSheet(
      context: context,
      backgroundColor: palette.sheet,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: globalThemeMode,
          builder: (context, currentTheme, _) {
            final isDark = currentTheme == ThemeMode.dark;
            return ValueListenableBuilder<String>(
              valueListenable: globalLanguage,
              builder: (context, langCode, _) {
                final isId = langCode == 'id';
                return Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isId ? 'Preferensi' : 'Preferences',
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: palette.ink,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Pengaturan Tema Gelap / Terang (Midnight vs Midnight Deep)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          Icons.dark_mode_outlined,
                          color: palette.accentInk,
                        ),
                        title: Text(
                          isId ? 'Mode Gelap Pekat' : 'Deep Dark Mode',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: palette.ink,
                          ),
                        ),
                        subtitle: Text(
                          isId
                              ? (isDark
                                    ? 'Aktif (Midnight Deep)'
                                    : 'Nonaktif (Midnight Default)')
                              : (isDark
                                    ? 'Enabled (Midnight Deep)'
                                    : 'Disabled (Midnight Default)'),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkMuted,
                          ),
                        ),
                        value: isDark,
                        activeThumbColor: palette.accent,
                        onChanged: (val) {
                          setGlobalThemeMode(
                            val ? ThemeMode.dark : ThemeMode.light,
                          );
                          showSuccessSnackBar(
                            context,
                            isId
                                ? 'Preferensi tema berhasil diubah'
                                : 'Theme preference updated',
                          );
                        },
                      ),
                      const Divider(),

                      // Pengaturan Bahasa
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.language_outlined,
                          color: palette.accentInk,
                        ),
                        title: Text(
                          isId ? 'Bahasa' : 'Language',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: palette.ink,
                          ),
                        ),
                        subtitle: Text(
                          isId ? 'Bahasa Indonesia' : 'English',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkMuted,
                          ),
                        ),
                        trailing: Icon(
                          Icons.swap_horiz,
                          color: palette.inkMuted,
                        ),
                        onTap: () {
                          final nextLang = isId ? 'en' : 'id';
                          setGlobalLanguage(nextLang);
                          showSuccessSnackBar(
                            context,
                            isId
                                ? 'Language updated to English'
                                : 'Bahasa berhasil diubah ke Bahasa Indonesia',
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                );
              },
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

        return Scaffold(
          backgroundColor: palette.canvas,
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isId ? 'Profil' : 'Profile',
                          style: GoogleFonts.bricolageGrotesque(
                            fontSize: 24,
                            height: 30 / 24,
                            fontWeight: FontWeight.bold,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // --- PROFILE HEADER ---
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: palette.sheet,
                            borderRadius: AppRadius.panel,
                            boxShadow: const [AppDecorations.panelShadow],
                          ),
                          child: Row(
                            children: [
                              Stack(
                                children: [
                                  _buildAvatarWidget(
                                    palette,
                                    size: 64,
                                    fontSize: 28,
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: () =>
                                          _showEditProfileBottomSheet(palette),
                                      child: Container(
                                        padding: const EdgeInsets.all(5),
                                        decoration: BoxDecoration(
                                          color: palette.accent,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: palette.sheet,
                                            width: 2,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.edit,
                                          size: 16,
                                          color: palette.onAccent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _userName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.bricolageGrotesque(
                                        fontSize: 24,
                                        height: 30 / 24,
                                        fontWeight: FontWeight.bold,
                                        color: palette.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      authService.currentUser?.email ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        height: 18 / 13,
                                        color: palette.inkMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        _ProfileStats(isId: isId),
                        const SizedBox(height: 24),

                        // --- SECTION: PERSONALIZATION ---
                        _sectionTitle(
                          palette,
                          isId ? 'PERSONALISASI' : 'PERSONALIZATION',
                        ),
                        const SizedBox(height: 12),
                        _settingsTile(
                          palette,
                          icon: Icons.tune_rounded,
                          title: isId ? 'Preferensi' : 'Preferences',
                          onTap: () => _showPreferencesBottomSheet(palette),
                        ),
                        const SizedBox(height: 24),

                        // --- SECTION: GENERAL ---
                        _sectionTitle(palette, isId ? 'UMUM' : 'GENERAL'),
                        const SizedBox(height: 12),
                        _settingsTile(
                          palette,
                          icon: Icons.person_outline,
                          title: isId ? 'Akun' : 'Account',
                          onTap: () => _showAccountBottomSheet(palette),
                        ),
                        const SizedBox(height: 12),
                        _settingsTile(
                          palette,
                          icon: Icons.notifications_outlined,
                          title: isId ? 'Notifikasi' : 'Notifications',
                          onTap: () =>
                              _showNotificationsBottomSheet(palette, isId),
                        ),
                        const SizedBox(height: 12),
                        _settingsTile(
                          palette,
                          icon: Icons.lock_outline,
                          title: isId ? 'Data & Privasi' : 'Data & Privacy',
                          onTap: () =>
                              _showDataPrivacyBottomSheet(palette, isId),
                        ),
                        const SizedBox(height: 12),
                        _settingsTile(
                          palette,
                          icon: Icons.menu_book_outlined,
                          title: isId ? 'Panduan Penggunaan' : 'User Guide',
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const OnboardingScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 36),

                        // --- TOMBOL LOG OUT ---
                        Center(
                          child: GestureDetector(
                            onTap: () {
                              showDialog(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  backgroundColor: palette.sheet,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  title: Text(
                                    isId
                                        ? 'Konfirmasi Keluar'
                                        : 'Confirm Log Out',
                                    style: TextStyle(
                                      color: palette.ink,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  content: Text(
                                    isId
                                        ? 'Apakah Anda yakin ingin keluar dari akun?'
                                        : 'Are you sure you want to log out?',
                                    style: TextStyle(color: palette.inkMuted),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dialogContext),
                                      child: Text(
                                        isId ? 'Batal' : 'Cancel',
                                        style: TextStyle(
                                          color: palette.inkMuted,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        await authService.signOut();
                                        if (!context.mounted) return;
                                        Navigator.pop(dialogContext);
                                        Navigator.pushAndRemoveUntil(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                const LoginScreen(),
                                          ),
                                          (route) => false,
                                        );
                                      },
                                      child: Text(
                                        isId ? 'Keluar' : 'Log Out',
                                        style: const TextStyle(
                                          color: Colors.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: Text(
                              isId ? 'Keluar Akun' : 'Log Out',
                              style: TextStyle(
                                color: palette.action,
                                fontSize: 13,
                                height: 18 / 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
                if (widget.showNav)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: HomeBottomNav(
                      currentIndex: 4,
                      onTap: (index) => openNavDestination(context, index),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(AppPalette palette, String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 11,
        height: 15 / 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: palette.inkMuted,
      ),
    );
  }

  Widget _settingsTile(
    AppPalette palette, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return Material(
      color: palette.sheet,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: palette.accentTint,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: palette.accentInk, size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 16,
            height: 23 / 16,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
        ),
        trailing: Icon(Icons.chevron_right, color: palette.inkMuted, size: 22),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

class _ProfileStats extends StatelessWidget {
  const _ProfileStats({required this.isId});

  final bool isId;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<List<WardrobeItem>>(
            valueListenable: wardrobeItems,
            builder: (context, items, _) => _ProfileStat(
              value: items.length,
              label: isId ? 'Item' : 'Items',
              background: palette.accentTint,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ValueListenableBuilder<List<SavedOutfit>>(
            valueListenable: savedOutfits,
            builder: (context, outfits, _) => _ProfileStat(
              value: outfits.length,
              label: isId ? 'Kombinasi' : 'Looks',
              background: palette.surfaceMuted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ValueListenableBuilder<Map<DateTime, PlannerEntry>>(
            valueListenable: plannerEntries,
            builder: (context, entries, _) => _ProfileStat(
              value: entries.length,
              label: isId ? 'Terencana' : 'Planned',
              background: palette.sheet,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({
    required this.value,
    required this.label,
    required this.background,
  });

  final int value;
  final String label;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.field,
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: GoogleFonts.bricolageGrotesque(
              fontSize: 20,
              height: 26 / 20,
              fontWeight: FontWeight.bold,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 11,
              height: 15 / 11,
              color: palette.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
