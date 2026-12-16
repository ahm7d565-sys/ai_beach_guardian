/// What the detector says a person is doing. The order matches the class
/// indices of both detector models.
enum SwimmerState {
  swimming('swimming'),
  drowning('drowning'),

  /// Only reported by the overhead model. Drawn, but never tracked.
  outOfWater('out_of_water');

  const SwimmerState(this.label);

  final String label;
}

/// The camera placement, which selects the one detector that is loaded.
enum CameraAngle {
  side(
    title: 'Side-View',
    shortName: 'z5cc',
    asset: 'assets/models/z5cc_s448_final.tflite',
    classes: 2,
  ),
  overhead(
    title: 'Overhead',
    shortName: 'ddt_v2',
    asset: 'assets/models/ddt_v2_s640.tflite',
    classes: 3,
  );

  const CameraAngle({
    required this.title,
    required this.shortName,
    required this.asset,
    required this.classes,
  });

  final String title;
  final String shortName;
  final String asset;

  /// The first [classes] values of [SwimmerState] are this model's classes.
  final int classes;
}

const String kPoseModelAsset = 'assets/models/yolo11s_pose_s320.tflite';

/// COCO-pretrained detector used as the safety net: only class 0 (`person`) of
/// its [kPersonClasses] classes is read.
const String kPersonModelAsset = 'assets/models/yolo11n_person_s320.tflite';
const int kPersonClasses = 80;

/// COCO keypoints predicted by the pose model.
const int kKeypoints = 17;
