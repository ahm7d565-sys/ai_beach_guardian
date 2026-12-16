import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Loops the alarm sound while asked to.
class AlarmPlayer {
  AudioPlayer? _player;
  bool _wanted = false;

  /// Serializes player calls, which must not overlap.
  Future<void> _pending = Future.value();

  void setPlaying(bool playing) {
    if (playing == _wanted) return;
    _wanted = playing;
    _enqueue(() async {
      if (!playing) {
        await _player?.stop();
        return;
      }
      final player = _player ??= AudioPlayer();
      // The alarm stream is audible even when media or ringer are muted.
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            usageType: AndroidUsageType.alarm,
            contentType: AndroidContentType.sonification,
            audioFocus: AndroidAudioFocus.gain,
            stayAwake: false,
          ),
        ),
      );
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('sounds/alarm.wav'), volume: 1);
    });
  }

  void dispose() {
    _wanted = false;
    _enqueue(() async => _player?.dispose());
  }

  void _enqueue(Future<void> Function() action) {
    _pending = _pending.then((_) async {
      try {
        await action();
      } catch (error) {
        // A silent device must not take the visual alarm down with it.
        debugPrint('Alarm sound failed: $error');
      }
    });
  }
}
