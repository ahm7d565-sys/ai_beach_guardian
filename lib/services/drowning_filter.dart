import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'guardian_settings.dart';
import 'tracker.dart';

enum AlertLevel { none, warning, alarm }

/// Absorbs rounding of frame times.
const double _epsilon = 1e-6;

/// Rule 1: the average drowning confidence of a track over a rolling window.
/// Frames in which it is swimming or lost count as zero. Reaching [threshold]
/// warns; staying there for [alarmSeconds] more (adjustable in Settings) is
/// sustained drowning, which the monitor turns into a Level 2 alarm.
class DrowningScoreRule {
  static const double windowSeconds = 2;
  static const double minAgeSeconds = 1.9;
  static const double threshold = 0.50;

  /// Default of how long the warning must last without a break to become an
  /// alarm ([GuardianSettings.sustainedDrowningSeconds]).
  static const double alarmSeconds = 3;

  final Map<int, List<({double time, double score})>> _histories = {};
  final Map<int, double> _averages = {};

  /// When each track's history began: its first frame, or the last reset.
  final Map<int, double> _started = {};

  /// When the current unbroken warning of each track began.
  final Map<int, double> _warningSince = {};

  /// How long the track has warned without a break, or zero.
  double sustainedSeconds(int trackId, double now) {
    final since = _warningSince[trackId];
    return since == null ? 0 : now - since;
  }

  /// The rolling average, or zero while the track is too young.
  double scoreOf(int trackId) => _averages[trackId] ?? 0;

  bool warns(int trackId) => scoreOf(trackId) >= threshold - _epsilon;

  /// Adds one frame.
  void update(List<Track> tracks, double now) {
    final ids = {for (final t in tracks) t.id};
    _histories.removeWhere((id, _) => !ids.contains(id));
    _averages.removeWhere((id, _) => !ids.contains(id));
    _warningSince.removeWhere((id, _) => !ids.contains(id));
    _started.removeWhere((id, _) => !ids.contains(id));

    for (final track in tracks) {
      final samples = _histories.putIfAbsent(track.id, () => []);
      samples.add((
        time: now,
        score: track.visible ? track.detection.drowningScore : 0,
      ));
      samples.removeWhere((s) => now - s.time >= windowSeconds - _epsilon);

      // Counted from the last reset too, so that after an acknowledgement the
      // rule starts afresh instead of averaging a single frame.
      final started = _started.putIfAbsent(track.id, () => now);
      if (now - started < minAgeSeconds - _epsilon) continue;
      var sum = 0.0;
      for (final s in samples) {
        sum += s.score;
      }
      _averages[track.id] = sum / samples.length;
      if (warns(track.id)) {
        _warningSince.putIfAbsent(track.id, () => now);
      } else {
        // Any dip below the threshold starts the count again.
        _warningSince.remove(track.id);
      }
    }
  }

  /// Whether [trackId] has warned for [seconds] without a break.
  bool sustained(int trackId, double now, {double seconds = alarmSeconds}) =>
      sustainedSeconds(trackId, now) >= seconds - _epsilon;

  void reset() {
    _histories.clear();
    _averages.clear();
    _warningSince.clear();
    _started.clear();
  }
}

/// Share of the stationary timer at which a warning is raised.
const double kStationaryWarningRatio = 0.5;

/// Centroids are averaged over this long, so that box jitter from splashing or
/// partial submersion does not count as movement.
const double _smoothingSeconds = 0.5;

/// Length of the motion trail.
const double _trailSeconds = 3;

/// One sighting. [center] is normalized to the image; [size] is the mean box
/// side as a fraction of the shorter image side.
typedef _Sample = ({double time, Offset raw, Offset center, double size});

class _History {
  /// Oldest first.
  final List<_Sample> samples = [];
  double stillSeconds = 0;
}

/// The stationary (immobility) rule: no horizontal progress. Can be switched
/// off. Also keeps the motion trails.
///
/// A person has been still for as long as every centroid, going back in time,
/// lies within `motionRadiusFactor * average box size` of the current one.
/// Thrashing in place therefore counts as still, while swimming away and coming
/// back does not.
class StationaryRule {
  final Map<int, _History> _histories = {};

  /// How long a track has made no progress, in seconds.
  double stillSecondsOf(int trackId) => _histories[trackId]?.stillSeconds ?? 0;

  /// Recent centroids, normalized to the image, oldest first.
  List<Offset> trailOf(int trackId) {
    final samples = _histories[trackId]?.samples;
    if (samples == null || samples.isEmpty) return const [];
    final from = samples.last.time - _trailSeconds;
    return [
      for (final s in samples)
        if (s.time >= from) s.center,
    ];
  }

  /// Adds one frame. Tracks not seen in it keep their state.
  void update(
    List<Track> tracks, {
    required double now,
    required double aspectRatio,
    required GuardianSettings settings,
  }) {
    final ids = {for (final t in tracks) t.id};
    _histories.removeWhere((id, _) => !ids.contains(id));

    // Distances are measured in units of the shorter image side, so that they
    // mean the same horizontally and vertically.
    final sx = math.max(aspectRatio, 1.0);
    final sy = math.max(1 / aspectRatio, 1.0);
    double distance(Offset a, Offset b) =>
        Offset((a.dx - b.dx) * sx, (a.dy - b.dy) * sy).distance;

    for (final track in tracks) {
      if (!track.visible) continue;
      final history = _histories.putIfAbsent(track.id, _History.new);
      final samples = history.samples;

      var sum = track.box.center;
      var count = 1;
      for (final s in samples.reversed) {
        if (now - s.time > _smoothingSeconds + _epsilon) break;
        sum += s.raw;
        count++;
      }
      final center = sum / count.toDouble();
      samples.add((
        time: now,
        raw: track.box.center,
        center: center,
        size: (track.box.width * sx + track.box.height * sy) / 2,
      ));

      // Keep one sample at least as old as the longest span still needed.
      final keep = math.max(settings.stationarySeconds, _trailSeconds);
      while (samples.length > 1 && samples[1].time <= now - keep + _epsilon) {
        samples.removeAt(0);
      }

      var size = 0.0;
      for (final s in samples) {
        size += s.size;
      }
      final radius = settings.motionRadiusFactor * size / samples.length;

      var since = now;
      for (final s in samples.reversed) {
        if (distance(s.center, center) >= radius) break;
        since = s.time;
      }
      history.stillSeconds = now - since;
    }
  }

  /// Whether [seconds] of stillness has reached [ratio] of the timer.
  static bool reached(
    double seconds,
    GuardianSettings settings,
    double ratio,
  ) => seconds >= settings.stationarySeconds * ratio - _epsilon;

  void reset() => _histories.clear();
}
