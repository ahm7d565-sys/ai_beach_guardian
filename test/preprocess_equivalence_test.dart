import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/letterbox.dart';
import 'package:flutter_test/flutter_test.dart';

/// The per-pixel YUV conversion as it was before the lookup tables, kept as
/// the reference: the optimized one must give the very same floats.
void _reference(Yuv420Frame frame, Letterbox box, Float32List input) {
  double unit(double v) => v <= 0 ? 0 : (v >= 255 ? 1 : v / 255);
  List<double> positions(int destination, int source, int offset) => [
    for (var i = 0; i < destination; i++)
      offset +
          ((i + 0.5) * (source / destination) - 0.5).clamp(0.0, source - 1.0),
  ];
  final xs = positions(box.width, box.sourceWidth, box.offsetX);
  final ys = positions(box.height, box.sourceHeight, box.offsetY);
  final maxX = frame.width - 1;
  final maxY = frame.height - 1;
  final channel = box.inputWidth * box.inputHeight;
  for (var row = 0; row < box.height; row++) {
    final uy = ys[row];
    var out = (box.top + row) * box.inputWidth + box.left;
    for (var col = 0; col < box.width; col++, out++) {
      final ux = xs[col];
      final (sx, sy) = switch (frame.rotation) {
        90 => (uy, maxY - ux),
        180 => (maxX - ux, maxY - uy),
        270 => (maxX - uy, ux),
        _ => (ux, uy),
      };
      final x0 = sx.floor();
      final y0 = sy.floor();
      final x1 = x0 < maxX ? x0 + 1 : x0;
      final y1 = y0 < maxY ? y0 + 1 : y0;
      final wx = sx - x0;
      final wy = sy - y0;
      final r0 = y0 * frame.yRowStride;
      final r1 = y1 * frame.yRowStride;
      final upper =
          frame.y[r0 + x0] + (frame.y[r0 + x1] - frame.y[r0 + x0]) * wx;
      final lower =
          frame.y[r1 + x0] + (frame.y[r1 + x1] - frame.y[r1 + x0]) * wx;
      final luma = upper + (lower - upper) * wy;
      final uv =
          (sy.round() >> 1) * frame.uvRowStride +
          (sx.round() >> 1) * frame.uvPixelStride;
      final cb = frame.u[uv] - 128;
      final cr = frame.v[uv] - 128;
      input[out] = unit(luma + 1.402 * cr);
      input[channel + out] = unit(luma - 0.344136 * cb - 0.714136 * cr);
      input[2 * channel + out] = unit(luma + 1.772 * cb);
    }
  }
}

void main() {
  test('table-driven YUV preprocessing matches the per-pixel version', () {
    final random = math.Random(7);
    // A 64x48 sensor frame with padded rows and interleaved chroma (NV21-like).
    const width = 64;
    const height = 48;
    const yStride = 72;
    const uvStride = 72;
    Uint8List noise(int length) => Uint8List.fromList([
      for (var i = 0; i < length; i++) random.nextInt(256),
    ]);
    final y = noise(yStride * height);
    final u = noise(uvStride * height ~/ 2);
    final v = noise(uvStride * height ~/ 2);

    for (final rotation in [0, 90, 180, 270]) {
      for (final roi in [null, const Rect.fromLTRB(0.2, 0.1, 0.85, 0.7)]) {
        final frame = Yuv420Frame(
          y: y,
          u: u,
          v: v,
          width: width,
          height: height,
          yRowStride: yStride,
          uvRowStride: uvStride,
          uvPixelStride: 2,
          rotation: rotation,
        );
        final fast = Float32List(3 * 40 * 40);
        final box = preprocess(frame, fast, 40, 40, roi: roi);
        final slow = Float32List(3 * 40 * 40)
          ..fillRange(0, 3 * 40 * 40, 114 / 255);
        _reference(frame, box, slow);
        expect(fast, slow, reason: 'rotation $rotation, roi $roi');
      }
    }
  });
}
