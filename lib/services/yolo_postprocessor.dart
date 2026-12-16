import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'detection.dart';
import 'detector_models.dart';
import 'letterbox.dart';

/// Deliberately low: the tracker uses weak detections to hold on to partly
/// submerged swimmers, and applies its own higher thresholds.
const double kMinConfidence = 0.10;

/// NMS is class-agnostic, so one swimmer never gets both a `swimming` and a
/// `drowning` box.
const double kNmsIou = 0.70;

/// Threshold for showing detections that are not tracked (still images,
/// `out_of_water`) and pose skeletons.
const double kDisplayConfidence = 0.25;

/// Most boxes one frame keeps after NMS, as Ultralytics' `max_det`. Far above
/// any real pool; it only bounds the work on a broken output.
const int kMaxDetections = 300;

/// Pre-NMS candidates per 0.01 of score, from 0 to 1: bin `i` counts scores in
/// `[i / 100, (i + 1) / 100)`. Lets the debug log count boxes above any
/// threshold without sending every score out of the worker.
const int kScoreBins = 101;

/// The bin of [score]; the epsilon keeps float32 values such as 0.35 in theirs.
int scoreBin(double score) => (score * 100 + 1e-4).floor().clamp(0, 100);

/// How many scores in [histogram] reach [threshold].
int countAtLeast(List<int>? histogram, double threshold) {
  if (histogram == null) return 0;
  var count = 0;
  for (var i = scoreBin(threshold); i < histogram.length; i++) {
    count += histogram[i];
  }
  return count;
}

/// Returns the model output as `[channels, anchors]`, whether the tensor of
/// [shape] is `[1, channels, anchors]` or `[1, anchors, channels]`.
({Float32List values, int anchors}) toChannelsFirst(
  Float32List raw,
  List<int> shape,
  int channels,
) {
  if (shape.length == 3 && shape[0] == 1) {
    if (shape[1] == channels) return (values: raw, anchors: shape[2]);
    if (shape[2] == channels) {
      final anchors = shape[1];
      final values = Float32List(channels * anchors);
      for (var a = 0; a < anchors; a++) {
        for (var c = 0; c < channels; c++) {
          values[c * anchors + a] = raw[a * channels + c];
        }
      }
      return (values: values, anchors: anchors);
    }
  }
  throw StateError(
    'Unexpected output tensor $shape: expected [1, $channels, N] or '
    '[1, N, $channels].',
  );
}

/// Factors that turn box coordinates into model-input pixels. They may come as
/// `0..1` or already in pixels; this is decided over the whole tensor, since a
/// single tiny pixel box would look normalized on its own.
(double, double) _boxScale(Float32List output, int anchors, Letterbox box) {
  var largest = 0.0;
  for (var i = 0; i < 4 * anchors; i++) {
    if (output[i] > largest) largest = output[i];
  }
  return largest <= 2.0
      ? (box.inputWidth.toDouble(), box.inputHeight.toDouble())
      : (1.0, 1.0);
}

/// The box of [anchor] mapped to the source image, or null if it is empty.
Rect? _boxAt(
  Float32List output,
  int anchors,
  int anchor,
  (double, double) scale,
  Letterbox letterbox,
) {
  final cx = output[anchor] * scale.$1;
  final cy = output[anchors + anchor] * scale.$2;
  final w = output[2 * anchors + anchor] * scale.$1;
  final h = output[3 * anchors + anchor] * scale.$2;
  if (!(w > 0 && h > 0)) return null;
  final box = letterbox.toSource(
    cx - w / 2,
    cy - h / 2,
    cx + w / 2,
    cy + h / 2,
  );
  // Boxes lying entirely in the padding collapse to nothing.
  return box.width <= 0 || box.height <= 0 ? null : box;
}

/// Turns the raw YOLO11 head output `[4 + classes, anchors]` into detections.
///
/// [output] is flattened row-major: rows 0..3 are `cx, cy, w, h`, every
/// following row is an already-sigmoided class score, in [SwimmerState] order.
/// [candidates] is the number of anchors above [confidenceThreshold] before
/// NMS, and [histogram] their scores, for the debug log.
({
  List<Detection> detections,
  double topScore,
  int candidates,
  Int32List histogram,
})
decodeYolo({
  required Float32List output,
  required int classes,
  required int anchors,
  required Letterbox letterbox,
  double confidenceThreshold = kMinConfidence,
  double iouThreshold = kNmsIou,
  int maxDetections = kMaxDetections,
}) {
  assert(classes <= SwimmerState.values.length);
  assert(output.length == (4 + classes) * anchors);

  final scale = _boxScale(output, anchors, letterbox);
  final candidates = <Detection>[];
  final histogram = Int32List(kScoreBins);
  var topScore = 0.0;
  for (var i = 0; i < anchors; i++) {
    var best = 0;
    var score = output[4 * anchors + i];
    for (var c = 1; c < classes; c++) {
      final other = output[(4 + c) * anchors + i];
      if (other > score) {
        score = other;
        best = c;
      }
    }
    if (score > topScore) topScore = score;
    // Written this way so that NaN scores are rejected too.
    if (!(score >= confidenceThreshold)) continue;

    final box = _boxAt(output, anchors, i, scale, letterbox);
    if (box == null) continue;
    histogram[scoreBin(score)]++;
    candidates.add(
      Detection(box: box, confidence: score, state: SwimmerState.values[best]),
    );
  }

  return (
    detections: nonMaxSuppression(
      candidates,
      iouThreshold,
      box: (d) => d.box,
      score: (d) => d.confidence,
      maxResults: maxDetections,
    ),
    topScore: topScore,
    candidates: candidates.length,
    histogram: histogram,
  );
}

/// A person box overlapping every usable primary box by less than this is
/// someone the primary model missed.
const double kPersonMergeIou = 0.45;

/// Reads class 0 (`person`) of a raw COCO YOLO11 head `[84, anchors]`; all other
/// classes are ignored. [candidates] counts boxes before NMS.
({List<Detection> detections, int candidates, Int32List histogram})
decodePersons({
  required Float32List output,
  required int anchors,
  required Letterbox letterbox,
  double confidenceThreshold = kMinConfidence,
  double iouThreshold = kNmsIou,
  int maxDetections = kMaxDetections,
}) {
  assert(output.length == (4 + kPersonClasses) * anchors);

  final scale = _boxScale(output, anchors, letterbox);
  final candidates = <Detection>[];
  final histogram = Int32List(kScoreBins);
  for (var i = 0; i < anchors; i++) {
    final score = output[4 * anchors + i];
    if (!(score >= confidenceThreshold)) continue;
    final box = _boxAt(output, anchors, i, scale, letterbox);
    if (box == null) continue;
    histogram[scoreBin(score)]++;
    candidates.add(Detection(box: box, confidence: score, fromPersonNet: true));
  }
  return (
    detections: nonMaxSuppression(
      candidates,
      iouThreshold,
      box: (d) => d.box,
      score: (d) => d.confidence,
      maxResults: maxDetections,
    ),
    candidates: candidates.length,
    histogram: histogram,
  );
}

/// [primary] plus the [persons] it missed. Primary boxes too weak to pass
/// [isUsable] (to start a track) do not hide a person.
List<Detection> mergePersons(
  List<Detection> primary,
  List<Detection> persons, {
  required bool Function(Detection) isUsable,
}) {
  final usable = primary.where(isUsable).toList();
  return [
    ...primary,
    for (final person in persons)
      if (!usable.any((d) => iou(d.box, person.box) >= kPersonMergeIou)) person,
  ];
}

/// [wide], what the drowning model found in the pool, plus what it found in the
/// [closeUps] of [region]. Whoever is in both keeps the more confident box.
List<Detection> mergeCloseUps(
  List<Detection> wide,
  List<Detection> closeUps,
  Rect region, {
  required bool Function(Rect a, Rect b) isSame,
}) {
  final result = [...wide];
  final marginX = 0.02 * region.width, marginY = 0.02 * region.height;
  for (final d in closeUps) {
    final box = d.box;
    // Cut off by the region, not by the frame: half a body, or no body at all.
    if ((region.left > 0 && box.left < region.left + marginX) ||
        (region.top > 0 && box.top < region.top + marginY) ||
        (region.right < 1 && box.right > region.right - marginX) ||
        (region.bottom < 1 && box.bottom > region.bottom - marginY)) {
      continue;
    }
    final same = result.indexWhere((w) => isSame(w.box, box));
    if (same < 0) {
      result.add(_seenClose(d));
    } else if (result[same].confidence < d.confidence) {
      // Too weak in the wide view to be followed there on its own.
      result[same] = result[same].confidence < kDisplayConfidence
          ? _seenClose(d)
          : d;
    }
  }
  return result;
}

Detection _seenClose(Detection d) => Detection(
  box: d.box,
  confidence: d.confidence,
  state: d.state,
  closeUp: true,
);

/// Turns the raw YOLO11-pose output `[4 + 1 + 17 * 3, anchors]` into people
/// with keypoints. Each keypoint is `x, y, visibility`.
List<PersonPose> decodePoses({
  required Float32List output,
  required int anchors,
  required Letterbox letterbox,
  double confidenceThreshold = kDisplayConfidence,
  double iouThreshold = kNmsIou,
}) {
  const channels = 5 + kKeypoints * 3;
  assert(output.length == channels * anchors);

  final scale = _boxScale(output, anchors, letterbox);
  final selected = <(int, double, Rect)>[];
  for (var i = 0; i < anchors; i++) {
    final score = output[4 * anchors + i];
    if (!(score >= confidenceThreshold)) continue;
    final box = _boxAt(output, anchors, i, scale, letterbox);
    if (box != null) selected.add((i, score, box));
  }
  final kept = nonMaxSuppression(
    selected,
    iouThreshold,
    box: (s) => s.$3,
    score: (s) => s.$2,
  );

  // Keypoints are checked separately from the boxes, and only on confident
  // anchors: background anchors can hold wild coordinates.
  var largest = 0.0;
  for (final (i, _, _) in kept) {
    for (var k = 0; k < kKeypoints; k++) {
      final x = output[(5 + 3 * k) * anchors + i];
      final y = output[(6 + 3 * k) * anchors + i];
      largest = math.max(largest, math.max(x, y));
    }
  }
  final normalized = largest <= 2.0;
  final sx = normalized ? letterbox.inputWidth.toDouble() : 1.0;
  final sy = normalized ? letterbox.inputHeight.toDouble() : 1.0;

  return [
    for (final (i, score, box) in kept)
      PersonPose(
        box: box,
        confidence: score,
        keypoints: [
          for (var k = 0; k < kKeypoints; k++)
            _keypoint(
              letterbox,
              output[(5 + 3 * k) * anchors + i] * sx,
              output[(6 + 3 * k) * anchors + i] * sy,
              output[(7 + 3 * k) * anchors + i],
            ),
        ],
      ),
  ];
}

Keypoint _keypoint(Letterbox letterbox, double x, double y, double visibility) {
  final Offset point = letterbox.toSource(x, y, x, y).topLeft;
  return (point: point, visibility: visibility);
}

/// Greedy NMS over all candidates regardless of class, highest score first.
/// Keeps at most [maxResults] boxes.
List<T> nonMaxSuppression<T>(
  List<T> candidates,
  double iouThreshold, {
  required Rect Function(T) box,
  required double Function(T) score,
  int maxResults = kMaxDetections,
}) {
  final sorted = [...candidates]..sort((a, b) => score(b).compareTo(score(a)));
  final kept = <T>[];
  for (final candidate in sorted) {
    if (kept.length >= maxResults) break;
    if (!kept.any((k) => iou(box(k), box(candidate)) > iouThreshold)) {
      kept.add(candidate);
    }
  }
  return kept;
}

/// Intersection over union. The ratio is the same in normalized and in pixel
/// coordinates of one image, since both axes scale independently.
double iou(Rect a, Rect b) {
  final width = math.min(a.right, b.right) - math.max(a.left, b.left);
  final height = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
  if (width <= 0 || height <= 0) return 0;
  final intersection = width * height;
  final union = a.width * a.height + b.width * b.height - intersection;
  return union <= 0 ? 0 : intersection / union;
}
