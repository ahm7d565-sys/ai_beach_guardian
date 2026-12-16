import 'package:flutter/material.dart';

import '../services/pool_zone.dart';
import '../theme/app_theme.dart';

/// Draws the pool polygon over the preview and, when [onChanged] is given, lets
/// the user edit it: drag any corner on its own (a perspective quadrilateral
/// traces the water exactly), tap to place corners until there are 4, and
/// long-press to add a corner to the nearest edge.
class PoolZoneLayer extends StatefulWidget {
  const PoolZoneLayer({super.key, required this.points, this.onChanged});

  /// Polygon in coordinates normalized to `[0, 1]`.
  final List<Offset> points;
  final ValueChanged<List<Offset>>? onChanged;

  @override
  State<PoolZoneLayer> createState() => _PoolZoneLayerState();
}

class _PoolZoneLayerState extends State<PoolZoneLayer> {
  /// How close, in logical pixels, a drag must start to grab a point.
  static const double _grabRadius = 36;

  int? _dragged;

  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    final paint = CustomPaint(
      painter: _ZonePainter(widget.points, editing: onChanged != null),
      size: Size.infinite,
    );
    if (onChanged == null) return IgnorePointer(child: paint);

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        Offset normalize(Offset local) => Offset(
          (local.dx / size.width).clamp(0.0, 1.0),
          (local.dy / size.height).clamp(0.0, 1.0),
        );

        int? nearest(Offset local) {
          int? best;
          var bestDistance = _grabRadius;
          for (final (i, p) in widget.points.indexed) {
            final distance =
                (Offset(p.dx * size.width, p.dy * size.height) - local)
                    .distance;
            if (distance <= bestDistance) {
              best = i;
              bestDistance = distance;
            }
          }
          return best;
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A stray tap must not add a fifth corner to a finished zone.
          onTapUp: (details) {
            if (widget.points.length >= PoolZone.minPoints) return;
            onChanged([...widget.points, normalize(details.localPosition)]);
          },
          // Not on a handle: holding a corner before dragging it must not
          // add another one.
          onLongPressStart: (details) {
            if (nearest(details.localPosition) != null) return;
            onChanged(
              PoolZone.withCorner(
                widget.points,
                normalize(details.localPosition),
              ),
            );
          },
          onPanDown: (details) => _dragged = nearest(details.localPosition),
          onPanUpdate: (details) {
            final index = _dragged;
            if (index == null || index >= widget.points.length) return;
            onChanged(
              [...widget.points]..[index] = normalize(details.localPosition),
            );
          },
          onPanEnd: (_) => _dragged = null,
          child: paint,
        );
      },
    );
  }
}

class _ZonePainter extends CustomPainter {
  _ZonePainter(this.points, {required this.editing});

  final List<Offset> points;
  final bool editing;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final scaled = [
      for (final p in points) Offset(p.dx * size.width, p.dy * size.height),
    ];
    final path = Path()..addPolygon(scaled, scaled.length > 2);
    if (scaled.length > 2) {
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.accent.withValues(alpha: editing ? 0.2 : 0.08),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.accent,
    );
    if (!editing) return;
    // Large handles: each corner is dragged on its own.
    for (final point in scaled) {
      canvas.drawCircle(
        point,
        18,
        Paint()..color = AppColors.accent.withValues(alpha: 0.25),
      );
      canvas.drawCircle(point, 10, Paint()..color = AppColors.accent);
      canvas.drawCircle(point, 4, Paint()..color = Colors.black);
    }
  }

  @override
  bool shouldRepaint(_ZonePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.editing != editing;
}
