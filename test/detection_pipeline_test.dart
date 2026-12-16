import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/inference_worker.dart';
import 'package:ai_beach_guardian/services/letterbox.dart';
import 'package:ai_beach_guardian/services/yolo_postprocessor.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 448;
const _anchors = 8;

/// Builds a `[channels, _anchors]` tensor from per-anchor columns.
Float32List _tensor(int channels, List<List<double>> columns) {
  final out = Float32List(channels * _anchors);
  for (var i = 0; i < columns.length; i++) {
    for (var c = 0; c < columns[i].length; c++) {
      out[c * _anchors + i] = columns[i][c];
    }
  }
  return out;
}

void _expectRect(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 1e-4));
  expect(actual.top, closeTo(expected.top, 1e-4));
  expect(actual.right, closeTo(expected.right, 1e-4));
  expect(actual.bottom, closeTo(expected.bottom, 1e-4));
}

void main() {
  test('letterbox centres a wide image and maps boxes back', () {
    final box = Letterbox(1280, 720, _size, _size);
    expect((box.width, box.height, box.left, box.top), (448, 252, 0, 98));
    _expectRect(
      box.toSource(0, 98, 224, 224),
      const Rect.fromLTRB(0, 0, 0.5, 0.5),
    );
  });

  test('normalized and pixel coordinates decode identically', () {
    final letterbox = Letterbox(448, 448, _size, _size);
    List<Rect> decode(double unit) => decodeYolo(
      output: _tensor(6, [
        [0.5 * unit, 0.5 * unit, 0.25 * unit, 0.5 * unit, 0.9, 0.1],
      ]),
      classes: 2,
      anchors: _anchors,
      letterbox: letterbox,
    ).detections.map((d) => d.box).toList();

    const expected = Rect.fromLTRB(0.375, 0.25, 0.625, 0.75);
    _expectRect(decode(1).single, expected);
    _expectRect(decode(448).single, expected);
  });

  test('takes the best class and suppresses across classes', () {
    final result = decodeYolo(
      output: _tensor(7, [
        [0.3, 0.3, 0.2, 0.2, 0.60, 0.10, 0.0],
        [0.31, 0.3, 0.2, 0.2, 0.0, 0.80, 0.0], // same swimmer, drowning
        [0.6, 0.6, 0.2, 0.2, 0.0, 0.0, 0.40], // out of water
        [0.8, 0.8, 0.1, 0.1, 0.11, 0.0, 0.0], // weak, still reported
        [0.1, 0.8, 0.1, 0.1, 0.09, 0.0, 0.0], // below 0.10
      ]),
      classes: 3,
      anchors: _anchors,
      letterbox: Letterbox(448, 448, _size, _size),
    );
    expect(result.detections.map((d) => d.state), [
      SwimmerState.drowning,
      SwimmerState.outOfWater,
      SwimmerState.swimming,
    ]);
    expect(result.detections.first.drowningScore, closeTo(0.8, 1e-6));
    expect(result.detections.last.drowningScore, 0);
    expect(result.topScore, closeTo(0.8, 1e-6));
  });

  test('boxes overlapping less than 0.70 are both kept', () {
    // Two equal boxes shifted by a quarter of their width: IoU 0.6.
    final result = decodeYolo(
      output: _tensor(6, [
        [0.4, 0.5, 0.2, 0.2, 0.9, 0],
        [0.45, 0.5, 0.2, 0.2, 0.0, 0.8],
      ]),
      classes: 2,
      anchors: _anchors,
      letterbox: Letterbox(448, 448, _size, _size),
    );
    expect(result.detections, hasLength(2));
  });

  test('a non-square input scales each axis by its own size', () {
    final letterbox = Letterbox(640, 320, 640, 320);
    for (final (x, y) in [(1.0, 1.0), (640.0, 320.0)]) {
      final result = decodeYolo(
        output: _tensor(6, [
          [0.5 * x, 0.5 * y, 0.5 * x, 0.5 * y, 0.9, 0],
        ]),
        classes: 2,
        anchors: _anchors,
        letterbox: letterbox,
      );
      _expectRect(
        result.detections.single.box,
        const Rect.fromLTRB(0.25, 0.25, 0.75, 0.75),
      );
    }
  });

  test('decodes pose keypoints, normalized or in pixels', () {
    for (final unit in [1.0, 320.0]) {
      final column = [
        0.5 * unit, 0.5 * unit, 0.5 * unit, 0.5 * unit, 0.9, //
        for (var k = 0; k < 17; k++) ...[0.25 * unit, 0.75 * unit, k / 17],
      ];
      final pose = decodePoses(
        output: _tensor(56, [column]),
        anchors: _anchors,
        letterbox: Letterbox(320, 320, 320, 320),
      ).single;
      expect(pose.keypoints, hasLength(17));
      expect(pose.keypoints.last.point.dx, closeTo(0.25, 1e-5));
      expect(pose.keypoints.last.point.dy, closeTo(0.75, 1e-5));
      expect(pose.keypoints.last.visibility, closeTo(16 / 17, 1e-6));
    }
  });

  test('reads either input and output layout', () {
    expect(inputLayout([1, 3, 448, 640]), (
      width: 640,
      height: 448,
      channelsFirst: true,
    ));
    expect(inputLayout([1, 448, 640, 3]), (
      width: 640,
      height: 448,
      channelsFirst: false,
    ));
    expect(() => inputLayout([1, 448, 448]), throwsStateError);

    // 2 anchors of 6 channels, stored anchor by anchor.
    final raw = Float32List.fromList([for (var i = 0; i < 12; i++) i * 1.0]);
    final arranged = toChannelsFirst(raw, [1, 2, 6], 6);
    expect(arranged.anchors, 2);
    expect(arranged.values, [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 11]);
    expect(toChannelsFirst(raw, [1, 6, 2], 6).values, same(raw));
    expect(() => toChannelsFirst(raw, [1, 4, 3], 6), throwsStateError);
  });

  test('preprocess writes RGB with grey padding in both layouts', () {
    // 4x2 image of pure orange.
    final bytes = Uint8List.fromList([
      for (var i = 0; i < 8; i++) ...[255, 51, 0, 255],
    ]);
    for (final channelsFirst in [true, false]) {
      final input = Float32List(3 * 4 * 4);
      preprocess(
        RgbaFrame(bytes: bytes, width: 4, height: 2),
        input,
        4,
        4,
        channelsFirst: channelsFirst,
      );
      for (final (channel, value) in [(0, 1.0), (1, 0.2), (2, 0.0)]) {
        for (var row = 0; row < 4; row++) {
          for (var col = 0; col < 4; col++) {
            final expected = row == 0 || row == 3 ? 114 / 255 : value;
            final at = row * 4 + col;
            expect(
              input[channelsFirst ? channel * 16 + at : at * 3 + channel],
              closeTo(expected, 1e-6),
              reason: 'channel $channel row $row col $col',
            );
          }
        }
      }
    }
  });

  test('preprocess rotates YUV frames upright', () {
    // 4x4 grey frame, padded rows, with distinct luma per pixel.
    const stride = 6;
    final y = Uint8List(stride * 4);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        y[row * stride + col] = row * 40 + col * 10;
      }
    }
    final chroma = Uint8List(8)..fillRange(0, 8, 128);

    List<int> red(int rotation) {
      final input = Float32List(3 * 4 * 4);
      preprocess(
        Yuv420Frame(
          y: y,
          u: chroma,
          v: chroma,
          width: 4,
          height: 4,
          yRowStride: stride,
          uvRowStride: 4,
          uvPixelStride: 2,
          rotation: rotation,
        ),
        input,
        4,
        4,
      );
      return [for (var i = 0; i < 16; i++) (input[i] * 255).round()];
    }

    int at(int row, int col) => row * 40 + col * 10;
    List<int> grid(int Function(int row, int col) f) => [
      for (var row = 0; row < 4; row++)
        for (var col = 0; col < 4; col++) f(row, col),
    ];

    expect(red(0), grid(at));
    expect(red(90), grid((r, c) => at(3 - c, r)));
    expect(red(180), grid((r, c) => at(3 - r, 3 - c)));
    expect(red(270), grid((r, c) => at(c, 3 - r)));
  });

  test('cropped preprocessing reads only the region and maps boxes back', () {
    // 8x8 black image with a white 4x4 block at (4, 2).
    final bytes = Uint8List(8 * 8 * 4);
    for (var y = 2; y < 6; y++) {
      for (var x = 4; x < 8; x++) {
        bytes.fillRange((y * 8 + x) * 4, (y * 8 + x) * 4 + 4, 255);
      }
    }
    final input = Float32List(3 * 4 * 4);
    final box = preprocess(
      RgbaFrame(bytes: bytes, width: 8, height: 8),
      input,
      4,
      4,
      roi: const Rect.fromLTRB(0.5, 0.25, 1, 0.75),
    );
    expect(input, everyElement(1.0));
    expect(box.zoom, closeTo(2, 1e-9));
    expect(box.toSource(0, 0, 4, 4), const Rect.fromLTRB(0.5, 0.25, 1, 0.75));
    expect(box.toSource(1, 1, 2, 2).left, closeTo(0.625, 1e-9));
  });
}
