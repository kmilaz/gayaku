import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'theme/app_theme.dart';

/// Plays the approved closet animation once over [child], then fades into it.
///
/// The widget owns one controller and one guarded finish path. Skip, normal
/// completion, playback errors, timeouts and reduced motion all end at the
/// same place: fade the last frame out, report completion once, release the
/// controller. The caller keeps the launch state; this widget stays mounted
/// until its fade ends so the child underneath is revealed without a route
/// transition on top.
class ClosetIntro extends StatefulWidget {
  const ClosetIntro({super.key, required this.child, this.onCompleted});

  /// The real signed-out screen revealed after the intro.
  final Widget child;

  /// Called once after the fade completes, or after the first frame when
  /// reduced motion skips playback. The caller marks the launch handled here.
  final VoidCallback? onCompleted;

  @override
  State<ClosetIntro> createState() => _ClosetIntroState();
}

class _ClosetIntroState extends State<ClosetIntro> with WidgetsBindingObserver {
  static const String _videoAsset = 'assets/closet.mp4';
  static const String _skipLabel = 'Skip intro';
  static const Duration _fadeDuration = Duration(milliseconds: 280);
  static const Duration _initTimeout = Duration(seconds: 8);
  static const Duration _stallTimeout = Duration(seconds: 4);
  static const Duration _stallPoll = Duration(milliseconds: 500);

  /// Largest share of the width a portrait cover crop may trim, in total.
  /// Above that, or on any screen wider than the 9:16 video, contain keeps the
  /// full artwork visible with navy margins.
  static const double _maxCoverCrop = 0.22;

  VideoPlayerController? _video;
  Timer? _initWatchdog;
  Timer? _stallWatchdog;
  Duration? _lastStallPosition;
  int _stallTicks = 0;

  bool _started = false;
  bool _done = false;
  bool _ready = false;
  bool _overlayMounted = true;
  bool _reported = false;
  bool _backgrounded = false;
  bool _wasPlayingBeforeBackground = false;
  bool _pendingAutoplay = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_enableEdgeToEdge());
  }

  Future<void> _enableEdgeToEdge() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // Platforms without edge-to-edge mode keep their current system bars.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _completeWithoutAnimation();
      return;
    }
    if (!_started) {
      _started = true;
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    final controller = VideoPlayerController.asset(
      _videoAsset,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        // This widget owns pause and resume through its lifecycle observer, so
        // the plugin does not need a second observer to resume by itself.
        allowBackgroundPlayback: true,
      ),
    );
    _video = controller;
    _armInitWatchdog();

    try {
      await controller.initialize();
      if (!_isCurrent(controller)) return;
      _cancelInitWatchdog();

      await controller.setLooping(false);
      if (!_isCurrent(controller)) return;

      await controller.setVolume(0);
      if (!_isCurrent(controller)) return;

      controller.addListener(_onVideoChanged);
      setState(() => _ready = true);

      if (_backgrounded) {
        _pendingAutoplay = true;
        return;
      }

      await controller.play();
      if (!_isCurrent(controller)) return;

      if (_backgrounded) {
        _wasPlayingBeforeBackground = true;
        unawaited(_pauseController(controller));
      } else {
        _startStallWatchdog();
      }
    } catch (_) {
      if (!_isCurrent(controller)) return;
      _finish();
    }
  }

  bool _isCurrent(VideoPlayerController controller) =>
      mounted && !_done && identical(_video, controller);

  void _onVideoChanged() {
    if (!mounted || _done) return;
    final controller = _video;
    if (controller == null) return;
    final value = controller.value;
    if (value.hasError) {
      _finish();
      return;
    }
    if (value.isInitialized && value.isCompleted) {
      _finish();
      return;
    }
    if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration) {
      _finish();
    }
  }

  /// The single guarded finish path for skip, completion, error and timeout.
  void _finish() {
    if (!mounted || _done) return;
    _cancelWatchdogs();
    final controller = _video;
    if (controller != null) {
      controller.removeListener(_onVideoChanged);
      if (controller.value.isInitialized && controller.value.isPlaying) {
        unawaited(_pauseController(controller));
      }
    }
    setState(() => _done = true);
  }

  /// Reduced motion has no fade and no video to release.
  void _completeWithoutAnimation() {
    if (!mounted || _done) return;
    _started = true;
    _done = true;
    _overlayMounted = false;
    _release();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notifyCompleted();
    });
  }

  void _onFadeEnd() {
    if (!mounted || !_done || !_overlayMounted) return;
    _release();
    setState(() => _overlayMounted = false);
    _notifyCompleted();
  }

  void _notifyCompleted() {
    if (_reported) return;
    _reported = true;
    widget.onCompleted?.call();
  }

  void _release() {
    _cancelWatchdogs();
    final controller = _video;
    _video = null;
    if (controller != null) {
      controller.removeListener(_onVideoChanged);
      unawaited(_disposeController(controller));
    }
    _ready = false;
  }

  Future<void> _pauseController(VideoPlayerController controller) async {
    try {
      await controller.pause();
    } catch (_) {
      // A controller released mid-pause has nothing left to pause.
    }
  }

  Future<void> _disposeController(VideoPlayerController controller) async {
    try {
      await controller.dispose();
    } catch (_) {
      // Disposing an already released platform player needs no recovery.
    }
  }

  void _armInitWatchdog() {
    _initWatchdog?.cancel();
    _initWatchdog = Timer(_initTimeout, () {
      if (mounted && !_done && !_backgrounded) _finish();
    });
  }

  void _cancelInitWatchdog() {
    _initWatchdog?.cancel();
    _initWatchdog = null;
  }

  void _startStallWatchdog() {
    _stallWatchdog?.cancel();
    _stallTicks = 0;
    _lastStallPosition = _video?.value.position;
    _stallWatchdog = Timer.periodic(_stallPoll, (_) {
      if (!mounted || _done || _backgrounded) return;
      final controller = _video;
      if (controller == null || !controller.value.isInitialized) return;
      final value = controller.value;
      if (value.hasError || value.isCompleted) {
        _finish();
        return;
      }
      if (value.duration > Duration.zero && value.position >= value.duration) {
        _finish();
        return;
      }
      final position = value.position;
      if (value.isPlaying && position != _lastStallPosition) {
        _lastStallPosition = position;
        _stallTicks = 0;
        return;
      }
      _stallTicks++;
      if (_stallTicks * _stallPoll.inMilliseconds >=
          _stallTimeout.inMilliseconds) {
        _finish();
      }
    });
  }

  void _cancelWatchdogs() {
    _cancelInitWatchdog();
    _stallWatchdog?.cancel();
    _stallWatchdog = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _done) return;
    if (state == AppLifecycleState.resumed) {
      if (!_backgrounded) return;
      _backgrounded = false;
      unawaited(_resumeFromBackground());
      return;
    }
    if (_backgrounded) return;
    _backgrounded = true;
    _suspendForBackground();
  }

  void _suspendForBackground() {
    _cancelWatchdogs();
    final controller = _video;
    if (controller == null || !controller.value.isInitialized) {
      _wasPlayingBeforeBackground = false;
      return;
    }
    _wasPlayingBeforeBackground = controller.value.isPlaying;
    if (_wasPlayingBeforeBackground) {
      unawaited(_pauseController(controller));
    }
  }

  Future<void> _resumeFromBackground() async {
    final controller = _video;
    if (controller == null || !_isCurrent(controller)) return;
    if (!controller.value.isInitialized) {
      _armInitWatchdog();
      return;
    }

    final shouldPlay = _wasPlayingBeforeBackground || _pendingAutoplay;
    _wasPlayingBeforeBackground = false;
    _pendingAutoplay = false;
    if (!shouldPlay) return;

    try {
      await controller.play();
      if (!_isCurrent(controller)) return;
      if (_backgrounded) {
        _wasPlayingBeforeBackground = true;
        unawaited(_pauseController(controller));
      } else {
        _startStallWatchdog();
      }
    } catch (_) {
      if (!_isCurrent(controller)) return;
      _finish();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  BoxFit _fitFor(Size viewport, double videoAspect) {
    if (viewport.width <= 0 || viewport.height <= 0 || videoAspect <= 0) {
      return BoxFit.contain;
    }
    final viewAspect = viewport.width / viewport.height;
    // Wider screens, tablets and landscape keep the full vertical artwork.
    if (viewAspect >= videoAspect) return BoxFit.contain;
    final crop = 1 - (viewAspect / videoAspect);
    // Portrait phones close to the video ratio trim only the side doors.
    return crop <= _maxCoverCrop ? BoxFit.cover : BoxFit.contain;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _video;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_done || _overlayMounted)
          AnimatedOpacity(
            opacity: _done ? 0 : 1,
            duration: _fadeDuration,
            curve: Curves.easeInOut,
            onEnd: _onFadeEnd,
            child: _overlay(controller),
          ),
      ],
    );
  }

  Widget _overlay(VideoPlayerController? controller) {
    return Semantics(
      label: _skipLabel,
      button: true,
      onTap: _finish,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _finish,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: ClosetIntroColors.systemOverlayStyle,
          child: ColoredBox(
            color: ClosetIntroColors.midnightBlue,
            child: controller != null && _ready
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final value = controller.value;
                      final aspect =
                          value.size.width > 0 && value.size.height > 0
                          ? value.size.width / value.size.height
                          : 9 / 16;
                      final width = 360.0;
                      return FittedBox(
                        fit: _fitFor(constraints.biggest, aspect),
                        alignment: Alignment.center,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: width,
                          height: width / aspect,
                          child: VideoPlayer(controller),
                        ),
                      );
                    },
                  )
                : const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
