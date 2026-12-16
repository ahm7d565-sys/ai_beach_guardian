import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../state/thumbnail.dart';
import 'image_preprocessor.dart';

const MethodChannel _channel = MethodChannel('ai_beach_guardian/image');

/// Longest side of the picture sent for verification.
const int kAlertSide = 640;

/// [frame] as a small JPEG with [box] marked. The pixel work runs off the UI
/// isolate, the encoding in Android (see MainActivity.kt).
Future<Uint8List> encodeAlertJpeg(Frame frame, Rect? box) async {
  final picture = await Isolate.run(() => markedPixels(frame, box));
  final jpeg = await _channel.invokeMethod<Uint8List>('jpeg', {
    'bytes': picture.rgba,
    'width': picture.width,
    'height': picture.height,
  });
  if (jpeg == null) throw StateError('The picture could not be encoded.');
  return jpeg;
}

/// The upright picture with a 3 px magenta outline around [box].
({Uint8List rgba, int width, int height}) markedPixels(Frame frame, Rect? box) {
  final picture = thumbnailPixels(frame, side: kAlertSide);
  if (box == null) return picture;
  final (:rgba, :width, :height) = picture;
  // Just outside the box, so that a small swimmer is not painted over.
  final left = (box.left * width).round() - 4;
  final right = (box.right * width).round() + 4;
  final top = (box.top * height).round() - 4;
  final bottom = (box.bottom * height).round() + 4;
  for (var y = math.max(0, top); y <= math.min(height - 1, bottom); y++) {
    for (var x = math.max(0, left); x <= math.min(width - 1, right); x++) {
      if (x > left + 2 && x < right - 2 && y > top + 2 && y < bottom - 2) {
        continue;
      }
      final i = 4 * (y * width + x);
      rgba[i] = 255;
      rgba[i + 1] = 0;
      rgba[i + 2] = 255;
    }
  }
  return picture;
}
