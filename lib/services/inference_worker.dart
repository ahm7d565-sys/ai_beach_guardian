import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

import 'image_preprocessor.dart';
import 'letterbox.dart';
import 'yolo_postprocessor.dart';

/// Threads for the drowning detector. Secondary models (person net, pose)
/// get [kSecondaryThreads], so that running beside it does not oversubscribe
/// a phone's few fast cores.
const int kPrimaryThreads = 4;
const int kSecondaryThreads = 2;

/// Which TFLite backend a model ended up on.
enum Backend {
  gpu('GPU'),
  xnnpack('XNNPACK'),
  cpu('CPU');

  const Backend(this.label);
  final String label;
}

final Map<String, Future<String>> _modelFiles = {};

/// Copies a model asset to a file, once per app run.
///
/// Models are loaded from files on purpose: `Interpreter.fromBuffer` in
/// tflite_flutter 0.12.1 never frees its native copy of the model, which would
/// leak the whole model on every switch.
Future<String> modelFile(String asset) =>
    _modelFiles[asset] ??= _copyModel(asset).onError((Object e, StackTrace s) {
      _modelFiles.remove(asset);
      Error.throwWithStackTrace(e, s);
    });

Future<String> _copyModel(String asset) async {
  final data = await rootBundle.load(asset);
  final file = File('${Directory.systemTemp.path}/${asset.split('/').last}');
  await file.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    flush: true,
  );
  return file.path;
}

/// Size and layout of an image input tensor.
typedef InputLayout = ({int width, int height, bool channelsFirst});

/// Accepts `[1, 3, H, W]` (NCHW) and `[1, H, W, 3]` (NHWC).
InputLayout inputLayout(List<int> shape) {
  if (shape.length == 4 && shape[0] == 1) {
    if (shape[1] == 3) {
      return (width: shape[3], height: shape[2], channelsFirst: true);
    }
    if (shape[3] == 3) {
      return (width: shape[2], height: shape[1], channelsFirst: false);
    }
  }
  throw StateError(
    'Unexpected input tensor $shape: expected [1, 3, H, W] or [1, H, W, 3].',
  );
}

/// The output of one inference, handed to a decoder inside the worker.
class ModelOutput {
  const ModelOutput({
    required this.values,
    required this.channels,
    required this.anchors,
    required this.letterbox,
  });

  /// `[channels, anchors]`, row-major.
  final Float32List values;
  final int channels;
  final int anchors;
  final Letterbox letterbox;
}

/// A decoded result with its timings: [preprocessTime] (letterbox into the
/// input tensor), [inferenceTime] (the interpreter), [decodeTime] (decoding
/// and NMS) and [totalTime] (all three, inside the worker).
typedef Inference<T> = ({
  T value,
  Duration inferenceTime,
  Duration totalTime,
  Duration preprocessTime,
  Duration decodeTime,
  double zoom,
  List<int> inputShape,
  List<int> outputShape,
  Backend backend,
});

/// Must be a top-level function, so that it can be sent to the worker.
typedef Decoder<T> = T Function(ModelOutput output);

sealed class _Request {
  const _Request(this.id);
  final int id;
}

class _Load extends _Request {
  const _Load(super.id, this.path, this.channels, this.threads, this.gpu);
  final String path;
  final int channels;
  final int threads;
  final bool gpu;
}

class _Run extends _Request {
  const _Run(super.id, this.frame, this.roi, this.decode);
  final Frame frame;
  final Rect? roi;
  final Decoder<Object?> decode;
}

/// Runs one model at a time in a long-lived background isolate, so that neither
/// preprocessing nor inference ever blocks the UI thread. Requests are
/// processed in order.
class InferenceWorker {
  InferenceWorker._(this._port);

  final ReceivePort _port;
  late final SendPort _worker;
  final Map<int, Completer<Object?>> _pending = {};
  int _nextId = 0;
  bool _closed = false;

  static Future<InferenceWorker> spawn(String debugName) async {
    final port = ReceivePort();
    final worker = InferenceWorker._(port);
    final ready = Completer<SendPort>();
    port.listen((message) => worker._onMessage(message, ready));
    try {
      await Isolate.spawn(
        _workerMain,
        port.sendPort,
        onError: port.sendPort,
        onExit: port.sendPort,
        debugName: debugName,
      );
      worker._worker = await ready.future;
    } catch (_) {
      port.close();
      rethrow;
    }
    return worker;
  }

  /// Closes the current model, if any, and then loads the one at [path], whose
  /// output has [channels] values per anchor, and returns the backend it runs
  /// on. With [gpu], the GPU delegate is tried first; XNNPACK and then the
  /// plain CPU kernels are the fallbacks. Throws if it cannot be loaded.
  Future<Backend> load(
    String path,
    int channels, {
    int threads = kPrimaryThreads,
    bool gpu = false,
  }) async =>
      (await _send((id) => _Load(id, path, channels, threads, gpu)))!
          as Backend;

  /// Runs the loaded model on [frame], or on its [roi] only (normalized).
  Future<Inference<T>> run<T>(Frame frame, Rect? roi, Decoder<T> decode) async {
    final reply = await _send((id) => _Run(id, frame, roi, decode));
    final (
      value,
      (preprocessTime, inferenceTime, decodeTime, totalTime),
      zoom,
      inputShape,
      outputShape,
      backend,
    ) = reply! as _RunReply;
    return (
      value: value as T,
      inferenceTime: inferenceTime,
      totalTime: totalTime,
      preprocessTime: preprocessTime,
      decodeTime: decodeTime,
      zoom: zoom,
      inputShape: inputShape,
      outputShape: outputShape,
      backend: backend,
    );
  }

  Future<Object?> _send(_Request Function(int id) request) {
    if (_closed) {
      return Future.error(StateError('The model is not running.'));
    }
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _worker.send(request(id));
    return completer.future;
  }

  /// Releases the interpreter and ends the isolate. The isolate is asked to do
  /// it rather than killed, which would leak the native memory.
  void dispose() {
    if (_closed) return;
    _closed = true;
    _failAll(StateError('The model was closed.'));
    _worker.send(null);
    _port.close();
  }

  void _onMessage(Object? message, Completer<SendPort> ready) {
    switch (message) {
      case SendPort worker:
        ready.complete(worker);
      case (int id, Object? value, null):
        _pending.remove(id)?.complete(value);
      case (int id, null, String error):
        _pending.remove(id)?.completeError(StateError(error));
      default:
        // An uncaught error (`[error, stack]`) or the exit notice (null).
        final error = StateError(
          message is List
              ? 'Inference failed: ${message.first}'
              : 'Inference stopped unexpectedly.',
        );
        _closed = true;
        if (!ready.isCompleted) ready.completeError(error);
        _failAll(error);
    }
  }

  void _failAll(Object error) {
    for (final completer in _pending.values) {
      completer.completeError(error);
    }
    _pending.clear();
  }
}

/// Value, (preprocess, inference, decode, total), zoom, shapes, backend.
typedef _RunReply = (
  Object?,
  (Duration, Duration, Duration, Duration),
  double,
  List<int>,
  List<int>,
  Backend,
);

class _LoadedModel {
  _LoadedModel._(
    this._interpreter,
    this._delegate,
    this.backend,
    this.channels,
    this.layout,
    this.inputShape,
    this.outputShape,
  ) : input = Float32List(3 * layout.width * layout.height);

  /// Tries the backends in order of speed: GPU (only when asked), XNNPACK, and
  /// the plain CPU kernels, so that a phone without one still runs.
  factory _LoadedModel(_Load request) {
    final errors = <String>[];
    for (final backend in [
      if (request.gpu) Backend.gpu,
      Backend.xnnpack,
      Backend.cpu,
    ]) {
      try {
        return _LoadedModel._create(request, backend);
      } catch (error) {
        errors.add('${backend.label}: $error');
      }
    }
    throw StateError('Could not load ${request.path}: ${errors.join('; ')}');
  }

  factory _LoadedModel._create(_Load request, Backend backend) {
    final Delegate? delegate = switch (backend) {
      Backend.gpu => GpuDelegateV2(),
      // The C API does not enable XNNPACK by itself. Do not pass
      // XNNPackDelegateOptions: tflite_flutter 0.12.1 declares an outdated
      // native struct, and interpreter creation segfaults.
      Backend.xnnpack => XNNPackDelegate(),
      Backend.cpu => null,
    };
    final options = InterpreterOptions()..threads = request.threads;
    if (delegate != null) options.addDelegate(delegate);
    final channels = request.channels;
    Interpreter? interpreter;
    try {
      interpreter = Interpreter.fromFile(File(request.path), options: options);
      final input = interpreter.getInputTensor(0);
      final output = interpreter.getOutputTensor(0);
      if (input.type != TensorType.float32 ||
          output.type != TensorType.float32) {
        throw StateError('Only float32 models are supported.');
      }
      // Fails now rather than on the first frame if the output does not fit.
      final shape = output.shape;
      if (shape.length != 3 || (shape[1] != channels && shape[2] != channels)) {
        throw StateError(
          'Unexpected output tensor $shape for $channels channels.',
        );
      }
      return _LoadedModel._(
        interpreter,
        delegate,
        backend,
        channels,
        inputLayout(input.shape),
        List.unmodifiable(input.shape),
        List.unmodifiable(shape),
      );
    } catch (_) {
      interpreter?.close();
      delegate?.delete();
      rethrow;
    } finally {
      options.delete();
    }
  }

  final Interpreter _interpreter;
  final Delegate? _delegate;
  final Backend backend;
  final int channels;
  final InputLayout layout;
  final Float32List input;

  /// As read from the interpreter, for the debug log.
  final List<int> inputShape;
  final List<int> outputShape;

  _RunReply run(_Run request) {
    final total = Stopwatch()..start();
    final letterbox = preprocess(
      request.frame,
      input,
      layout.width,
      layout.height,
      roi: request.roi,
      channelsFirst: layout.channelsFirst,
    );
    final preprocessTime = total.elapsed;

    final inference = Stopwatch()..start();
    _interpreter.getInputTensor(0).data = input.buffer.asUint8List();
    _interpreter.invoke();
    final tensor = _interpreter.getOutputTensor(0);
    // Copy out of native memory before the next run overwrites it.
    final raw = Uint8List.fromList(tensor.data).buffer.asFloat32List();
    inference.stop();

    final decode = Stopwatch()..start();
    final arranged = toChannelsFirst(raw, tensor.shape, channels);
    final value = request.decode(
      ModelOutput(
        values: arranged.values,
        channels: channels,
        anchors: arranged.anchors,
        letterbox: letterbox,
      ),
    );
    return (
      value,
      (preprocessTime, inference.elapsed, decode.elapsed, total.elapsed),
      letterbox.zoom,
      inputShape,
      outputShape,
      backend,
    );
  }

  /// The interpreter goes first: it still refers to the delegate.
  void close() {
    _interpreter.close();
    _delegate?.delete();
  }
}

void _workerMain(SendPort host) {
  _LoadedModel? model;
  _Load? loadRequest;
  final requests = ReceivePort();
  requests.listen((message) {
    if (message == null) {
      model?.close();
      model = null;
      requests.close();
      return;
    }
    final request = message as _Request;
    try {
      switch (request) {
        case _Load():
          // Never two models in memory at once.
          model?.close();
          model = null;
          final loaded = _LoadedModel(request);
          model = loaded;
          loadRequest = request;
          host.send((request.id, loaded.backend, null));
        case _Run():
          final loaded = model;
          if (loaded == null) throw StateError('No model is loaded.');
          try {
            host.send((request.id, loaded.run(request), null));
          } catch (_) {
            // A GPU delegate that loaded but cannot run (some drivers) falls
            // back to the CPU once, instead of failing every frame.
            final load = loadRequest;
            if (loaded.backend != Backend.gpu || load == null) rethrow;
            loaded.close();
            model = null;
            final fallback = _LoadedModel(
              _Load(load.id, load.path, load.channels, load.threads, false),
            );
            model = fallback;
            host.send((request.id, fallback.run(request), null));
          }
      }
    } catch (error) {
      host.send((request.id, null, '$error'));
    }
  });
  host.send(requests.sendPort);
}
