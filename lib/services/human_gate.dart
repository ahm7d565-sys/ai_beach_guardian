import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../config/detection_config.dart';
import 'detection.dart';
import 'water_scene.dart';
import 'yolo_postprocessor.dart' show iou;

/// How much of the smaller box the two share, unless one is so much smaller
/// that they cannot be two views of one person (a ball, a distant swimmer).
double _containment(Rect a, Rect b, double minRatio) {
  final shared = a.intersect(b);
  if (shared.width <= 0 || shared.height <= 0) return 0;
  final areaA = a.width * a.height;
  final areaB = b.width * b.height;
  final small = math.min(areaA, areaB);
  if (small <= 0 || small < minRatio * math.max(areaA, areaB)) return 0;
  return shared.width * shared.height / small;
}

/// Whether two boxes show one person: nearly the same box, or a head and
/// shoulders box inside a whole body box. Two swimmers side by side do not
/// qualify.
bool isSamePerson(Rect a, Rect b) =>
    iou(a, b) >= 0.6 || _containment(a, b, 0.12) >= 0.75;

/// [detections] with one box per person. Boxes good enough to track win over
/// weaker ones, then the drowning detector's over the person net's, then the
/// more confident.
List<Detection> onePerPerson(
  List<Detection> detections, {
  required bool Function(Detection) isTrackable,
}) {
  int rank(Detection d) => (isTrackable(d) ? 2 : 0) + (d.fromPersonNet ? 0 : 1);
  final sorted = [...detections]
    ..sort((a, b) {
      final byRank = rank(b).compareTo(rank(a));
      return byRank != 0 ? byRank : b.confidence.compareTo(a.confidence);
    });
  final kept = <Detection>[];
  for (final d in sorted) {
    if (!kept.any((k) => isSamePerson(k.box, d.box))) kept.add(d);
  }
  return kept;
}

/// Lets a box of the drowning detector through only where the person net
/// (COCO class 0) sees, or has just seen, a human, or inside the water, where
/// that net misses small and half submerged swimmers. Everything else the
/// detector reports (trees, roofs, deck) is dropped before it is drawn, tracked
/// or scored.
class HumanGate {
  final List<({Rect box, double time})> _humans = [];

  /// Boxes nobody has confirmed yet, and where the net has looked closer.
  List<Detection> _unconfirmed = const [];
  final List<({Rect box, double time})> _looks = [];

  /// Whether [box] can be the human in [person].
  static bool matches(Rect box, Rect person) =>
      iou(box, person) >= 0.3 || _containment(box, person, 0.2) >= 0.6;

  /// Whether [persons] has a human at [box].
  static bool confirms(Rect box, List<Detection> persons) => persons.any(
    (p) => p.confidence >= HUMAN_CHECK_CONF && matches(box, p.box),
  );

  /// Adds what the person net found; null when it did not run on this frame.
  void see(List<Detection>? persons, double now) {
    _humans.removeWhere((h) => now - h.time > HUMAN_MEMORY_SECONDS);
    for (final p in persons ?? const <Detection>[]) {
      if (p.confidence >= HUMAN_CHECK_CONF) {
        _humans.add((box: p.box, time: now));
      }
    }
  }

  /// The detections that may be used. [verified] are the boxes of tracks
  /// already known to be human, [followed] those of the other tracks. With
  /// [water], a person out of the water is only ever a `person`, and a swimmer
  /// the net missed must be in the water.
  List<Detection> apply(
    List<Detection> detections, {
    Iterable<Rect> verified = const [],
    Iterable<Rect> followed = const [],
    WaterMap? water,
    bool poolOnly = true,
  }) {
    final result = <Detection>[];
    final unconfirmed = <Detection>[];
    for (final d in detections) {
      if (d.fromPersonNet || d.state == SwimmerState.outOfWater) {
        result.add(d);
        continue;
      }
      final known = verified.any((v) => matches(d.box, v));
      final human = known || _humans.any((h) => matches(d.box, h.box));
      final wet =
          water == null ||
          water.around(d.box, poolOnly: poolOnly) >= IN_WATER_MIN;
      if (wet && !known) unconfirmed.add(d);
      if (human && wet) {
        result.add(d);
      } else if (human) {
        result.add(
          Detection(box: d.box, confidence: d.confidence, fromPersonNet: true),
        );
      } else if (wet && d.state == SwimmerState.swimming) {
        result.add(d);
      } else if (water != null &&
          (d.confidence >= IN_WATER_CONF ||
              followed.any((f) => matches(d.box, f))) &&
          !_isHeld(d.box) &&
          water.encloses(d.box, poolOnly: poolOnly)) {
        result.add(d);
      }
    }
    _unconfirmed = unconfirmed;
    return result;
  }

  /// Whether [box] is something small at a person: a ball, not a swimmer.
  bool _isHeld(Rect box) =>
      _humans.any((h) => h.box.contains(box.center) && !matches(box, h.box));

  /// Where the person net should look closer next: around boxes it has not
  /// confirmed twice, drowning ones first, then whoever has waited longest.
  List<Rect> nextLooks(
    double now, {
    required double aspectRatio,
    required bool Function(Detection) isStrong,
  }) {
    _looks.removeWhere((l) => now - l.time > 10);
    double lookedAt(Detection d) => _looks
        .where((l) => matches(d.box, l.box))
        .fold(double.negativeInfinity, (last, l) => math.max(last, l.time));
    final waiting = [
      for (final d in _unconfirmed)
        // A region the size of the frame is what the net sees anyway.
        if (isStrong(d) &&
            _regionAround(d.box, aspectRatio).size.longestSide < 1)
          (d, lookedAt(d)),
    ];
    waiting.sort((a, b) {
      final byClass = b.$1.state.index.compareTo(a.$1.state.index);
      if (byClass != 0) return byClass;
      final byTime = a.$2.compareTo(b.$2);
      return byTime != 0 ? byTime : b.$1.confidence.compareTo(a.$1.confidence);
    });
    return [
      for (final (d, _) in waiting.take(CLOSER_LOOKS_PER_FRAME))
        _look(d.box, now, aspectRatio),
    ];
  }

  Rect _look(Rect box, double now, double aspectRatio) {
    _looks.add((box: box, time: now));
    return _regionAround(box, aspectRatio);
  }

  /// A square of pixels around [box], within the frame.
  static Rect _regionAround(Rect box, double aspectRatio) {
    final side =
        CLOSER_LOOK_ZOOM * math.max(box.width * aspectRatio, box.height);
    return Rect.fromCenter(
      center: box.center,
      width: side / aspectRatio,
      height: side,
    ).intersect(const Rect.fromLTRB(0, 0, 1, 1));
  }

  void reset() {
    _humans.clear();
    _looks.clear();
    _unconfirmed = const [];
  }
}
