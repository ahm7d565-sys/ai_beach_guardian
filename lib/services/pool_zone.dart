import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart';

/// The water area, as a polygon in coordinates normalized to `[0, 1]` of the
/// upright camera image.
@immutable
class PoolZone {
  const PoolZone({
    this.points = const [],
    this.enabled = false,
    this.landscape = false,
  });

  /// A zone found automatically: the area that holds the water.
  factory PoolZone.around(Rect area, {required double aspectRatio}) => PoolZone(
    points: [area.topLeft, area.topRight, area.bottomRight, area.bottomLeft],
    enabled: true,
    landscape: aspectRatio > 1,
  );

  static const int minPoints = 4;

  /// Where the editor starts when no zone is drawn for this orientation: a
  /// perspective trapezoid (far edge narrower), to be dragged onto the water.
  static const List<Offset> startingCorners = [
    Offset(0.2, 0.35),
    Offset(0.8, 0.35),
    Offset(0.95, 0.9),
    Offset(0.05, 0.9),
  ];

  /// [points] with [point] inserted into the nearest edge, so that adding a
  /// corner never makes the outline cross itself.
  static List<Offset> withCorner(List<Offset> points, Offset point) {
    if (points.length < 3) return [...points, point];
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final a = points[i];
      final b = points[(i + 1) % points.length];
      final edge = b - a;
      final lengthSquared = edge.distanceSquared;
      final t = lengthSquared == 0
          ? 0.0
          : (((point - a).dx * edge.dx + (point - a).dy * edge.dy) /
                    lengthSquared)
                .clamp(0.0, 1.0);
      final distance = (point - (a + edge * t)).distance;
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    return [...points]..insert(best + 1, point);
  }

  final List<Offset> points;
  final bool enabled;

  /// Orientation of the image the polygon was drawn on. A polygon does not
  /// carry over to the other orientation.
  final bool landscape;

  bool get isDefined => points.length >= minPoints;

  /// Whether the mask applies to images of the given aspect ratio.
  bool appliesTo(double aspectRatio) =>
      enabled && isDefined && landscape == aspectRatio > 1;

  PoolZone copyWith({bool? enabled}) => PoolZone(
    points: points,
    enabled: enabled ?? this.enabled,
    landscape: landscape,
  );

  /// The region to run the detector on: the polygon's bounding box grown by
  /// [padding] of its size on every side. Null when the mask does not apply.
  Rect? cropFor(double aspectRatio, {double padding = 0.1}) {
    if (!appliesTo(aspectRatio)) return null;
    var bounds = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
    }
    final dx = bounds.width * padding;
    final dy = bounds.height * padding;
    return Rect.fromLTRB(
      math.max(0, bounds.left - dx),
      math.max(0, bounds.top - dy),
      math.min(1, bounds.right + dx),
      math.min(1, bounds.bottom + dy),
    );
  }

  /// Share of a box's area that must lie inside the polygon for the person in
  /// it to count as in the water.
  static const double minBoxOverlap = 0.6;

  /// Whether a person in [box] is in the water: the box's center is inside
  /// the polygon, and so is at least [minBoxOverlap] of its area. Someone on
  /// the deck whose feet touch the edge is outside.
  bool containsBox(Rect box) =>
      contains(box.center) && overlapFraction(box) >= minBoxOverlap - 1e-9;

  /// Share of [box]'s area inside the polygon, 0 to 1. The ratio is the same
  /// in normalized and in pixel coordinates.
  double overlapFraction(Rect box) {
    final area = box.width * box.height;
    if (area <= 0 || points.length < 3) {
      return points.length >= 3 && contains(box.center) ? 1 : 0;
    }
    // Sutherland-Hodgman: the polygon clipped to the box, one edge at a time.
    var clipped = points;
    for (final (inside, cross)
        in <(bool Function(Offset), Offset Function(Offset, Offset))>[
          ((p) => p.dx >= box.left, (a, b) => _atX(a, b, box.left)),
          ((p) => p.dx <= box.right, (a, b) => _atX(a, b, box.right)),
          ((p) => p.dy >= box.top, (a, b) => _atY(a, b, box.top)),
          ((p) => p.dy <= box.bottom, (a, b) => _atY(a, b, box.bottom)),
        ]) {
      if (clipped.isEmpty) break;
      final next = <Offset>[];
      for (var i = 0; i < clipped.length; i++) {
        final current = clipped[i];
        final previous = clipped[(i + clipped.length - 1) % clipped.length];
        if (inside(current)) {
          if (!inside(previous)) next.add(cross(previous, current));
          next.add(current);
        } else if (inside(previous)) {
          next.add(cross(previous, current));
        }
      }
      clipped = next;
    }
    return (_area(clipped) / area).clamp(0.0, 1.0);
  }

  static Offset _atX(Offset a, Offset b, double x) =>
      Offset(x, a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx));

  static Offset _atY(Offset a, Offset b, double y) =>
      Offset(a.dx + (b.dx - a.dx) * (y - a.dy) / (b.dy - a.dy), y);

  /// Shoelace area of a polygon.
  static double _area(List<Offset> polygon) {
    var twice = 0.0;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      twice += polygon[j].dx * polygon[i].dy - polygon[i].dx * polygon[j].dy;
    }
    return twice.abs() / 2;
  }

  /// Even-odd ray casting test.
  bool contains(Offset p) {
    var inside = false;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      final a = points[i];
      final b = points[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Distance from [p] to the polygon outline, as a fraction of the shorter
  /// image side, so that it means the same horizontally and vertically.
  double distanceToBorder(Offset p, double aspectRatio) {
    final sx = math.max(aspectRatio, 1.0);
    final sy = math.max(1 / aspectRatio, 1.0);
    Offset scaled(Offset o) => Offset(o.dx * sx, o.dy * sy);

    final q = scaled(p);
    var nearest = double.infinity;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      final a = scaled(points[i]);
      final edge = scaled(points[j]) - a;
      final lengthSquared = edge.distanceSquared;
      final t = lengthSquared == 0
          ? 0.0
          : (((q - a).dx * edge.dx + (q - a).dy * edge.dy) / lengthSquared)
                .clamp(0.0, 1.0);
      nearest = math.min(nearest, (q - (a + edge * t)).distance);
    }
    return nearest;
  }
}
