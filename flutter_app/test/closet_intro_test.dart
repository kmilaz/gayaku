import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:flutter_app/closet_intro.dart';
import 'package:flutter_app/theme/app_theme.dart';

import 'video_player_fake.dart';

void main() {
  late VideoPlayerPlatform previousPlatform;
  late FakeVideoPlayerPlatform fake;

  setUp(() {
    previousPlatform = VideoPlayerPlatform.instance;
    fake = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fake;
  });

  tearDown(() {
    VideoPlayerPlatform.instance = previousPlatform;
  });

  Future<void> pumpIntro(
    WidgetTester tester, {
    VoidCallback? onCompleted,
    bool reduceMotion = false,
    Size size = const Size(390, 844),
    Widget? child,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: reduceMotion),
          child: ClosetIntro(
            key: UniqueKey(),
            onCompleted: onCompleted,
            child: child ?? const Center(child: Text('Login ready')),
          ),
        ),
      ),
    );
  }

  Future<void> settleReady(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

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

  Future<void> skipAndFinishFade(WidgetTester tester) async {
    await tester.tap(find.byType(ClosetIntro));
    await finishFade(tester);
  }

  Future<void> settleDisposal(WidgetTester tester) async {
    // VideoPlayerController.dispose is async; let its cleanup chain finish.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
  }

  testWidgets(
    'plays silently once without controls or spinner, then fades in 280ms',
    (tester) async {
      var completed = 0;
      await pumpIntro(tester, onCompleted: () => completed++);

      // Before initialization the overlay is already navy, not a blank frame.
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == ClosetIntroColors.midnightBlue,
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await settleReady(tester);

      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(find.byType(VideoProgressIndicator), findsNothing);
      expect(fake.createCount, 1);
      expect(fake.playCount, 1);
      expect(fake.loopingValues.last, isFalse);
      expect(fake.volumeValues.last, 0);
      expect(completed, 0);

      await tester.tap(find.byType(ClosetIntro));
      await tester.pump();
      final opacity = tester.widget<AnimatedOpacity>(
        find.byType(AnimatedOpacity),
      );
      expect(opacity.opacity, 0);
      expect(opacity.duration, const Duration(milliseconds: 280));
      expect(opacity.curve, Curves.easeInOut);
      expect(completed, 0);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 279));
      expect(completed, 0);
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump();
      expect(completed, 1);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);
      expect(find.byType(AnimatedOpacity), findsNothing);
    },
  );

  testWidgets(
    'tapping while loading skips once and disposes the pending controller',
    (tester) async {
      fake.autoInitialize = false;
      var completed = 0;
      await pumpIntro(tester, onCompleted: () => completed++);
      await tester.pump();

      expect(find.byType(VideoPlayer), findsNothing);
      expect(fake.createCount, 1);

      await tester.tap(find.byType(ClosetIntro));
      await tester.tap(find.byType(ClosetIntro));
      await tester.pump();
      expect(completed, 0);

      // A late completion event must not trigger a second finish.
      fake.emitCompleted();
      await finishFade(tester);

      expect(completed, 1);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);
      expect(find.byType(AnimatedOpacity), findsNothing);
      expect(find.text('Login ready'), findsOneWidget);
    },
  );

  testWidgets(
    'completion, duplicate events and late errors transition exactly once',
    (tester) async {
      fake.autoInitialize = true;
      var completed = 0;
      var buttonTaps = 0;
      await pumpIntro(
        tester,
        onCompleted: () => completed++,
        child: Center(
          child: TextButton(
            onPressed: () => buttonTaps++,
            child: const Text('Login ready'),
          ),
        ),
      );
      await settleReady(tester);

      fake.emitCompleted();
      fake.emitCompleted();
      await tester.pump();
      await tester.tap(find.byType(ClosetIntro));
      await tester.pump(const Duration(milliseconds: 100));
      fake.emitError(PlatformException(code: 'late', message: 'late error'));
      await tester.pump(const Duration(milliseconds: 180));
      await finishFade(tester);

      expect(completed, 1);
      expect(buttonTaps, 0);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);
      expect(find.byType(AnimatedOpacity), findsNothing);

      await tester.tap(find.text('Login ready'));
      await tester.pump();
      expect(buttonTaps, 1);
    },
  );

  testWidgets('initialization and playback errors finish through the fade', (
    tester,
  ) async {
    var completed = 0;
    fake.failCreate = true;
    await pumpIntro(tester, onCompleted: () => completed++);
    await tester.pump();
    await tester.pump();
    expect(completed, 0);
    await finishFade(tester);
    expect(completed, 1);
    expect(find.byType(AnimatedOpacity), findsNothing);

    // Playback failure after initialization also finishes cleanly.
    fake = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fake;
    fake.failPlay = true;
    completed = 0;
    await pumpIntro(tester, onCompleted: () => completed++);
    await settleReady(tester);
    expect(completed, 0);
    await finishFade(tester);
    expect(completed, 1);
    await settleDisposal(tester);
    expect(fake.disposeCount, 1);
  });

  testWidgets(
    'initialization and stalled-playback timeouts are bounded fallbacks',
    (tester) async {
      var completed = 0;
      fake.autoInitialize = false;
      await pumpIntro(tester, onCompleted: () => completed++);
      await tester.pump(const Duration(seconds: 7));
      expect(completed, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(completed, 0);
      await finishFade(tester);
      expect(completed, 1);
      expect(find.byType(AnimatedOpacity), findsNothing);
      await settleDisposal(tester);

      // A controller that initializes but stops advancing hits the stall guard.
      fake = FakeVideoPlayerPlatform();
      VideoPlayerPlatform.instance = fake;
      completed = 0;
      await pumpIntro(tester, onCompleted: () => completed++);
      await settleReady(tester);
      await tester.pump(const Duration(milliseconds: 3500));
      expect(completed, 0);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(completed, 0);
      await finishFade(tester);
      expect(completed, 1);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);
    },
  );

  testWidgets(
    'background pauses, suspends the watchdog, and resumes at the same position',
    (tester) async {
      var completed = 0;
      await pumpIntro(tester, onCompleted: () => completed++);
      await settleReady(tester);

      fake.position = const Duration(seconds: 1);
      await tester.pump(const Duration(milliseconds: 150));
      final pausesBefore = fake.pauseCount;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fake.pauseCount, greaterThan(pausesBefore));

      // The stalled-playback watchdog is suspended while backgrounded.
      await tester.pump(const Duration(seconds: 10));
      expect(completed, 0);
      expect(find.byType(AnimatedOpacity), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fake.playCount, 2);
      expect(fake.playPositions.last, const Duration(seconds: 1));

      await skipAndFinishFade(tester);
      expect(completed, 1);
      await settleDisposal(tester);
      expect(fake.disposeCount, 1);
    },
  );

  testWidgets('resume does not play a video that was not playing', (
    tester,
  ) async {
    var completed = 0;
    await pumpIntro(tester, onCompleted: () => completed++);
    await settleReady(tester);
    fake.emitPlaying(false);
    await tester.pump();

    final playsBefore = fake.playCount;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(fake.playCount, playsBefore);

    await skipAndFinishFade(tester);
    expect(completed, 1);
    await settleDisposal(tester);
    expect(fake.disposeCount, 1);
  });

  testWidgets('reduced motion skips playback and reports completion once', (
    tester,
  ) async {
    var completed = 0;
    await pumpIntro(tester, reduceMotion: true, onCompleted: () => completed++);
    await tester.pump();

    expect(completed, 1);
    expect(fake.createCount, 0);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byType(AnimatedOpacity), findsNothing);
    expect(find.text('Login ready'), findsOneWidget);
  });

  testWidgets('screen-reader Skip intro action finishes the intro', (
    tester,
  ) async {
    fake.autoInitialize = false;
    final semantics = tester.ensureSemantics();
    var completed = 0;
    await pumpIntro(tester, onCompleted: () => completed++);
    await tester.pump();

    final finder = find.bySemanticsLabel('Skip intro');
    expect(finder, findsOneWidget);
    final node = find.semantics.byLabel('Skip intro').evaluate().single;
    expect(node.label, 'Skip intro');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    tester.semantics.tap(find.semantics.byLabel('Skip intro'));
    await finishFade(tester);

    expect(completed, 1);
    await settleDisposal(tester);
    expect(fake.disposeCount, 1);
    semantics.dispose();
  });

  testWidgets(
    'layout uses cover only on portrait phones and contain elsewhere',
    (tester) async {
      await pumpIntro(tester, size: const Size(390, 844));
      await settleReady(tester);
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.cover,
      );

      await pumpIntro(tester, size: const Size(800, 1200));
      await settleReady(tester);
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.contain,
      );

      await pumpIntro(tester, size: const Size(844, 390));
      await settleReady(tester);
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.contain,
      );

      await pumpIntro(tester, size: const Size(360, 900));
      await settleReady(tester);
      expect(
        tester.widget<FittedBox>(find.byType(FittedBox)).fit,
        BoxFit.contain,
      );

      await skipAndFinishFade(tester);
      await settleDisposal(tester);
    },
  );
}
