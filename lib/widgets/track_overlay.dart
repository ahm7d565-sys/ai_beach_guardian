import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../services/detection.dart';
import '../services/drowning_filter.dart';
import '../services/guardian_monitor.dart';
import 'detection_overlay.dart';
import '../theme/app_theme.dart';

/// Draws each tracked swimmer with tactical corner brackets, its ID, state,
/// confidence and motion trail, and a marker where a swimmer disappeared.
/// Alarms and submerged markers pulse.
class TrackOverlay extends StatefulWidget {
  const TrackOverlay({
    super.key,
    required this.snapshot,
    this.showSightings = true,
    this.showOutsideZone = false,
  });

  final MonitorSnapshot snapshot;

  /// Whether detections that are not tracked people are drawn too.
  final bool showSightings;

  /// Whether sightings outside the pool zone are drawn too.
  final bool showOutsideZone;

  @override
  State<TrackOverlay> createState() => _TrackOverlayState();
}

class _TrackOverlayState extends State<TrackOverlay>
    with SingleTickerProviderStateMixin {
  // Under 3 flashes per second, to stay clear of photosensitive triggers.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(TrackOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Animates only while something pulses, to save power.
  void _sync() {
    final snapshot = widget.snapshot;
    final wanted = snapshot.alarms.isNotEmpty || snapshot.missing.isNotEmpty;
    if (wanted && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!wanted && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TrackPainter(
      widget.snapshot,
      _pulse,
      widget.showSightings,
      widget.showOutsideZone,
      context.isArabic,
    ),
    size: Size.infinite,
  );
}

/// Teal while swimming, amber while a drowning classification or a warning
/// is being checked by the time rules, red once an alarm is raised.
Color trackColor(TrackedPerson person) => switch (person.level) {
  AlertLevel.alarm => AppColors.alarm,
  AlertLevel.warning => AppColors.warning,
  AlertLevel.none => person.checking ? AppColors.warning : AppColors.safe,
};

/// Label of a detection that is not a tracked person.
/// Below this box width (logical pixels), a calm box in a frame with other
/// boxes gets a short label; below [kTinyBoxWidth], only its ID.
const double kCompactBoxWidth = 72;
const double kTinyBoxWidth = 30;

/// The label of a tracked person whose box is [boxWidth] pixels wide.
/// Warnings and alarms always keep the full [TrackedPerson.tag]; so does a
/// lone box ([crowded] false), which overlaps no one.
String personLabel(
  TrackedPerson person,
  double boxWidth, {
  bool crowded = true,
}) {
  if (person.level != AlertLevel.none ||
      !crowded ||
      boxWidth >= kCompactBoxWidth) {
    return person.tag;
  }
  final mark = person.checking ? '?' : '';
  if (boxWidth < kTinyBoxWidth) return '#${person.id}$mark';
  return '#${person.id}$mark · ${(person.detection.confidence * 100).round()}%';
}

/// The same for an untracked detection; empty means no label at all.
String sightingLabel(
  Sighting sighting,
  double boxWidth, {
  bool crowded = true,
}) {
  if (!crowded || boxWidth >= kCompactBoxWidth) return sightingTag(sighting);
  if (boxWidth < kTinyBoxWidth) return '';
  return '${(sighting.detection.confidence * 100).round()}%';
}

String sightingTag(Sighting sighting) {
  final d = sighting.detection;
  final unconfirmed = d.state == SwimmerState.drowning ? '?' : '';
  final zone = sighting.insideZone ? '' : ' · outside zone';
  return '${d.label}$unconfirmed · ${(d.confidence * 100).round()}%$zone';
}

/// Draws the four corners of [rect] as rounded brackets.
void paintBrackets(Canvas canvas, Rect rect, Paint paint) {
  final length = (rect.shortestSide * 0.28).clamp(6.0, 28.0);
  final r = math.min(6.0, length / 2);
  final path = Path();
  for (final (corner, dx, dy) in [
    (rect.topLeft, 1.0, 1.0),
    (rect.topRight, -1.0, 1.0),
    (rect.bottomRight, -1.0, -1.0),
    (rect.bottomLeft, 1.0, -1.0),
  ]) {
    path
      ..moveTo(corner.dx, corner.dy + dy * length)
      ..lineTo(corner.dx, corner.dy + dy * r)
      ..quadraticBezierTo(corner.dx, corner.dy, corner.dx + dx * r, corner.dy)
      ..lineTo(corner.dx + dx * length, corner.dy);
  }
  canvas.drawPath(path, paint);
}

/// Above this many boxes in one frame, labels and strokes shrink so that a
/// crowded pool stays readable.
const int kCrowdedBoxes = 8;

/// Label scale for a frame showing [boxes] boxes: 1 up to [kCrowdedBoxes],
/// then 0.8, and 0.7 beyond 20.
double crowdLabelScale(int boxes) => boxes <= kCrowdedBoxes
    ? 1
    : boxes <= 20
    ? 0.8
    : 0.7;

class _TrackPainter extends CustomPainter {
  _TrackPainter(
    this.snapshot,
    this.pulse,
    this.showSightings,
    this.showOutsideZone,
    this.arabic,
  ) : super(repaint: pulse);

  /// Whether the labels are in Arabic.
  final bool arabic;

  String _text(String label) => arabic ? arabicTag(label) : label;

  final MonitorSnapshot snapshot;
  final Animation<double> pulse;
  final bool showSightings;
  final bool showOutsideZone;

  /// The sightings that are drawn.
  Iterable<Sighting> get _sightings => showSightings
      ? snapshot.sightings.where((s) => s.insideZone || showOutsideZone)
      : const [];

  static Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    final boxes =
        snapshot.people.length + snapshot.bystanders.length + _sightings.length;
    final scale = crowdLabelScale(boxes);
    final crowded = boxes > 1;
    final taken = <Rect>[];
    final labels = <void Function()>[];
    // Detected, but not (yet) a tracked person: thin, quiet brackets.
    if (showSightings) {
      for (final sighting in _sightings) {
        final d = sighting.detection;
        final color = !sighting.insideZone
            ? AppColors.neutral
            : d.state == SwimmerState.drowning
            ? AppColors.warning
            : AppColors.safe;
        final rect = scaleBox(d.box, size);
        paintBrackets(canvas, rect, _stroke(color.withValues(alpha: 0.8), 1.5));
        final label = sightingLabel(sighting, rect.width, crowded: crowded);
        if (label.isEmpty) continue;
        labels.add(
          () => paintTag(
            canvas,
            size,
            rect,
            _text(label),
            color.withValues(alpha: 0.75),
            textColor: color == AppColors.neutral ? Colors.white : Colors.black,
            scale: scale,
            taken: taken,
          ),
        );
      }
    }

    for (final person in snapshot.bystanders) {
      final rect = scaleBox(person.box, size);
      paintBrackets(canvas, rect, _stroke(AppColors.neutral, 2));
      labels.add(
        () => paintTag(
          canvas,
          size,
          rect,
          _text(
            '${person.state.label} · ${(person.confidence * 100).round()}%',
          ),
          AppColors.neutral,
          scale: scale,
          taken: taken,
        ),
      );
    }

    // The most urgent last: drawn on top, and first to place their labels.
    final people = [...snapshot.people]
      ..sort((a, b) => a.level.index.compareTo(b.level.index));
    for (final person in people) {
      final color = trackColor(person);
      final held = person.lostSeconds > 0;
      final rect = scaleBox(person.detection.box, size);
      final rounded = RRect.fromRectAndRadius(rect, const Radius.circular(8));
      _trail(canvas, size, person.trail, color);

      // A tint marks anyone being checked; an alarm pulses.
      if (person.level == AlertLevel.alarm) {
        canvas.drawRRect(
          rounded,
          Paint()..color = color.withValues(alpha: 0.12 + 0.28 * pulse.value),
        );
      } else if (color != AppColors.safe) {
        canvas.drawRRect(
          rounded,
          Paint()..color = color.withValues(alpha: 0.12),
        );
      }
      // A faint full outline keeps the box readable between the brackets.
      canvas.drawRRect(
        rounded,
        _stroke(color.withValues(alpha: held ? 0.15 : 0.3), 1),
      );
      paintBrackets(
        canvas,
        rect,
        _stroke(
          held ? color.withValues(alpha: 0.5) : color,
          // Alarms keep full weight, however crowded.
          person.level == AlertLevel.alarm ? 4 : 3 * scale,
        ),
      );
      final progress = person.alarmProgress;
      if (progress != null) _progressBar(canvas, size, rect, progress, color);
      labels.add(
        () => paintTag(
          canvas,
          size,
          rect,
          _text(personLabel(person, rect.width, crowded: crowded)),
          color,
          textColor: color == AppColors.alarm ? Colors.white : Colors.black,
          // An alarm's label is never shrunk.
          scale: person.level == AlertLevel.alarm ? 1 : scale,
          taken: taken,
          essential: person.level != AlertLevel.none,
        ),
      );
    }
    for (final paintLabel in labels.reversed) {
      paintLabel();
    }

    for (final person in snapshot.missing) {
      _trail(canvas, size, person.trail, AppColors.warning);
      _marker(
        canvas,
        size,
        person.box,
        Color.lerp(AppColors.warning, AppColors.alarm, pulse.value)!,
        '#${person.id} · ${person.countdown}',
        progress: person.timeout > 0 ? person.seconds / person.timeout : null,
      );
    }
    for (final alarm in snapshot.alarms) {
      final box = alarm.lastBox;
      if (box == null) continue;
      _marker(
        canvas,
        size,
        box,
        AppColors.alarm,
        '#${alarm.trackId} MISSING\nlast seen here',
      );
    }
  }

  /// A slim bar under the box: how close a countdown is to an alarm.
  void _progressBar(
    Canvas canvas,
    Size size,
    Rect rect,
    double progress,
    Color color,
  ) {
    const height = 4.0;
    final top = math.min(rect.bottom + 4, size.height - height);
    final track = Rect.fromLTWH(rect.left, top, rect.width, height);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(track, const Radius.circular(height / 2)),
        Paint()..color = AppColors.scrim,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, top, track.width * progress, height),
          const Radius.circular(height / 2),
        ),
        Paint()..color = color,
      );
  }

  /// A line through recent positions, fading towards the oldest.
  void _trail(Canvas canvas, Size size, List<Offset> trail, Color color) {
    Offset scaled(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    for (var i = 1; i < trail.length; i++) {
      canvas.drawLine(
        scaled(trail[i - 1]),
        scaled(trail[i]),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.15 + 0.45 * i / trail.length),
      );
    }
  }

  void _marker(
    Canvas canvas,
    Size size,
    Rect box,
    Color color,
    String text, {
    double? progress,
  }) {
    final rect = scaleBox(box, size);
    final stroke = _stroke(color, 3);
    final radius = rect.longestSide * 0.5;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()..color = color.withValues(alpha: 0.12 + 0.2 * pulse.value),
    );
    paintBrackets(canvas, rect, stroke);
    // An expanding ring draws the eye to the spot.
    canvas.drawCircle(
      rect.center,
      radius * (1 + 0.3 * pulse.value),
      _stroke(color.withValues(alpha: 0.6), 2),
    );
    // The countdown, as a ring filling towards the alarm.
    if (progress != null) {
      canvas.drawCircle(
        rect.center,
        radius * 0.85,
        _stroke(color.withValues(alpha: 0.2), 4),
      );
      canvas.drawArc(
        Rect.fromCircle(center: rect.center, radius: radius * 0.85),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        _stroke(color, 4),
      );
    }

    final painter = TextPainter(
      text: TextSpan(
        text: _text(text),
        style: const TextStyle(
          color: Colors.black,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    // Centred under the box, kept on screen.
    final tag = Rect.fromLTWH(
      (rect.center.dx - painter.width / 2 - 7).clamp(
        0,
        (size.width - painter.width - 14).clamp(0, size.width),
      ),
      (rect.bottom + 6).clamp(
        0,
        (size.height - painter.height - 6).clamp(0, size.height),
      ),
      painter.width + 14,
      painter.height + 6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tag, const Radius.circular(10)),
      Paint()..color = color,
    );
    painter.paint(canvas, tag.topLeft + const Offset(7, 3));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_TrackPainter oldDelegate) =>
      oldDelegate.snapshot != snapshot ||
      oldDelegate.showSightings != showSightings ||
      oldDelegate.showOutsideZone != showOutsideZone ||
      oldDelegate.arabic != arabic;
}
