import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../services/image_preprocessor.dart';

/// Longest side of a saved incident picture.
const int kThumbnailSide = 320;

/// A small upright RGBA copy of [frame].
///
/// Reuses the detector's preprocessing (which only reads the frame), so camera
/// frames are converted and rotated exactly as the model saw them.
({Uint8List rgba, int width, int height}) thumbnailPixels(
  Frame frame, {
  int side = kThumbnailSide,
}) {
  final scale = side / math.max(frame.uprightWidth, frame.uprightHeight);
  final width = math.max(1, (frame.uprightWidth * scale).round());
  final height = math.max(1, (frame.uprightHeight * scale).round());
  final rgb = Float32List(3 * width * height);
  preprocess(frame, rgb, width, height, channelsFirst: false);

  final rgba = Uint8List(4 * width * height);
  for (var i = 0; i < width * height; i++) {
    rgba[4 * i] = (rgb[3 * i] * 255).round();
    rgba[4 * i + 1] = (rgb[3 * i + 1] * 255).round();
    rgba[4 * i + 2] = (rgb[3 * i + 2] * 255).round();
    rgba[4 * i + 3] = 255;
  }
  return (rgba: rgba, width: width, height: height);
}

/// [thumbnailPixels] as PNG. The frame is read before this returns, the
/// encoding finishes later.
Future<Uint8List?> encodeThumbnail(Frame frame) {
  final pixels = thumbnailPixels(frame);
  final decoded = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels.rgba,
    pixels.width,
    pixels.height,
    ui.PixelFormat.rgba8888,
    decoded.complete,
  );
  return decoded.future.then((image) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
}
