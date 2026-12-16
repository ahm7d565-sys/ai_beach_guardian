import 'dart:ui' show Rect;

import 'detection.dart';
import 'detector_models.dart';
import 'image_preprocessor.dart';
import 'inference_worker.dart';
import 'yolo_postprocessor.dart';

/// The optional pose model, loaded only while skeletons are shown. It runs in
/// its own isolate, so it does not hold up the detector's queue.
class PoseService {
  PoseService._(this._worker);

  final InferenceWorker _worker;

  static Future<PoseService> load() async {
    final path = await modelFile(kPoseModelAsset);
    final worker = await InferenceWorker.spawn('pose');
    try {
      await worker.load(path, 5 + kKeypoints * 3, threads: kSecondaryThreads);
    } catch (_) {
      worker.dispose();
      rethrow;
    }
    return PoseService._(worker);
  }

  /// The latest estimate's run inside its worker, for the timing log.
  Duration? lastTime;

  Future<List<PersonPose>> estimate(Frame frame, {Rect? roi}) async {
    final run = await _worker.run(frame, roi, _decode);
    lastTime = run.totalTime;
    return run.value;
  }

  void dispose() => _worker.dispose();
}

List<PersonPose> _decode(ModelOutput output) => decodePoses(
  output: output.values,
  anchors: output.anchors,
  letterbox: output.letterbox,
);
