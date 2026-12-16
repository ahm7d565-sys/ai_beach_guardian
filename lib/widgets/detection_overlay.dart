import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/detection.dart';
import '../theme/app_theme.dart';

/// A box normalized to `[0, 1]`, in the pixels of a canvas of [size].
Rect scaleBox(Rect box, Size size) => Rect.fromLTRB(
  box.left * size.width,
  box.top * size.height,
  box.right * size.width,
  box.bottom * size.height,
);

/// Draws a text label on a rounded [color] pill above [rect], or inside it
/// when there is no room; kept on screen, shortened if wider than it. [scale]
/// shrinks the text and padding, for crowded frames.
///
/// With [taken], the label moves to a place where it covers none of these
/// labels, and is added to them. One that finds none is left out, unless it is
/// [essential].
void paintTag(
  Canvas canvas,
  Size size,
  Rect rect,
  String label,
  Color color, {
  Color textColor = Colors.white,
  double scale = 1,
  List<Rect>? taken,
  bool essential = false,
}) {
  final padX = 7 * scale;
  final padY = 2 * scale;
  final text = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        color: textColor,
        fontSize: 13 * scale,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: math.max(0, size.width - 2 * padX));

  final tagHeight = text.height + 2 * padY;
  final tagWidth = text.width + 2 * padX;
  final gap = 3 * scale;
  final above = rect.top - tagHeight - gap;
  Rect at(double top) => Rect.fromLTWH(
    math.max(0, math.min(rect.left, size.width - tagWidth)),
    top,
    tagWidth,
    tagHeight,
  );
  var tag = at(above >= 0 ? above : rect.top + gap);
  if (taken != null) {
    final free =
        [
          tag,
          // Clear of the progress bar under the box.
          at(rect.bottom + 10),
          at(rect.top + gap),
          at(above - tagHeight - gap),
        ].where(
          (t) =>
              t.top >= 0 &&
              t.bottom <= size.height &&
              !taken.any((other) => other.overlaps(t)),
        );
    if (free.isEmpty && !essential) {
      text.dispose();
      return;
    }
    tag = free.firstOrNull ?? tag;
    taken.add(tag);
  }
  canvas.drawRRect(
    RRect.fromRectAndRadius(tag, Radius.circular(tagHeight / 2)),
    Paint()..color = color.withValues(alpha: 0.92),
  );
  text.paint(canvas, tag.topLeft + Offset(padX, padY));
  text.dispose();
}

Color stateColor(SwimmerState state) => switch (state) {
  SwimmerState.swimming => AppColors.safe,
  SwimmerState.drowning => AppColors.alarm,
  SwimmerState.outOfWater => AppColors.neutral,
};

/// Draws the people found in a still image over a child that has the same aspect
/// ratio as that image.
class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({super.key, required this.detections});

  final List<Detection> detections;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _BoxPainter(detections), size: Size.infinite);
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.detections);

  final List<Detection> detections;

  @override
  void paint(Canvas canvas, Size size) {
    for (final detection in detections) {
      final rect = scaleBox(detection.box, size);
      final color = stateColor(detection.state);
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = color,
      );
      paintTag(
        canvas,
        size,
        rect,
        '${detection.label} '
        '${(detection.confidence * 100).toStringAsFixed(0)}%',
        color,
      );
    }
  }

  @override
  bool shouldRepaint(_BoxPainter oldDelegate) =>
      oldDelegate.detections != detections;
}
