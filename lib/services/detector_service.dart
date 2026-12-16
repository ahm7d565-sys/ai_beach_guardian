import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart' show debugPrint;

import 'detection.dart';
import 'detector_models.dart';
import 'human_gate.dart' show isSamePerson;
import 'image_preprocessor.dart';
import 'inference_worker.dart';
import 'yolo_postprocessor.dart';

/// The one active drowning detector. Switching the camera angle replaces its
/// model; two drowning detectors are never loaded at the same time. The optional
/// person safety net runs beside it in an isolate of its own.
class DetectorService {
  DetectorService._(this._worker, this._angle, this._backend, this._gpu)
    : _loaded = _angle;

  /// Whether the GPU delegate is wanted for the drowning detector.
  bool _gpu;

  /// The backend the drowning detector really runs on.
  Backend _backend;
  Backend get backend => _backend;

  /// Frames seen by [detect], for scheduling the person net.
  int _frames = 0;

  final InferenceWorker _worker;

  /// The model that requests sent from now on will run on.
  CameraAngle _angle;
  CameraAngle get angle => _angle;

  /// The model that loaded successfully, or null after a failed switch.
  CameraAngle? _loaded;

  /// Serializes switches.
  Future<void> _switching = Future.value();

  /// The person safety net, or null while it is off.
  InferenceWorker? _person;
  Future<void> _togglingPerson = Future.value();
  bool _disposed = false;

  static Future<DetectorService> load(
    CameraAngle angle, {
    bool gpu = false,
  }) async {
    final path = await modelFile(angle.asset);
    final worker = await InferenceWorker.spawn('detector');
    final Backend backend;
    try {
      backend = await worker.load(path, 4 + angle.classes, gpu: gpu);
    } catch (_) {
      worker.dispose();
      rethrow;
    }
    return DetectorService._(worker, angle, backend, gpu);
  }

  /// Reloads the drowning detector with or without the GPU delegate.
  Future<void> setGpu(bool gpu) {
    final result = _switching.then((_) async {
      if (gpu == _gpu) return;
      _gpu = gpu;
      final angle = _angle;
      final path = await modelFile(angle.asset);
      _loaded = null;
      _backend = await _worker.load(path, 4 + angle.classes, gpu: gpu);
      _loaded = angle;
    });
    _switching = result.catchError((Object _) {});
    return result;
  }

  /// Disposes the current interpreter and then loads the one for [angle].
  Future<void> switchTo(CameraAngle angle) {
    final result = _switching.then((_) async {
      if (angle == _loaded) return;
      final path = await modelFile(angle.asset);
      // Set together with sending the request, with no await in between, so
      // that every detection is labeled with the model that really runs it.
      _angle = angle;
      _loaded = null;
      _backend = await _worker.load(path, 4 + angle.classes, gpu: _gpu);
      _loaded = angle;
    });
    _switching = result.catchError((Object _) {});
    return result;
  }

  /// Loads or releases the person safety net.
  Future<void> setPersonNet(bool enabled) {
    final result = _togglingPerson.then((_) async {
      if (_disposed || enabled == (_person != null)) return;
      if (!enabled) {
        _person?.dispose();
        _person = null;
        return;
      }
      final path = await modelFile(kPersonModelAsset);
      final worker = await InferenceWorker.spawn('person');
      try {
        // Fewer threads: it runs beside the detector.
        await worker.load(path, 4 + kPersonClasses, threads: kSecondaryThreads);
      } catch (_) {
        worker.dispose();
        rethrow;
      }
      if (_disposed) {
        worker.dispose();
      } else {
        _person = worker;
      }
    });
    _togglingPerson = result.catchError((Object _) {});
    return result;
  }

  /// A failing safety net must not stop the primary detector, so this returns
  /// null instead, which [DetectionResult.personNet] reports.
  Future<
    Inference<
      ({List<Detection> detections, int candidates, Int32List histogram})
    >?
  >
  _findPersons(InferenceWorker worker, Frame frame, Rect? roi) async {
    try {
      return await worker.run(frame, roi, _decodePersons);
    } catch (error) {
      debugPrint('Person safety net failed: $error');
      return null;
    }
  }

  /// Runs detection on one frame, or on its [roi] only (normalized). Boxes are
  /// always relative to the whole frame. [isUsable] says which primary boxes
  /// are good enough (to start a track) to make a person box redundant.
  ///
  /// The person safety net runs on every [personEvery]-th frame (1: every
  /// frame); the drowning detector always runs. With [addMissedPersons], people
  /// only the net found join the detections. On frames it would skip, it
  /// looks at each region of [lookCloser] instead ([DetectionResult.closerLooks]).
  ///
  /// With [closeUp], the drowning detector looks at that region as well.
  Future<DetectionResult> detect(
    Frame frame, {
    required bool Function(Detection) isUsable,
    double confidenceThreshold = kMinConfidence,
    Rect? roi,
    int personEvery = 1,
    bool addMissedPersons = true,
    List<Rect> lookCloser = const [],
    Rect? closeUp,
  }) async {
    final angle = _angle;
    final width = frame.uprightWidth;
    final height = frame.uprightHeight;
    final total = Stopwatch()..start();
    final person = _person;
    final personDue = _frames++ % (personEvery < 1 ? 1 : personEvery) == 0;
    final pending = person == null || !personDue
        ? null
        : _findPersons(person, frame, roi);
    final looks = [
      if (person != null && (!personDue || personEvery <= 1))
        for (final region in lookCloser) _findPersons(person, frame, region),
    ];
    // Sent together, so that a model switch cannot come between them.
    final wide = _worker.run(frame, roi, _decode);
    final close = closeUp == null ? null : _worker.run(frame, closeUp, _decode);
    close?.ignore();
    final run = await wide;
    final closeRun = await close;
    final personRun = await pending;
    final closer = await Future.wait(looks);
    final persons = personRun?.value;
    final merging = Stopwatch()..start();
    final primary = closeRun == null
        ? run.value.detections
        : mergeCloseUps(
            run.value.detections,
            closeRun.value.detections,
            closeUp!,
            isSame: isSamePerson,
          );
    final detections = persons == null || !addMissedPersons
        ? primary
        : mergePersons(primary, persons.detections, isUsable: isUsable);
    merging.stop();
    // Skipped on purpose, as opposed to switched off or failed.
    final skipped = person != null && !personDue;
    return DetectionResult(
      detections: [
        for (final d in detections)
          if (d.confidence >= confidenceThreshold) d,
      ],
      personNet: persons != null || skipped,
      personSkipped: skipped,
      persons: persons?.detections,
      closerLooks: [for (final look in closer) ...?look?.value.detections],
      closeUp: closeUp,
      angle: angle,
      imageWidth: width,
      imageHeight: height,
      topScore: run.value.topScore,
      inferenceTime:
          run.inferenceTime + (closeRun?.inferenceTime ?? Duration.zero),
      totalTime: total.elapsed,
      preprocessTime: run.preprocessTime,
      decodeTime: run.decodeTime + merging.elapsed,
      personTime: personRun?.totalTime,
      personInferenceTime: personRun?.inferenceTime,
      backend: run.backend.label,
      zoom: run.zoom,
      inputShape: run.inputShape,
      outputShape: run.outputShape,
      rawCount: run.value.candidates,
      nmsCount: run.value.detections.length,
      personRawCount: persons?.candidates,
      personNmsCount: persons?.detections.length,
      scoreHistogram: run.value.histogram,
      personScoreHistogram: persons?.histogram,
    );
  }

  void dispose() {
    _disposed = true;
    _person?.dispose();
    _person = null;
    _worker.dispose();
  }
}

({
  List<Detection> detections,
  double topScore,
  int candidates,
  Int32List histogram,
})
_decode(ModelOutput output) => decodeYolo(
  output: output.values,
  classes: output.channels - 4,
  anchors: output.anchors,
  letterbox: output.letterbox,
);

({List<Detection> detections, int candidates, Int32List histogram})
_decodePersons(ModelOutput output) => decodePersons(
  output: output.values,
  anchors: output.anchors,
  letterbox: output.letterbox,
);
