import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../config/detection_config.dart';
import 'human_gate.dart' show isSamePerson;

/// Chooses the part of the pool the drowning model looks at a second time.
///
/// A child in a wide CCTV picture is too small for the model even in a crop of
/// the whole pool. Parts of the pool are searched in turn; as soon as there is
/// a hint of someone, the close-up stays on them, with a glance at the rest of
/// the pool in between.
class CloseUpPlanner {
  /// Parts of the pool searched in turn, as fractions of it. They overlap by
  /// more than a small swimmer, so that nobody is cut in two in all of them.
  static const List<Rect> _parts = [
    Rect.fromLTRB(0, 0, 0.6, 0.6),
    Rect.fromLTRB(0.4, 0.4, 1, 1),
    Rect.fromLTRB(0.4, 0, 1, 0.6),
    Rect.fromLTRB(0, 0.4, 0.6, 1),
  ];

  /// How long someone lost from sight is still looked for.
  static const double _memorySeconds = 2;

  /// Every so many frames with a suspect, another part is searched instead.
  static const int _glanceEvery = 4;

  int _frame = 0;
  int _part = 0;
  int _look = 0;
  List<({Rect box, double seen, double looked})> _suspects = const [];

  /// Adds the [boxes] of possible small swimmers found at [now], the most
  /// worrying first.
  void suspect(Iterable<Rect> boxes, double now) {
    final next = <({Rect box, double seen, double looked})>[];
    for (final box in boxes) {
      if (next.any((s) => _isSame(s.box, box))) continue;
      final known = _suspects.where((s) => _isSame(s.box, box));
      next.add((
        box: box,
        seen: now,
        looked: known.isEmpty ? double.negativeInfinity : known.first.looked,
      ));
    }
    for (final s in _suspects) {
      if (now - s.seen <= _memorySeconds &&
          !next.any((n) => _isSame(n.box, s.box))) {
        next.add(s);
      }
    }
    _suspects = next;
  }

  /// The same swimmer a frame later, who may have moved by a body length.
  static bool _isSame(Rect a, Rect b) =>
      isSamePerson(a, b) ||
      a.inflate(0.5 * math.max(a.width, a.height)).contains(b.center);

  /// The close-up for the next frame, or null for none. [pool] is the region
  /// the model sees anyway.
  Rect? next(Rect pool, {required double aspectRatio, required double now}) {
    if (pool.width * pool.height >= CLOSE_UP_MAX_POOL) return null;
    final frame = _frame++;
    if (_suspects.isEmpty) {
      // Searching is worth half the frames, not all of them.
      return frame.isEven ? _nextPart(pool) : null;
    }
    if (frame % _glanceEvery == _glanceEvery - 1) return _nextPart(pool);
    // Whoever has waited longest.
    var index = 0;
    for (var i = 1; i < _suspects.length; i++) {
      if (_suspects[i].looked < _suspects[index].looked) index = i;
    }
    final s = _suspects[index];
    _suspects = [..._suspects]
      ..[index] = (box: s.box, seen: s.seen, looked: now);
    return around(
      s.box,
      pool,
      aspectRatio: aspectRatio,
      zoom: CLOSE_UP_ZOOMS[_look++ % CLOSE_UP_ZOOMS.length],
    );
  }

  Rect _nextPart(Rect pool) {
    final part = _parts[_part++ % _parts.length];
    return Rect.fromLTRB(
      pool.left + part.left * pool.width,
      pool.top + part.top * pool.height,
      pool.left + part.right * pool.width,
      pool.top + part.bottom * pool.height,
    );
  }

  /// A square of pixels around [box], moved so that it stays within [pool].
  static Rect around(
    Rect box,
    Rect pool, {
    required double aspectRatio,
    required double zoom,
  }) {
    // In units of the frame's height.
    final side = math.max(
      zoom * math.max(box.width * aspectRatio, box.height),
      CLOSE_UP_MIN_SIZE * math.max(pool.width * aspectRatio, pool.height),
    );
    final width = math.min(side / aspectRatio, pool.width);
    final height = math.min(side, pool.height);
    return Rect.fromLTWH(
      _within(box.center.dx - width / 2, pool.left, pool.right - width),
      _within(box.center.dy - height / 2, pool.top, pool.bottom - height),
      width,
      height,
    );
  }

  /// Whether a look at [region] would find the small swimmer in [box]: one that
  /// is too wide for them says nothing about them.
  static bool shows(Rect? region, Rect box, double aspectRatio) {
    if (region == null || !region.contains(box.center)) return false;
    final side = math.max(region.width * aspectRatio, region.height);
    final size = math.max(box.width * aspectRatio, box.height);
    return side <= 1.5 * CLOSE_UP_ZOOMS.reduce(math.max) * size;
  }

  /// [num.clamp] throws when rounding puts [high] a hair below [low].
  static double _within(double value, double low, double high) =>
      math.max(low, math.min(value, high));

  void reset() {
    _suspects = const [];
    _frame = 0;
    _part = 0;
    _look = 0;
  }
}
