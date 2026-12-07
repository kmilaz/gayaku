import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'navigation.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/update_password_screen.dart';
import 'services/auth_service.dart';
import 'services/outfit_service.dart';
import 'services/wardrobe_service.dart';
import 'state/outfit_store.dart';
import 'state/planner_store.dart';
import 'state/wardrobe_store.dart';
import 'state/wardrobe_sync.dart';
import 'theme/app_theme.dart';

/// Compile-time credentials, so no secret ever sits in the repo:
/// `flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`
/// See `supabase/README.md`. The key is the public one (a legacy anon key works
/// in the same slot); RLS, not secrecy, is what protects the data.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final ValueNotifier<bool> passwordRecoveryNotifier = ValueNotifier<bool>(false);
bool _recoveryScreenOpen = false;
bool _scheduledRecoveryPush = false;

/// Membuka halaman password baru sekali saja setelah Navigator siap.
void _openUpdatePasswordScreen() {
  if (!passwordRecoveryNotifier.value || _recoveryScreenOpen) return;

  final nav = navigatorKey.currentState;
  if (nav == null) {
    if (_scheduledRecoveryPush) return;
    _scheduledRecoveryPush = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledRecoveryPush = false;
      _openUpdatePasswordScreen();
    });
    return;
  }

  _scheduledRecoveryPush = false;
  _recoveryScreenOpen = true;
  nav
      .pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const UpdatePasswordScreen()),
        (route) => false,
      )
      .whenComplete(() {
        _recoveryScreenOpen = false;
      });
}

/// Dipasang sedini mungkin (tepat setelah Supabase.initialize), khusus untuk
/// event reset password, supaya tidak terlewat.
void listenForPasswordRecovery(SupabaseClient client) {
  client.auth.onAuthStateChange.listen((state) {
    debugPrint('AUTH EVENT: ${state.event}');
    if (state.event == AuthChangeEvent.passwordRecovery) {
      passwordRecoveryNotifier.value = true;
      _openUpdatePasswordScreen();
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship in assets/google_fonts/. Failing loudly beats silently fetching a
  // different face at runtime.
  GoogleFonts.config.allowRuntimeFetching = false;

  SupabaseClient? client;
  if (_supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        publishableKey: _supabaseKey,
      );
      client = Supabase.instance.client;
      listenForPasswordRecovery(client);

      debugPrint('Supabase user at startup: ${client.auth.currentUser?.id}');
      useAuthService(SupabaseAuthService(client));
      useWardrobeService(SupabaseWardrobeService(client));
      useOutfitService(SupabaseOutfitService(client));
      usePlannerService(SupabasePlannerService(client));
    } catch (error, stack) {
      debugPrint('Supabase initialization failed; using demo services: $error');
      debugPrint('$stack');
    }
  }

  await initWardrobeStore(userId: client?.auth.currentUser?.id);

  bool hasSeenOnboarding = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
  } catch (e) {
    debugPrint('Failed to read onboarding status: $e');
  }

  runApp(GayakuApp(hasSeenOnboarding: hasSeenOnboarding));

  if (client != null) followAuthChanges(client);

  if (!passwordRecoveryNotifier.value) {
    unawaited(loadWardrobeFromBackend());
    unawaited(loadOutfitsFromBackend());
    unawaited(loadPlannerFromBackend());
  }
}

void followAuthChanges(SupabaseClient client) {
  client.auth.onAuthStateChange.listen((state) async {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      passwordRecoveryNotifier.value = true;
      _openUpdatePasswordScreen();
      return;
    }

    if (state.event == AuthChangeEvent.signedOut) {
      passwordRecoveryNotifier.value = false;
      _recoveryScreenOpen = false;
      await closeWardrobeStore();
      return;
    }

    if (state.event != AuthChangeEvent.signedIn &&
        state.event != AuthChangeEvent.initialSession) {
      return;
    }

    final id = state.session?.user.id;
    if (id == null) return;

    await initWardrobeStore(userId: id);

    if (passwordRecoveryNotifier.value) {
      _openUpdatePasswordScreen();
      return;
    }

    await loadWardrobeFromBackend();
    await loadOutfitsFromBackend();
    await loadPlannerFromBackend();
  });
}

class GayakuApp extends StatelessWidget {
  const GayakuApp({super.key, this.hasSeenOnboarding = true});

  final bool hasSeenOnboarding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: globalThemeMode,
      builder: (context, currentMode, _) {
        return ValueListenableBuilder<String>(
          valueListenable: globalLanguage,
          builder: (context, langCode, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: passwordRecoveryNotifier,
              builder: (context, isRecovery, _) {
                if (isRecovery) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _openUpdatePasswordScreen();
                  });
                }

                return MaterialApp(
                  navigatorKey: navigatorKey,
                  title: 'Gayaku',
                  theme: AppTheme.light,
                  darkTheme: AppTheme.dark,
                  themeMode: currentMode,
                  locale: Locale(langCode),
                  home: isRecovery
                      ? const UpdatePasswordScreen()
                      : (authService.currentUser != null
                            ? const NavShell()
                            : (hasSeenOnboarding
                                  ? const LoginScreen()
                                  : const OnboardingScreen())),
                );
              },
            );
          },
        );
      },
    );
  }
}