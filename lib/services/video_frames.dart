import 'package:flutter/services.dart';

import 'image_preprocessor.dart';

/// Where a test video continues after the frame at [shown], when its playback
/// clock stands at [playhead]. It plays in real time like a live camera: a slow
/// phone skips frames instead of slowing the video, and every timer with it,
/// down. No more than [maxSkip] at once, so that people can still be followed.
Duration nextVideoPosition({
  required Duration shown,
  required Duration playhead,
  required Duration step,
  Duration maxSkip = const Duration(seconds: 1),
}) {
  final due = shown + step;
  final latest = shown + maxSkip;
  if (playhead < due) return due;
  return playhead > latest ? latest : playhead;
}

/// Reads single frames of a video file through Android's
/// MediaMetadataRetriever (see MainActivity.kt). One video is open at a time.
class VideoFrames {
  static const _channel = MethodChannel('ai_beach_guardian/video');

  /// Longest frame side: more than the models see even of a cropped pool.
  static const _maxSide = 960;

  /// Opens [path] and returns its duration.
  static Future<Duration> open(String path) async {
    final millis = await _channel.invokeMethod<int>('open', {'path': path});
    return Duration(milliseconds: millis ?? 0);
  }

  /// The upright frame shown at [position], or null if it cannot be decoded.
  static Future<RgbaFrame?> frameAt(Duration position) async {
    final frame = await _channel.invokeMapMethod<String, Object>('frame', {
      'timeMs': position.inMilliseconds,
      'maxSide': _maxSide,
    });
    if (frame == null) return null;
    return RgbaFrame(
      bytes: frame['bytes']! as Uint8List,
      width: frame['width']! as int,
      height: frame['height']! as int,
    );
  }

  static Future<void> close() => _channel.invokeMethod<void>('close');
}
