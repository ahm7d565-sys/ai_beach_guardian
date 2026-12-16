import 'package:flutter/material.dart';

import '../services/detection.dart';
import '../services/guardian_monitor.dart';
import '../services/yolo_postprocessor.dart' show iou;
import '../theme/app_theme.dart';

/// COCO keypoint pairs that are joined by a line.
const List<(int, int)> _bones = [
  (0, 1), (0, 2), (1, 3), (2, 4), // head
  (5, 6), (5, 7), (7, 9), (6, 8), (8, 10), // shoulders and arms
  (5, 11), (6, 12), (11, 12), // torso
  (11, 13), (13, 15), (12, 14), (14, 16), // legs
];

const double _minVisibility = 0.5;

/// Smallest overlap that attributes a pose to a swimmer.
const double _minPoseIou = 0.3;

/// The poses that belong to tracked swimmers, at most one each. Anyone else the
/// pose model found is not drawn.
List<PersonPose> posesOfSwimmers(
  List<PersonPose> poses,
  List<TrackedPerson> swimmers,
) {
  final free = [...poses];
  final matched = <PersonPose>[];
  for (final swimmer in swimmers) {
    PersonPose? best;
    var overlap = _minPoseIou;
    for (final pose in free) {
      final value = iou(pose.box, swimmer.detection.box);
      if (value >= overlap) {
        best = pose;
        overlap = value;
      }
    }
    if (best == null) continue;
    free.remove(best);
    matched.add(best);
  }
  return matched;
}

/// Draws COCO 17-keypoint skeletons. Display only.
class SkeletonOverlay extends StatelessWidget {
  const SkeletonOverlay({super.key, required this.poses});

  final List<PersonPose> poses;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _SkeletonPainter(poses), size: Size.infinite),
  );
}

class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter(this.poses);

  final List<PersonPose> poses;

  @override
  void paint(Canvas canvas, Size size) {
    final bone = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = AppColors.accent;
    final joint = Paint()..color = Colors.white;
    for (final pose in poses) {
      Offset? at(int i) {
        final keypoint = pose.keypoints[i];
        if (keypoint.visibility < _minVisibility) return null;
        return Offset(
          keypoint.point.dx * size.width,
          keypoint.point.dy * size.height,
        );
      }

      for (final (a, b) in _bones) {
        final from = at(a);
        final to = at(b);
        if (from != null && to != null) canvas.drawLine(from, to, bone);
      }
      for (var i = 0; i < pose.keypoints.length; i++) {
        final point = at(i);
        if (point != null) canvas.drawCircle(point, 3, joint);
      }
    }
  }

  @override
  bool shouldRepaint(_SkeletonPainter oldDelegate) =>
      oldDelegate.poses != poses;
}
