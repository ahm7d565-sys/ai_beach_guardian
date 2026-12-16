import 'dart:ui' show Offset, Rect;

import 'detector_models.dart';

export 'detector_models.dart' show SwimmerState;

/// One detected person.
class Detection {
  const Detection({
    required this.box,
    required this.confidence,
    this.state = SwimmerState.swimming,
    this.fromPersonNet = false,
    this.closeUp = false,
  });

  /// Box in coordinates normalized to `[0, 1]` of the upright source image,
  /// so it can be drawn at any display size.
  final Rect box;

  /// Score of [state], the highest of the class scores.
  final double confidence;

  final SwimmerState state;

  /// Found only by the person safety net, which cannot tell what the person is
  /// doing; [state] is then `swimming`.
  final bool fromPersonNet;

  /// Seen only in a close-up of a part of the pool, so not looked for on frames
  /// whose close-up shows another part.
  final bool closeUp;

  String get label => fromPersonNet ? 'person' : state.label;

  /// The drowning confidence of this sighting: zero unless it was classified
  /// as drowning.
  double get drowningScore => state == SwimmerState.drowning ? confidence : 0;
}

/// One body keypoint, normalized like [Detection.box].
typedef Keypoint = ({Offset point, double visibility});

/// A person found by the pose model. For drawing only: no alert uses it.
class PersonPose {
  const PersonPose({
    required this.box,
    required this.confidence,
    required this.keypoints,
  });

  final Rect box;
  final double confidence;

  /// The 17 COCO keypoints, in COCO order.
  final List<Keypoint> keypoints;
}

/// Everything produced by one pass of the detector.
class DetectionResult {
  const DetectionResult({
    required this.detections,
    required this.angle,
    required this.imageWidth,
    required this.imageHeight,
    required this.topScore,
    required this.inferenceTime,
    required this.totalTime,
    this.zoom = 1,
    this.personNet = false,
    this.inputShape = const [],
    this.outputShape = const [],
    this.rawCount = 0,
    this.nmsCount = 0,
    this.personRawCount,
    this.personNmsCount,
    this.scoreHistogram,
    this.personScoreHistogram,
    this.personSkipped = false,
    this.closeUp,
    this.persons,
    this.closerLooks = const [],
    this.preprocessTime = Duration.zero,
    this.decodeTime = Duration.zero,
    this.personTime,
    this.personInferenceTime,
    this.backend = 'CPU',
  });

  /// Everyone the person net (COCO class 0) found, including those the
  /// drowning detector found too; null when it did not run on this frame.
  final List<Detection>? persons;

  /// Who it found when looking closer at single boxes.
  final List<Detection> closerLooks;

  /// Whether the (active) person safety net was skipped on this frame by the
  /// Balanced performance mode. Its tracks are then held, not lost.
  final bool personSkipped;

  /// The part of the frame the drowning model looked at a second time, or null.
  final Rect? closeUp;

  /// Drowning detector stages inside its worker: letterboxing the frame into
  /// the input tensor, and decoding plus NMS ([inferenceTime] is between).
  final Duration preprocessTime;
  final Duration decodeTime;

  /// The person safety net's whole run (it overlaps the detector) and its
  /// interpreter time; null when it did not run on this frame.
  final Duration? personTime;
  final Duration? personInferenceTime;

  /// The drowning detector's TFLite backend: GPU, XNNPACK or CPU.
  final String backend;

  /// Pre-NMS scores in bins of 0.01 (101 of them), for the debug log; the
  /// person net's is null when it did not run.
  final List<int>? scoreHistogram;
  final List<int>? personScoreHistogram;

  /// Tensor shapes of the drowning detector, as read from the interpreter.
  final List<int> inputShape;
  final List<int> outputShape;

  /// Drowning detector boxes above the internal confidence, before and after
  /// NMS.
  final int rawCount;
  final int nmsCount;

  /// The same for the person safety net, or null when it did not run.
  final int? personRawCount;
  final int? personNmsCount;

  /// Whether the person safety net is active (loaded and working). See
  /// [personSkipped] for whether it ran on this very frame.
  final bool personNet;

  /// Which detector produced this.
  final CameraAngle angle;

  /// Resolution gain from running on a cropped region.
  final double zoom;

  final List<Detection> detections;

  /// Size of the upright source image.
  final int imageWidth;
  final int imageHeight;

  /// Highest class score of any anchor, including ones under the threshold.
  final double topScore;

  /// Time spent inside the TFLite interpreter.
  final Duration inferenceTime;

  /// Preprocessing + inference + postprocessing.
  final Duration totalTime;
}
