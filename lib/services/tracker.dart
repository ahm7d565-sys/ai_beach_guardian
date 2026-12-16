import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import '../config/detection_config.dart';
import 'detection.dart';
import 'human_gate.dart' show isSamePerson;
import 'yolo_postprocessor.dart' show iou;

/// Absorbs rounding of frame times.
const double _epsilon = 1e-6;

/// One person followed across frames.
class Track {
  Track._(this.id, this.detection, double now, {required bool strong})
    : firstSeen = now,
      lastSeen = now,
      firstBox = detection.box,
      strongHits = strong ? 1 : 0,
      fromPrimary = !detection.fromPersonNet,
      _widthSum = detection.box.width,
      _heightSum = detection.box.height;

  final int id;

  /// The most recent detection matched to this track.
  Detection detection;

  final double firstSeen;
  double lastSeen;

  /// Where the person first appeared.
  final Rect firstBox;

  /// Number of matched frames.
  int hits = 1;

  /// Matched frames whose detection reached its class threshold. A track
  /// started below it (from the tracking floor) begins at 0.
  int strongHits;

  /// Consecutive matched frames now, and the most so far.
  int _run = 1;
  int longestRun = 1;

  /// Frames since the track began in which it was looked for.
  int frames = 1;

  /// Share of those frames with a detection above its class threshold. A
  /// swimmer the detector sees only now and then says nothing by vanishing.
  double get reliability => strongHits / frames;

  /// How often the person net (COCO class 0) has confirmed this track.
  int humanHits = 0;

  /// Clear detections by the drowning detector with water on all sides.
  int insideHits = 0;

  /// Whether the latest detection was one of them.
  bool inside = false;

  /// When the track was seen lately, and whether as drowning.
  final List<({double time, bool drowning, Offset center})> recent = [];

  /// How many of [insideHits] were `drowning`.
  int insideDrowning = 0;

  /// Whether the person has got at least [IN_WATER_MOVE] box sizes away from
  /// where they first appeared.
  bool moved = false;

  /// Smoothed share of water around the person; null until measured.
  double? waterAround;

  /// The same just under them.
  double? waterBelow;

  void addWater(double around, double below) {
    double smooth(double? last, double next) =>
        last == null ? next : last + (next - last) * 0.2;
    waterAround = smooth(waterAround, around);
    waterBelow = smooth(waterBelow, below);
  }

  /// Whether the drowning detector itself (not only the person safety net)
  /// has ever reported this person.
  bool fromPrimary;

  /// Matched often enough in a row to be believed. Stays true once reached.
  bool confirmed = false;

  /// Whether the track was matched in the latest frame.
  bool visible = true;

  Rect get box => detection.box;

  double _widthSum;
  double _heightSum;

  double get meanWidth => _widthSum / hits;
  double get meanHeight => _heightSum / hits;

  /// Movement of the box center per second.
  Offset _velocity = Offset.zero;

  /// Where the box is expected at [now]. Motion is only extrapolated while the
  /// track is being matched: a lost track stays where it was last seen.
  Rect _predict(double now) =>
      visible ? box.shift(_velocity * (now - lastSeen)) : box;

  void _assign(Detection next, double now, {required bool strong}) {
    final dt = now - lastSeen;
    // After a gap the old velocity says nothing.
    if (!visible) {
      _velocity = Offset.zero;
    } else if (dt > 0) {
      final measured = (next.box.center - box.center) / dt;
      _velocity = hits == 1 ? measured : (_velocity + measured) / 2;
    }
    detection = next;
    lastSeen = now;
    hits += 1;
    _run = visible ? _run + 1 : 1;
    if (_run > longestRun) longestRun = _run;
    if (strong) strongHits += 1;
    if (!next.fromPersonNet) fromPrimary = true;
    _widthSum += next.box.width;
    _heightSum += next.box.height;
    final from = next.box.center - firstBox.center;
    if (from.dx.abs() >= IN_WATER_MOVE * meanWidth ||
        from.dy.abs() >= IN_WATER_MOVE * meanHeight) {
      moved = true;
    }
  }
}

/// ByteTrack-style multi-object tracker. High detections are matched first and
/// may start tracks; weak ones can only keep a currently followed track alive.
/// There is no limit on the number of tracks. Times are in seconds.
class ByteTracker {
  static const double highConfidence = 0.50;
  static const double lowConfidence = 0.10;
  static const double newTrackConfidence = 0.60;

  /// Smallest overlap for a confident and for a weak detection.
  static const double highIou = 0.20;
  static const double lowIou = 0.50;

  /// Consecutive matched frames that confirm a new track.
  static const int confirmHits = 2;

  /// How long a lost track can still be picked up again.
  static const double maxLostSeconds = 5;

  /// IoU, but a box that switches between a person's head and whole body stays
  /// on their track.
  ///
  /// So does a small swimmer seen in a close-up: a slight movement of them, or
  /// of the camera, shifts such a box past itself.
  static double _overlap(Track track, Rect a, Detection next) {
    final b = next.box;
    final overlap = iou(a, b);
    if (overlap >= highIou) return overlap;
    final near =
        (track.detection.closeUp || next.closeUp) &&
        (a.center.dx - b.center.dx).abs() <= math.max(a.width, b.width) &&
        (a.center.dy - b.center.dy).abs() <= math.max(a.height, b.height);
    return near || isSamePerson(a, b) ? highIou : overlap;
  }

  final List<Track> _tracks = [];
  int _nextId = 1;

  /// Confirmed and tentative tracks, visible and lost.
  List<Track> get tracks => List.unmodifiable(_tracks);

  /// Matches one frame's [detections] to the tracks.
  ///
  /// [isStrong] says which detections are evidence (they count in
  /// [Track.strongHits]); [isHigh] which ones are matched first and may start
  /// a track, and defaults to [isStrong]. A strong detection is always high.
  /// Without either, [highConfidence] and [newTrackConfidence] apply.
  ///
  /// [isStrict] tracks keep the matching they had before [isHigh] existed: a
  /// lost one is picked up again only by a strong detection, and a weaker one
  /// keeps it alive only while visible and at [lowIou]. The monitor passes
  /// its armed tracks, so that a weak detection (a ripple where a swimmer went
  /// under) can never stand in for a swimmer that alerts are timing.
  ///
  /// An unmatched track for which [isUnobserved] is true was not looked for
  /// on this frame (its model was skipped): it is held as it was, neither
  /// matched nor lost.
  List<Track> update(
    List<Detection> detections,
    double now, {
    bool Function(Detection)? isStrong,
    bool Function(Detection)? isHigh,
    bool Function(Track)? isStrict,
    bool Function(Track)? isUnobserved,
  }) {
    bool strong(Detection d) =>
        isStrong?.call(d) ?? d.confidence >= highConfidence;
    bool highEnough(Detection d) => strong(d) || (isHigh?.call(d) ?? false);
    bool weak(Detection d) => !strong(d) && d.confidence >= lowConfidence;
    bool strict(Track t) => isStrict?.call(t) ?? false;
    _tracks.removeWhere((t) => now - t.lastSeen > maxLostSeconds + _epsilon);

    final remaining = {
      for (final d in detections)
        if (highEnough(d) || weak(d)) d,
    };
    final predicted = {for (final t in _tracks) t: t._predict(now)};
    final matched = <Track, Detection>{};

    // Best pairs first, each track and detection used once.
    void match(
      bool Function(Track) tracks,
      bool Function(Detection) eligible,
      double minIou,
    ) {
      final pairs = <(double, Track, Detection)>[
        for (final track in _tracks)
          if (!matched.containsKey(track) && tracks(track))
            for (final detection in remaining)
              if (eligible(detection))
                if (_overlap(track, predicted[track]!, detection)
                    case final overlap when overlap >= minIou)
                  (overlap, track, detection),
      ]..sort((a, b) => b.$1.compareTo(a.$1));
      for (final (_, track, detection) in pairs) {
        if (!matched.containsKey(track) && remaining.remove(detection)) {
          matched[track] = detection;
        }
      }
    }

    // 1: strong detections against confirmed tracks, lost ones included.
    match((t) => t.confirmed, strong, highIou);
    // 2: strict tracks seen in the previous frame take weaker detections, as
    // before the tracking floor existed.
    match((t) => t.confirmed && t.visible && strict(t), weak, lowIou);
    // 3: other confirmed tracks, lost ones included, take detections above
    // the tracking floor ...
    match(
      (t) => t.confirmed && !strict(t),
      (d) => highEnough(d) && !strong(d),
      highIou,
    );
    // ... and, while visible, the weakest ones.
    match(
      (t) => t.confirmed && t.visible && !strict(t),
      (d) => !highEnough(d),
      lowIou,
    );
    // 4: the remaining high ones confirm tentative tracks.
    match((t) => !t.confirmed, highEnough, highIou);

    for (final track in _tracks) {
      final detection = matched[track];
      if (detection != null) {
        track
          .._assign(detection, now, strong: strong(detection))
          ..visible = true;
        track.frames++;
        if (track.hits >= confirmHits) track.confirmed = true;
      } else if (!(isUnobserved?.call(track) ?? false)) {
        track.frames++;
        track.visible = false;
      }
    }
    // A tentative track must be matched in consecutive frames.
    _tracks.removeWhere((t) => !t.confirmed && !t.visible);

    for (final detection in remaining) {
      if (!highEnough(detection)) continue;
      if (isStrong != null ||
          isHigh != null ||
          detection.confidence >= newTrackConfidence) {
        _tracks.add(
          Track._(_nextId++, detection, now, strong: strong(detection)),
        );
      }
    }
    return tracks;
  }

  void remove(int id) => _tracks.removeWhere((t) => t.id == id);

  /// Forgets all tracks. IDs keep counting, so they are never reused.
  void reset() => _tracks.clear();
}
