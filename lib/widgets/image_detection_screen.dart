import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../services/detection.dart';
import '../services/detector_service.dart';
import '../services/guardian_settings.dart';
import '../services/human_gate.dart';
import '../services/image_preprocessor.dart';
import '../services/water_scene.dart';
import 'detection_overlay.dart';

/// Longest side kept when decoding, to bound memory use on very large photos.
const int _maxDecodedSide = 4096;

/// Runs the detector on one still image and shows the result.
class ImageDetectionScreen extends StatefulWidget {
  const ImageDetectionScreen({
    super.key,
    required this.detector,
    required this.bytes,
    required this.settings,
  });

  /// Supplies the per-class confidence thresholds.
  final GuardianSettings settings;

  final DetectorService detector;

  /// Encoded image file contents.
  final Uint8List bytes;

  @override
  State<ImageDetectionScreen> createState() => _ImageDetectionScreenState();
}

class _ImageDetectionScreenState extends State<ImageDetectionScreen> {
  ui.Image? _image;
  DetectionResult? _result;

  /// The people among its detections, as on the live monitor.
  List<Detection> _people = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      final image = await _decode(widget.bytes);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);

      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) throw StateError('Could not read the image pixels.');
      final frame = RgbaFrame(
        bytes: pixels.buffer.asUint8List(
          pixels.offsetInBytes,
          pixels.lengthInBytes,
        ),
        width: image.width,
        height: image.height,
      );
      final settings = widget.settings;
      final result = await widget.detector.detect(
        frame,
        // A still image is not tracked: only class-threshold boxes count.
        isUsable: widget.settings.isStrong,
      );
      final gate = HumanGate()..see(result.persons, 0);
      final people = onePerPerson(
        gate.apply(
          result.detections,
          water: settings.waterGate ? WaterMap.of(frame) : null,
        ),
        isTrackable: settings.isTrackable,
      ).where(settings.isStrong).toList();
      if (!mounted) return;
      setState(() {
        _result = result;
        _people = people;
      });
    } catch (error) {
      debugPrint('Could not analyze the picture: $error');
      if (mounted) setState(() => _error = '$error');
    }
  }

  /// Decodes with the platform codec, which applies the EXIF orientation.
  static Future<ui.Image> _decode(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        if (width <= _maxDecodedSide && height <= _maxDecodedSide) {
          return const ui.TargetImageSize();
        }
        return width >= height
            ? const ui.TargetImageSize(width: _maxDecodedSide)
            : const ui.TargetImageSize(height: _maxDecodedSide);
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Image detection', 'تحليل صورة'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: image == null
                  ? Center(
                      child: _error == null
                          ? const CircularProgressIndicator()
                          : const Icon(Icons.broken_image, size: 48),
                    )
                  : InteractiveViewer(
                      maxScale: 8,
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: image.width / image.height,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              RawImage(image: image, fit: BoxFit.fill),
                              DetectionOverlay(detections: _people),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: _Summary(result: _result, shown: _people, error: _error),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text version of the result, for checking the model's numbers.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.result,
    required this.shown,
    required this.error,
  });

  final DetectionResult? result;
  final List<Detection> shown;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final result = this.result;
    final List<Widget> lines;
    if (error != null) {
      lines = [
        Text(
          context.tr(
            'This picture could not be analyzed. Try another one.',
            'تعذّر تحليل هذه الصورة. جرّب صورة أخرى.',
          ),
        ),
      ];
    } else if (result == null) {
      lines = [Text(context.tr('Running detection…', 'جارٍ الكشف…'))];
    } else {
      lines = [
        Text(
          '${result.imageWidth}×${result.imageHeight} · '
          'inference ${result.inferenceTime.inMilliseconds} ms · '
          'pipeline ${result.totalTime.inMilliseconds} ms',
        ),
        if (shown.isEmpty)
          Text(
            context.tr(
              'No people above the confidence thresholds '
                  '(highest primary score '
                  '${(result.topScore * 100).toStringAsFixed(1)}%).',
              'لا يوجد أشخاص فوق حد الثقة (أعلى نتيجة ${(result.topScore * 100).toStringAsFixed(1)}%).',
            ),
          ),
        for (final d in shown)
          Text(
            '${d.label}  '
            '${(d.confidence * 100).toStringAsFixed(1)}%  '
            'box [${_pixels(d, result)}]',
            style: TextStyle(color: stateColor(d.state)),
          ),
      ];
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(12),
      children: lines,
    );
  }

  /// `x1, y1, x2, y2` in image pixels, comparable with Ultralytics `xyxy`.
  static String _pixels(Detection d, DetectionResult result) => [
    d.box.left * result.imageWidth,
    d.box.top * result.imageHeight,
    d.box.right * result.imageWidth,
    d.box.bottom * result.imageHeight,
  ].map((v) => v.round()).join(', ');
}
