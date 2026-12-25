import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// In-memory [VideoPlayerPlatform] so widget tests can drive initialization,
/// completion, errors, lifecycle and disposal without a device player.
class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  FakeVideoPlayerPlatform({
    this.autoInitialize = true,
    this.duration = const Duration(milliseconds: 4300),
    this.size = const Size(1080, 1920),
  });

  bool autoInitialize;
  final Duration duration;
  final Size size;
  bool failCreate = false;
  bool failPlay = false;

  Duration position = Duration.zero;
  int createCount = 0;
  int playCount = 0;
  int pauseCount = 0;
  int disposeCount = 0;
  int loopCalls = 0;
  final List<bool> loopingValues = <bool>[];
  final List<double> volumeValues = <double>[];
  final List<Duration> playPositions = <Duration>[];
  final Map<int, StreamController<VideoEvent>> _events =
      <int, StreamController<VideoEvent>>{};
  int _nextId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    createCount++;
    if (failCreate) {
      throw PlatformException(code: 'create_failed', message: 'create failed');
    }
    final id = _nextId++;
    _events[id] = StreamController<VideoEvent>.broadcast();
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final events = _events[playerId]!;
    if (autoInitialize) {
      scheduleMicrotask(() => emitInitialized(playerId));
    }
    return events.stream;
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {
    loopCalls++;
    loopingValues.add(looping);
  }

  @override
  Future<void> play(int playerId) async {
    if (failPlay) {
      throw PlatformException(code: 'play_failed', message: 'play failed');
    }
    playCount++;
    playPositions.add(position);
  }

  @override
  Future<void> pause(int playerId) async {
    pauseCount++;
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    volumeValues.add(volume);
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    this.position = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> dispose(int playerId) async {
    disposeCount++;
    _events.remove(playerId);
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();

  void emitInitialized([int? playerId]) {
    _send(
      playerId,
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: duration,
        size: size,
        rotationCorrection: 0,
      ),
    );
  }

  void emitCompleted([int? playerId]) {
    _send(playerId, VideoEvent(eventType: VideoEventType.completed));
  }

  void emitPlaying(bool isPlaying, [int? playerId]) {
    _send(
      playerId,
      VideoEvent(
        eventType: VideoEventType.isPlayingStateUpdate,
        isPlaying: isPlaying,
      ),
    );
  }

  void emitError(Object error, [int? playerId]) {
    for (final entry in _events.entries) {
      if (playerId != null && entry.key != playerId) continue;
      if (!entry.value.isClosed) entry.value.addError(error);
    }
  }

  void _send(int? playerId, VideoEvent event) {
    for (final entry in _events.entries) {
      if (playerId != null && entry.key != playerId) continue;
      if (!entry.value.isClosed) entry.value.add(event);
    }
  }
}
