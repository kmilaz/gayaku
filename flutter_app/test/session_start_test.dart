import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:flutter_app/closet_intro.dart';
import 'package:flutter_app/main.dart';
import 'package:flutter_app/screens/home_screen.dart';
import 'package:flutter_app/screens/login_screen.dart';
import 'package:flutter_app/screens/onboarding_screen.dart';
import 'package:flutter_app/screens/register_screen.dart';
import 'package:flutter_app/services/auth_service.dart';
import 'package:flutter_app/services/wardrobe_service.dart';
import 'package:flutter_app/theme/app_theme.dart';

import 'video_player_fake.dart';

class _StreamingAuthService extends DemoAuthService {
  AuthUser? _currentUser;
  final StreamController<AuthUser?> _events =
      StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _events.stream;

  void emit(AuthUser? user) {
    _currentUser = user;
    _events.add(user);
  }

  Future<void> close() => _events.close();
}

void main() {
  late VideoPlayerPlatform previousPlatform;
  late FakeVideoPlayerPlatform fake;

  Future<void> finishFade(WidgetTester tester) async {
    // The first ticker tick only records the start timestamp; the next pumps
    // advance the 280ms fade and rebuild without the overlay.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 281));
    await tester.pump();
    await tester.pump();
    await tester.pump();
  }

  Future<void> settleDisposal(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  Finder introFade() => find.byWidgetPredicate(
    (w) =>
        w is AnimatedOpacity && w.duration == const Duration(milliseconds: 280),
  );

  setUp(() {
    previousPlatform = VideoPlayerPlatform.instance;
    fake = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fake;
  });

  tearDown(() {
    VideoPlayerPlatform.instance = previousPlatform;
    useAuthService(DemoAuthService());
    useWardrobeService(DemoWardrobeService());
    globalThemeMode.value = ThemeMode.light;
  });

  testWidgets('a live session opens the home screen, not the login form', (
    tester,
  ) async {
    // Regression: `home: LoginScreen()` meant every relaunch looked like a
    // logout even though the Supabase token was still valid.
    await authService.signIn(email: 'uji@gayaku.app', password: 'x');
    await tester.pumpWidget(const GayakuApp());
    await tester.pump();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(ClosetIntro), findsNothing);
    expect(fake.createCount, 0);

    // Rebuilds keep the handled launch handled.
    await tester.pumpWidget(const GayakuApp());
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(fake.createCount, 0);
  });

  testWidgets(
    'signed-out cold launch keeps a navy gate, plays once, then reveals login',
    (tester) async {
      tester.view.physicalSize = const Size(640, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const GayakuApp());

      // Pending launch gate: no login flash before the intro can cover it.
      expect(find.byType(ClosetIntro), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == ClosetIntroColors.midnightBlue,
        ),
        findsOneWidget,
      );

      await tester.pump();
      expect(find.byType(ClosetIntro), findsOneWidget);
      expect(find.byType(LoginScreen), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(fake.createCount, 1);
      expect(fake.playCount, 1);
      expect(fake.volumeValues.last, 0);
      expect(fake.loopingValues.last, isFalse);

      fake.emitCompleted();
      await finishFade(tester);

      expect(introFade(), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);

      // Rebuilding the app and navigating to registration cannot restart it.
      await tester.pumpWidget(const GayakuApp());
      await tester.pump();
      final navigator = Navigator.of(tester.element(find.byType(LoginScreen)));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(introFade(), findsNothing);
      expect(fake.createCount, 1);
    },
  );

  testWidgets('first-time user plays intro before login', (tester) async {
    tester.view.physicalSize = const Size(640, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const GayakuApp(hasSeenOnboarding: false));
    await tester.pump();
    await tester.pump();

    expect(find.byType(ClosetIntro), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(fake.createCount, 1);
  });

  testWidgets('reduced motion goes straight to login without video', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(const GayakuApp());
    await tester.pump();
    await tester.pump();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ClosetIntro), findsNothing);
    expect(fake.createCount, 0);
  });

  testWidgets('authentication change during playback cancels the intro', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'has_seen_onboarding': true});
    final service = _StreamingAuthService();
    addTearDown(() async {
      await service.close();
      useAuthService(DemoAuthService());
      useWardrobeService(DemoWardrobeService());
    });
    useAuthService(service);

    await tester.pumpWidget(const GayakuApp());
    await tester.pump();
    await tester.pump();
    expect(find.byType(ClosetIntro), findsOneWidget);
    expect(fake.createCount, 1);

    service.emit(
      const AuthUser(id: 'new', email: 'new@gayaku.app', displayName: 'New'),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(ClosetIntro), findsNothing);
    await settleDisposal(tester);
    expect(fake.disposeCount, 1);
  });
}
