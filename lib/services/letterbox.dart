import 'dart:math' as math;
import 'dart:ui' show Rect;

/// Geometry of an aspect-preserving resize into the model input.
/// Rounding matches the Ultralytics `LetterBox` transform.
class Letterbox {
  /// [sourceWidth] x [sourceHeight] is the region that is resized. When it is
  /// a crop, [offsetX]/[offsetY] locate it inside the [fullWidth] x
  /// [fullHeight] image that [toSource] reports coordinates in.
  factory Letterbox(
    int sourceWidth,
    int sourceHeight,
    int inputWidth,
    int inputHeight, {
    int offsetX = 0,
    int offsetY = 0,
    int? fullWidth,
    int? fullHeight,
  }) {
    final scale = math.min(
      inputWidth / sourceWidth,
      inputHeight / sourceHeight,
    );
    final width = math.max(1, (sourceWidth * scale).round());
    final height = math.max(1, (sourceHeight * scale).round());
    return Letterbox._(
      sourceWidth: sourceWidth,
      sourceHeight: sourceHeight,
      offsetX: offsetX,
      offsetY: offsetY,
      fullWidth: fullWidth ?? sourceWidth,
      fullHeight: fullHeight ?? sourceHeight,
      inputWidth: inputWidth,
      inputHeight: inputHeight,
      scale: scale,
      width: width,
      height: height,
      left: ((inputWidth - width) / 2 - 0.1).round(),
      top: ((inputHeight - height) / 2 - 0.1).round(),
    );
  }

  const Letterbox._({
    required this.sourceWidth,
    required this.sourceHeight,
    required this.offsetX,
    required this.offsetY,
    required this.fullWidth,
    required this.fullHeight,
    required this.inputWidth,
    required this.inputHeight,
    required this.scale,
    required this.width,
    required this.height,
    required this.left,
    required this.top,
  });

  final int sourceWidth;
  final int sourceHeight;

  final int offsetX;
  final int offsetY;
  final int fullWidth;
  final int fullHeight;

  /// How many times more model pixels the region gets than it would without
  /// cropping.
  double get zoom =>
      scale / math.min(inputWidth / fullWidth, inputHeight / fullHeight);

  /// Size of the model input.
  final int inputWidth;
  final int inputHeight;

  final double scale;

  /// Size of the resized image inside the model input.
  final int width;
  final int height;

  /// Padding before the resized image.
  final int left;
  final int top;

  /// Maps a box in model-input pixels back to the full image, normalized to
  /// `[0, 1]`.
  Rect toSource(double x1, double y1, double x2, double y2) {
    double nx(double x) =>
        (offsetX + ((x - left) / scale).clamp(0.0, sourceWidth)) / fullWidth;
    double ny(double y) =>
        (offsetY + ((y - top) / scale).clamp(0.0, sourceHeight)) / fullHeight;
    return Rect.fromLTRB(nx(x1), ny(y1), nx(x2), ny(y2));
  }
}
