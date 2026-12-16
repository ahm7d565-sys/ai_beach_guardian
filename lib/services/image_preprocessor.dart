import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'letterbox.dart';

/// A source image waiting to be turned into a model input.
sealed class Frame {
  const Frame();

  /// Size after any rotation has been applied.
  int get uprightWidth;
  int get uprightHeight;
}

/// Tightly packed RGBA pixels, already upright (gallery images).
class RgbaFrame extends Frame {
  const RgbaFrame({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;

  @override
  int get uprightWidth => width;

  @override
  int get uprightHeight => height;
}

/// An Android YUV_420_888 camera frame, still in sensor orientation.
class Yuv420Frame extends Frame {
  const Yuv420Frame({
    required this.y,
    required this.u,
    required this.v,
    required this.width,
    required this.height,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotation,
  }) : assert(
         rotation == 0 || rotation == 90 || rotation == 180 || rotation == 270,
       );

  final Uint8List y;
  final Uint8List u;
  final Uint8List v;
  final int width;
  final int height;
  final int yRowStride;
  final int uvRowStride;
  final int uvPixelStride;

  /// Clockwise degrees needed to make the frame upright.
  final int rotation;

  bool get _swapsAxes => rotation == 90 || rotation == 270;

  @override
  int get uprightWidth => _swapsAxes ? height : width;

  @override
  int get uprightHeight => _swapsAxes ? width : height;
}

const double _padValue = 114 / 255;

/// Fills [input] (RGB in `[0, 1]`, NCHW or, with [channelsFirst] false, NHWC)
/// from [frame] using a bilinear letterbox resize. With [roi], normalized to the
/// upright frame, only that region is resized.
Letterbox preprocess(
  Frame frame,
  Float32List input,
  int inputWidth,
  int inputHeight, {
  Rect? roi,
  bool channelsFirst = true,
}) {
  assert(input.length == 3 * inputWidth * inputHeight);
  final width = frame.uprightWidth;
  final height = frame.uprightHeight;
  final area = roi ?? const Rect.fromLTRB(0, 0, 1, 1);
  final x = (area.left * width).floor().clamp(0, width - 1);
  final y = (area.top * height).floor().clamp(0, height - 1);
  final box = Letterbox(
    (area.right * width).ceil().clamp(x + 1, width) - x,
    (area.bottom * height).ceil().clamp(y + 1, height) - y,
    inputWidth,
    inputHeight,
    offsetX: x,
    offsetY: y,
    fullWidth: width,
    fullHeight: height,
  );
  input.fillRange(0, input.length, _padValue);
  // Distance between the channels of one pixel, and between two pixels.
  final channel = channelsFirst ? inputWidth * inputHeight : 1;
  final pixel = channelsFirst ? 1 : 3;
  switch (frame) {
    case RgbaFrame():
      _fillFromRgba(frame, box, input, channel, pixel);
    case Yuv420Frame():
      _fillFromYuv(frame, box, input, channel, pixel);
  }
  return box;
}

/// Source pixel pair and blend weight for every destination column or row.
class _Axis {
  /// Covers the [source] pixels starting at [offset].
  _Axis(int destination, int source, int offset)
    : low = Int32List(destination),
      high = Int32List(destination),
      weight = Float64List(destination),
      position = Float64List(destination) {
    final ratio = source / destination;
    for (var i = 0; i < destination; i++) {
      final p = offset + ((i + 0.5) * ratio - 0.5).clamp(0.0, source - 1.0);
      final l = p.floor();
      position[i] = p;
      low[i] = l;
      high[i] = math.min(l + 1, offset + source - 1);
      weight[i] = p - l;
    }
  }

  final Int32List low;
  final Int32List high;
  final Float64List weight;
  final Float64List position;
}

void _fillFromRgba(
  RgbaFrame frame,
  Letterbox box,
  Float32List input,
  int channel,
  int pixel,
) {
  final xs = _Axis(box.width, box.sourceWidth, box.offsetX);
  final ys = _Axis(box.height, box.sourceHeight, box.offsetY);
  final src = frame.bytes;
  final stride = frame.width * 4;

  for (var row = 0; row < box.height; row++) {
    final top = ys.low[row] * stride;
    final bottom = ys.high[row] * stride;
    final wy = ys.weight[row];
    var out = (box.top + row) * box.inputWidth + box.left;
    for (var col = 0; col < box.width; col++, out++) {
      final left = xs.low[col] * 4;
      final right = xs.high[col] * 4;
      final wx = xs.weight[col];
      for (var c = 0; c < 3; c++) {
        final a = src[top + left + c];
        final b = src[top + right + c];
        final d = src[bottom + left + c];
        final e = src[bottom + right + c];
        final upper = a + (b - a) * wx;
        final lower = d + (e - d) * wx;
        input[c * channel + out * pixel] = (upper + (lower - upper) * wy) / 255;
      }
    }
  }
}

/// Sensor-axis lookups for one output axis: the two neighbouring source
/// samples, the blend weight between them, and the chroma offset.
class _SensorAxis {
  _SensorAxis(Float64List coordinates, int max, int stride, int chromaStride)
    : low = Int32List(coordinates.length),
      high = Int32List(coordinates.length),
      weight = Float64List(coordinates.length),
      chroma = Int32List(coordinates.length) {
    for (var i = 0; i < coordinates.length; i++) {
      final c = coordinates[i];
      final c0 = c.floor();
      low[i] = c0 * stride;
      high[i] = (c0 < max ? c0 + 1 : c0) * stride;
      weight[i] = c - c0;
      chroma[i] = (c.round() >> 1) * chromaStride;
    }
  }

  /// Source offsets (index times stride) of the lower and upper sample.
  final Int32List low;
  final Int32List high;
  final Float64List weight;
  final Int32List chroma;
}

/// YUV to RGB, rotation, crop and bilinear letterbox in one pass. Every
/// per-pixel coordinate (rotation, floor, round) is looked up from tables
/// built once per frame for the output rows and columns.
void _fillFromYuv(
  Yuv420Frame frame,
  Letterbox box,
  Float32List input,
  int channel,
  int pixel,
) {
  final xs = _Axis(box.width, box.sourceWidth, box.offsetX);
  final ys = _Axis(box.height, box.sourceHeight, box.offsetY);
  final maxX = frame.width - 1;
  final maxY = frame.height - 1;
  final rotation = frame.rotation;
  // With 90 and 270, output rows run along the sensor's x axis.
  final swapped = rotation == 90 || rotation == 270;

  Float64List map(Float64List upright, double Function(double) f) {
    final out = Float64List(upright.length);
    for (var i = 0; i < upright.length; i++) {
      out[i] = f(upright[i]);
    }
    return out;
  }

  // Upright coordinates back to sensor coordinates.
  final Float64List sensorX;
  final Float64List sensorY;
  switch (rotation) {
    case 90:
      sensorX = ys.position;
      sensorY = map(xs.position, (u) => maxY - u);
    case 180:
      sensorX = map(xs.position, (u) => maxX - u);
      sensorY = map(ys.position, (u) => maxY - u);
    case 270:
      sensorX = map(ys.position, (u) => maxX - u);
      sensorY = xs.position;
    default:
      sensorX = xs.position;
      sensorY = ys.position;
  }
  // Bilinear luma, nearest chroma.
  final sx = _SensorAxis(sensorX, maxX, 1, frame.uvPixelStride);
  final sy = _SensorAxis(sensorY, maxY, frame.yRowStride, frame.uvRowStride);
  final rowAxis = swapped ? sx : sy;
  final colAxis = swapped ? sy : sx;
  final lumaPlane = frame.y;
  final uPlane = frame.u;
  final vPlane = frame.v;

  for (var row = 0; row < box.height; row++) {
    final rowLow = rowAxis.low[row];
    final rowHigh = rowAxis.high[row];
    final rowWeight = rowAxis.weight[row];
    final rowChroma = rowAxis.chroma[row];
    var out = (box.top + row) * box.inputWidth + box.left;
    for (var col = 0; col < box.width; col++, out++) {
      final colLow = colAxis.low[col];
      final colHigh = colAxis.high[col];
      final colWeight = colAxis.weight[col];
      // Offsets of the four samples: y rows plus x columns.
      final int x0, x1, r0, r1;
      final double wx, wy;
      if (swapped) {
        x0 = rowLow;
        x1 = rowHigh;
        wx = rowWeight;
        r0 = colLow;
        r1 = colHigh;
        wy = colWeight;
      } else {
        x0 = colLow;
        x1 = colHigh;
        wx = colWeight;
        r0 = rowLow;
        r1 = rowHigh;
        wy = rowWeight;
      }
      final upper =
          lumaPlane[r0 + x0] + (lumaPlane[r0 + x1] - lumaPlane[r0 + x0]) * wx;
      final lower =
          lumaPlane[r1 + x0] + (lumaPlane[r1 + x1] - lumaPlane[r1 + x0]) * wx;
      final luma = upper + (lower - upper) * wy;

      final uv = rowChroma + colAxis.chroma[col];
      final cb = uPlane[uv] - 128;
      final cr = vPlane[uv] - 128;

      // Full-range BT.601, as produced by Android cameras.
      final at = out * pixel;
      input[at] = _unit(luma + 1.402 * cr);
      input[channel + at] = _unit(luma - 0.344136 * cb - 0.714136 * cr);
      input[2 * channel + at] = _unit(luma + 1.772 * cb);
    }
  }
}

double _unit(double value) {
  if (value <= 0) return 0;
  if (value >= 255) return 1;
  return value / 255;
}
