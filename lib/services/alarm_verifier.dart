import 'dart:async';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../config/detection_config.dart';
import 'alert_snapshot.dart';
import 'drowning_filter.dart' show AlertLevel;
import 'gemini_client.dart';
import 'guardian_monitor.dart';
import 'image_preprocessor.dart';
import 'verification.dart';

/// Second stage of an alarm: asks Gemini about one picture. Never throws and
/// always answers within the timeout; whenever Gemini cannot, the local
/// decision stands and the alarm is raised.
class AlarmVerifier {
  AlarmVerifier({
    GeminiClient? client,
    this.encode = encodeAlertJpeg,
    this.timeout = const Duration(
      milliseconds: GEMINI_TIMEOUT_SECONDS * 1000 ~/ 1,
    ),
  }) : _client = client ?? GeminiClient();

  final GeminiClient _client;
  final Future<Uint8List> Function(Frame frame, Rect? box) encode;
  final Duration timeout;

  final Stopwatch _clock = Stopwatch()..start();
  final List<Duration> _calls = [];
  Duration? _pausedUntil;
  Duration? _connectedAt;
  String _pauseReason = '';

  /// Candidates being checked, by identity.
  final Set<DrowningAlarm> _checking = Set.identity();

  /// Whether this build has an API key.
  bool get isConfigured => _client.isConfigured;

  /// Starts checking every candidate of [snapshot] that is not being checked
  /// yet. [onResult] is called once for each. A mere warning already opens the
  /// connection, seconds before an alarm can follow.
  void check(
    MonitorSnapshot snapshot,
    Frame frame,
    void Function(DrowningAlarm candidate, Verification result) onResult,
  ) {
    if (isConfigured &&
        (snapshot.level == AlertLevel.warning || snapshot.missing.isNotEmpty)) {
      final last = _connectedAt;
      if (last == null || _clock.elapsed - last > const Duration(minutes: 1)) {
        _connectedAt = _clock.elapsed;
        unawaited(_client.connect());
      }
    }
    for (final candidate in snapshot.pending) {
      if (!_checking.add(candidate)) continue;
      unawaited(
        verify(candidate, frame).then((result) {
          _checking.remove(candidate);
          onResult(candidate, result);
        }),
      );
    }
  }

  Future<Verification> verify(DrowningAlarm candidate, Frame frame) async {
    if (!isConfigured) return const Verification.local('No API key');
    final now = _clock.elapsed;
    final pause = _pausedUntil;
    if (pause != null && now < pause) return Verification.local(_pauseReason);
    _calls.removeWhere((t) => now - t > const Duration(minutes: 1));
    if (_calls.length >= GEMINI_MAX_CALLS_PER_MINUTE) {
      return const Verification.local('Too many checks in a minute');
    }
    _calls.add(now);
    final clock = Stopwatch()..start();
    try {
      final result = await _ask(candidate, frame, clock).timeout(timeout);
      debugPrint(
        '[Gemini] #${candidate.trackId} ${candidate.reason.name}: '
        '${result.dismisses ? 'dismissed' : 'confirmed'} in '
        '${clock.elapsedMilliseconds} ms: ${result.reason}',
      );
      return result;
    } catch (error) {
      final reason = _describe(error);
      if (error is GeminiException && (error.isRateLimit || error.isAuth)) {
        _pausedUntil =
            _clock.elapsed +
            Duration(milliseconds: GEMINI_COOLDOWN_SECONDS * 1000 ~/ 1);
        _pauseReason = reason;
      }
      debugPrint(
        '[Gemini] #${candidate.trackId} local decision after '
        '${clock.elapsedMilliseconds} ms: $error',
      );
      return Verification.local(reason);
    }
  }

  Future<Verification> _ask(
    DrowningAlarm candidate,
    Frame frame,
    Stopwatch clock,
  ) async {
    final jpeg = await encode(frame, candidate.box);
    return _client.verify(
      jpeg,
      alertPrompt(candidate),
      timeout: timeout - clock.elapsed,
    );
  }

  static String _describe(Object error) => switch (error) {
    TimeoutException() => 'AI check timed out',
    SocketException() || HandshakeException() || HttpException() => 'Offline',
    GeminiException(isRateLimit: true) => 'AI rate limit reached',
    GeminiException(isAuth: true) => 'API key rejected',
    GeminiException() => 'AI service unavailable',
    _ => 'AI answer not usable',
  };

  void dispose() => _client.close();
}

/// What Gemini is asked. A single picture cannot show time, so the local
/// finding is part of the question.
String alertPrompt(DrowningAlarm alarm) {
  final finding = switch (alarm.reason) {
    AlarmReason.drowning =>
      'A drowning detector has classified the person in the magenta rectangle '
          'as drowning for several seconds.',
    AlarmReason.stationary =>
      'The person in the magenta rectangle has not moved for '
          '${alarm.seconds.round()} seconds.',
    AlarmReason.submerged =>
      'A swimmer was last seen in the magenta rectangle and has been missing '
          'for ${alarm.seconds.round()} seconds. The rectangle may show only '
          'water: the swimmer may be below the surface. In that case '
          'is_human_in_water and is_drowning_or_distress are true, unless a '
          'swimmer who is clearly fine is at that spot.',
  };
  return 'You are the second check of a drowning alarm that watches a '
      'swimming pool. This is one camera frame. $finding\n'
      'Answer in JSON:\n'
      '- is_water_or_pool_scene: the camera shows a swimming pool or open '
      'water, also when it films a screen playing such a video. False for '
      'rooms, desks, walls, streets.\n'
      '- is_human_in_water: the marked object is a real person in the water. '
      'False for balls, toys, floats, reflections, shadows, and for people '
      'beside the pool.\n'
      '- is_drowning_or_distress: the person may be unresponsive or in '
      'trouble: face down, head low or under, limp, upright and struggling, '
      'or lying motionless on the water, on their back too. '
      'False when they are clearly swimming, playing, standing or holding on '
      'upright with the head well above the water, or waving an arm in play. Judge '
      'their posture in the picture: the finding alone is no reason for true, '
      'since people also stand without moving. Only when they are '
      'too small or blurred to judge, trust the finding and answer true.\n'
      '- confidence: 0 to 1.\n'
      '- reason: one sentence of at most 15 words.';
}
