import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'closet_intro.dart';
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

/// True from the moment a recovery link hands this device a session until the
/// new-password screen closes. While it is set, the startup sync stays off: the
/// session a reset link carries is not a normal sign-in here.
bool _recoveringPassword = false;
bool _recoveryScreenOpen = false;
bool _recoveryPushScheduled = false;

/// Opens the new-password screen once, as soon as a Navigator exists.
///
/// A cold start from the reset link can deliver the auth event before the
/// first frame, so the push waits for one frame instead of being dropped.
void _openUpdatePasswordScreen() {
  if (!_recoveringPassword || _recoveryScreenOpen) return;

  final nav = navigatorKey.currentState;
  if (nav == null) {
    if (_recoveryPushScheduled) return;
    _recoveryPushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recoveryPushScheduled = false;
      _openUpdatePasswordScreen();
    });
    return;
  }

  _recoveryScreenOpen = true;
  nav
      .pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const UpdatePasswordScreen()),
        (route) => false,
      )
      .whenComplete(() {
        // Saving or backing out both end the recovery, so nothing can reopen
        // the screen from a later rebuild.
        _recoveryScreenOpen = false;
        _recoveringPassword = false;
      });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts ship in assets/google_fonts/. Failing loudly beats silently fetching a
  // different face at runtime.
  GoogleFonts.config.allowRuntimeFetching = false;

  // Supabase first: the cache file is per account, so the store needs to know
  // who is signed in before it opens anything. A restored session answers that
  // without a network round trip.
  SupabaseClient? client;
  if (_supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        publishableKey: _supabaseKey,
      );
      client = Supabase.instance.client;

      debugPrint('Supabase user at startup: ${client.auth.currentUser?.id}');
      useAuthService(SupabaseAuthService(client));
      useWardrobeService(SupabaseWardrobeService(client));
      useOutfitService(SupabaseOutfitService(client));
      usePlannerService(SupabasePlannerService(client));
      // Listened to from here, before the first frame: a reset link can deliver
      // its event while the app is still starting.
      followAuthChanges(client);
    } catch (error, stack) {
      debugPrint('Supabase initialization failed; using demo services: $error');
      debugPrint('$stack');
    }
  }

  // The wardrobe is a database, not a constant: read it before the first frame
  // so the home and wardrobe screens never flash an empty catalog.
  await initWardrobeStore(userId: client?.auth.currentUser?.id);

  await initGlobalThemeMode();
  await initGlobalLanguage();

  bool hasSeenOnboarding = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
  } catch (e) {
    debugPrint('Failed to read onboarding status: $e');
  }

  runApp(GayakuApp(hasSeenOnboarding: hasSeenOnboarding));

  // Supabase is the shared wardrobe and SQLite is the offline copy. Fired after
  // the first frame, not awaited: the token refresh retries with backoff, so a
  // slow or dead network used to hold the splash screen for over a minute. The
  // notifier fills in when the rows arrive.
  if (!_recoveringPassword) {
    unawaited(loadWardrobeFromBackend());
    unawaited(loadOutfitsFromBackend());
    unawaited(loadPlannerFromBackend());
  }
}

/// Keeps the local cache in step with whoever is signed in. The file is per
/// account, so a sign-in opens that account's file and pulls its rows, and a
/// sign-out closes it — previously one shared `wardrobe.db` meant the next
/// person saw the previous account's garments until a sync happened to succeed.
///
/// Also the single place a reset link is handled: it opens the new-password
/// screen instead of the wardrobe.
void followAuthChanges(SupabaseClient client) {
  client.auth.onAuthStateChange.listen((state) async {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      _recoveringPassword = true;
      _openUpdatePasswordScreen();
      return;
    }

    if (state.event == AuthChangeEvent.signedOut) {
      _recoveringPassword = false;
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

    // A recovery link signs the user in too, and its wardrobe is not this
    // device's to pull: stop here and show the password form.
    if (_recoveringPassword) {
      _openUpdatePasswordScreen();
      return;
    }

    await loadWardrobeFromBackend();
    await loadOutfitsFromBackend();
    await loadPlannerFromBackend();
  });
}

enum _ClosetLaunchPhase { pending, playing, handled }

class GayakuApp extends StatefulWidget {
  const GayakuApp({super.key, this.hasSeenOnboarding = true});

  final bool hasSeenOnboarding;

  @override
  State<GayakuApp> createState() => _GayakuAppState();
}

class _GayakuAppState extends State<GayakuApp> {
  /// Lives above the login route so rebuilds and route recreation cannot
  /// restart the intro in the same launch.
  final ValueNotifier<_ClosetLaunchPhase> _launch = ValueNotifier(
    _ClosetLaunchPhase.pending,
  );

  @override
  void dispose() {
    _launch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: globalThemeMode,
      builder: (context, currentMode, _) {
        return ValueListenableBuilder<String>(
          valueListenable: globalLanguage,
          builder: (context, langCode, _) {
            return MaterialApp(
              navigatorKey: navigatorKey,
              title: 'Gayaku',
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: currentMode,
              locale: Locale(langCode),
              builder: (context, child) =>
                  AnnotatedRegion<SystemUiOverlayStyle>(
                    value: currentMode == ThemeMode.dark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark,
                    child: child ?? const SizedBox.shrink(),
                  ),
              // A stored session still starts on its own: opening the app on the login
              // form while the token is alive made every relaunch look like a logout.
              home: _ClosetLaunchGate(
                launch: _launch,
                hasSeenOnboarding: widget.hasSeenOnboarding,
              ),
            );
          },
        );
      },
    );
  }
}

/// Decides whether this cold launch shows the closet intro before the real
/// signed-out screen. Pending keeps a navy gate up so login never flashes.
class _ClosetLaunchGate extends StatefulWidget {
  const _ClosetLaunchGate({
    required this.launch,
    required this.hasSeenOnboarding,
  });

  final ValueNotifier<_ClosetLaunchPhase> launch;
  final bool hasSeenOnboarding;

  @override
  State<_ClosetLaunchGate> createState() => _ClosetLaunchGateState();
}

class _ClosetLaunchGateState extends State<_ClosetLaunchGate> {
  bool _signedIn = false;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _signedIn = authService.currentUser != null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolveLaunch());
  }

  void _resolveLaunch() {
    if (!mounted || _resolved) return;
    _resolved = true;
    final launch = widget.launch;
    if (launch.value == _ClosetLaunchPhase.handled) return;

    if (_signedIn ||
        !widget.hasSeenOnboarding ||
        MediaQuery.disableAnimationsOf(context)) {
      launch.value = _ClosetLaunchPhase.handled;
      return;
    }
    launch.value = _ClosetLaunchPhase.playing;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_ClosetLaunchPhase>(
      valueListenable: widget.launch,
      builder: (context, phase, _) {
        if (phase == _ClosetLaunchPhase.pending) {
          return const _StartupGate();
        }
        if (_signedIn) return const NavShell();
        if (!widget.hasSeenOnboarding) return const OnboardingScreen();
        if (phase == _ClosetLaunchPhase.playing) {
          return ClosetIntro(
            child: const LoginScreen(),
            onCompleted: () {
              if (widget.launch.value != _ClosetLaunchPhase.handled) {
                widget.launch.value = _ClosetLaunchPhase.handled;
              }
            },
          );
        }
        return const LoginScreen();
      },
    );
  }
}

/// Navy hold shown while the launch destination is resolved; matches the
/// native splash backdrop and the intro's first frame.
class _StartupGate extends StatelessWidget {
  const _StartupGate();

  @override
  Widget build(BuildContext context) {
    return const AnnotatedRegion<SystemUiOverlayStyle>(
      value: ClosetIntroColors.systemOverlayStyle,
      child: ColoredBox(
        color: ClosetIntroColors.midnightBlue,
        child: SizedBox.expand(),
      ),
    );
  }
}
