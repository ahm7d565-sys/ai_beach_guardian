import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Colors of the brand mark, the same in both themes.
abstract final class SaverBrand {
  static const Color navy = Color(0xFF0A2540);
  static const Color teal = Color(0xFF0E8E96);
  static const Color coral = Color(0xFFFF5F5F);
  static const Gradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, Color(0xFF0C5570), teal],
  );
}

/// The SAVER mark: a lifebuoy with a pulse that runs out into a wave. The
/// launcher icon is rendered from the same painter (`tool/render_icon.dart`).
class SaverLogo extends StatelessWidget {
  const SaverLogo({super.key, this.size = 96, this.progress = 1});

  final double size;

  /// 0..1: how much of the pulse line is drawn.
  final double progress;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'SAVER',
    image: true,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: SaverBrand.gradient,
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [
          BoxShadow(
            color: SaverBrand.navy.withValues(alpha: 0.35),
            blurRadius: size * 0.2,
            offset: Offset(0, size * 0.06),
          ),
        ],
      ),
      child: CustomPaint(painter: SaverMarkPainter(progress: progress)),
    ),
  );
}

class SaverMarkPainter extends CustomPainter {
  const SaverMarkPainter({
    this.progress = 1,
    this.radius = 0.35,
    this.monochrome = false,
  });

  final double progress;

  /// Outer radius of the lifebuoy as a share of the size.
  final double radius;

  /// All white, for Android's themed icons.
  final bool monochrome;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final center = size.center(Offset.zero);
    final outer = side * radius;
    final band = outer * 0.36;
    final ring = Rect.fromCircle(center: center, radius: outer - band / 2);

    if (!monochrome) {
      canvas.drawCircle(
        center.translate(0, side * 0.012),
        outer - band / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = band
          ..color = const Color(0x38000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * 0.02),
      );
    }
    final white = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band
      ..color = Colors.white;
    if (monochrome) {
      // One color only: gaps stand for the coral bands.
      for (var i = 0; i < 4; i++) {
        canvas.drawArc(ring, i * math.pi / 2 - 0.5, 1.0, false, white);
      }
    } else {
      canvas.drawCircle(center, outer - band / 2, white);
      final coral = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band
        ..color = SaverBrand.coral;
      for (var i = 0; i < 4; i++) {
        canvas.drawArc(
          ring,
          i * math.pi / 2 + math.pi / 4 - 0.31,
          0.62,
          false,
          coral,
        );
      }
    }

    // The pulse, then the wave, inside the ring.
    final inner = outer - band;
    Offset at(double x, double y) => center + Offset(x * inner, y * inner);
    final line = Path()..moveTo(at(-0.72, 0.06).dx, at(-0.72, 0.06).dy);
    for (final (x, y) in const [
      (-0.46, 0.06),
      (-0.3, -0.42),
      (-0.08, 0.46),
      (0.08, -0.14),
    ]) {
      line.lineTo(at(x, y).dx, at(x, y).dy);
    }
    line.cubicTo(
      at(0.22, 0.36).dx,
      at(0.22, 0.36).dy,
      at(0.44, -0.36).dx,
      at(0.44, -0.36).dy,
      at(0.74, 0.06).dx,
      at(0.74, 0.06).dy,
    );
    final metric = line.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = inner * 0.17
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(SaverMarkPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.radius != radius ||
      oldDelegate.monochrome != monochrome;
}

/// Soft waves along the bottom of the splash and sign-in screens.
class WavePainter extends CustomPainter {
  const WavePainter({required this.phase, required this.color});

  /// 0..1, one full period.
  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (layer, height, alpha) in const [
      (0, 0.55, 0.28),
      (1, 0.4, 0.4),
      (2, 0.26, 0.6),
    ]) {
      final top = size.height * (1 - height);
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width + 6; x += 6) {
        final angle =
            2 * math.pi * (x / size.width * (1 + 0.25 * layer) + phase) +
            layer * 1.7;
        path.lineTo(x, top + math.sin(angle) * size.height * 0.07);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: color.a * alpha),
      );
    }
  }

  @override
  bool shouldRepaint(WavePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.color != color;
}
