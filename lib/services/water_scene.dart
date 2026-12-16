import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import '../config/detection_config.dart';
import 'image_preprocessor.dart';
import 'pool_zone.dart';

/// Whether an RGB color (0..1) is in the blue to green range of water.
bool isWaterColor(double r, double g, double b) {
  final high = math.max(r, math.max(g, b));
  final low = math.min(r, math.min(g, b));
  final chroma = high - low;
  if (high < WATER_VALUE_MIN || chroma < WATER_SATURATION_MIN * high) {
    return false;
  }
  final hue = high == r
      ? 60 * (((g - b) / chroma) % 6)
      : high == g
      ? 60 * ((b - r) / chroma + 2)
      : 60 * ((r - g) / chroma + 4);
  if (hue < WATER_HUE_MIN || hue > WATER_INDIGO_HUE_MAX) return false;
  return hue <= WATER_HUE_MAX || chroma >= WATER_INDIGO_SATURATION_MIN * high;
}

/// Washed-out water: a pale blue to green, or plain white glare. It counts only
/// next to real water color ([WaterMap._addGlare]), so that a white or pale
/// wall is never water.
enum _Glare { none, pale, white }

_Glare _glareOf(double r, double g, double b) {
  final high = math.max(r, math.max(g, b));
  final low = math.min(r, math.min(g, b));
  if (high < 0.6) return _Glare.none;
  if (b >= r && g >= r && high - low >= 0.05 * high) return _Glare.pale;
  return low >= 0.85 ? _Glare.white : _Glare.none;
}

/// Which parts of a frame look like water, on a coarse grid.
class WaterMap {
  WaterMap._(this.columns, this.rows, this.water, this.luma, this._saturation)
    : pool = Uint8List.fromList(water) {
    _findPool();
  }

  /// Cells along the longer side of the frame.
  static const int side = 128;

  factory WaterMap.of(Frame frame) {
    final scale = side / math.max(frame.uprightWidth, frame.uprightHeight);
    final columns = math.max(1, (frame.uprightWidth * scale).round());
    final rows = math.max(1, (frame.uprightHeight * scale).round());
    final rgb = Float32List(3 * columns * rows);
    preprocess(frame, rgb, columns, rows, channelsFirst: false);
    final cells = columns * rows;
    final water = Uint8List(cells);
    final glare = List.filled(cells, _Glare.none);
    final luma = Float32List(cells);
    final saturation = Float32List(cells);
    for (var i = 0; i < cells; i++) {
      final r = rgb[3 * i], g = rgb[3 * i + 1], b = rgb[3 * i + 2];
      if (isWaterColor(r, g, b)) {
        water[i] = 1;
      } else {
        glare[i] = _glareOf(r, g, b);
      }
      luma[i] = 0.299 * r + 0.587 * g + 0.114 * b;
      final high = math.max(r, math.max(g, b));
      saturation[i] = high <= 0
          ? 0
          : (high - math.min(r, math.min(g, b))) / high;
    }
    _addGlare(water, glare, columns, rows);
    return WaterMap._(columns, rows, water, luma, saturation);
  }

  final int columns;
  final int rows;

  /// 1 where a cell has the color of water, the sky included.
  final Uint8List water;

  /// [water] without the sky.
  final Uint8List pool;
  final Float32List luma;
  final Float32List _saturation;

  /// The area that holds the pool, normalized; null when there is none.
  Rect? poolRect;

  /// Extends the water into sun glare, a few cells at most: pale cells beside
  /// two water cells, white ones enclosed by five.
  static void _addGlare(
    Uint8List water,
    List<_Glare> glare,
    int columns,
    int rows,
  ) {
    for (var pass = 0; pass < 4; pass++) {
      final added = <int>[];
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < columns; x++) {
          final i = y * columns + x;
          if (water[i] == 1 || glare[i] == _Glare.none) continue;
          var wet = 0;
          for (
            var v = math.max(0, y - 1);
            v <= math.min(rows - 1, y + 1);
            v++
          ) {
            for (
              var u = math.max(0, x - 1);
              u <= math.min(columns - 1, x + 1);
              u++
            ) {
              wet += water[v * columns + u];
            }
          }
          if (wet >= (glare[i] == _Glare.pale ? 2 : 5)) added.add(i);
        }
      }
      if (added.isEmpty) return;
      for (final i in added) {
        water[i] = 1;
      }
    }
  }

  /// Takes the sky out of [pool] and sets [poolRect]. The sky hangs from the
  /// top edge and ends above a pool, or is paler and flatter than water.
  void _findPool() {
    final total = columns * rows;
    final label = Int32List(total);
    final parts = <_Part>[];
    for (var start = 0; start < total; start++) {
      if (water[start] == 0 || label[start] != 0) continue;
      final part = _Part();
      final id = parts.length + 1;
      final stack = [start];
      label[start] = id;
      while (stack.isNotEmpty) {
        final i = stack.removeLast();
        final x = i % columns, y = i ~/ columns;
        part.add(i, x, y, _saturation[i]);
        void visit(int next) {
          if (water[next] == 1 && label[next] == 0) {
            label[next] = id;
            stack.add(next);
          }
        }

        if (x > 0) visit(i - 1);
        if (y > 0) visit(i - columns);
        if (y + 1 < rows) visit(i + columns);
        if (x + 1 < columns) {
          if (water[i + 1] == 1) part.addStep((luma[i + 1] - luma[i]).abs());
          visit(i + 1);
        }
      }
      parts.add(part);
    }

    final large = [
      for (final p in parts)
        if (p.cells.length >= 0.02 * total) p,
    ];
    bool isSky(_Part p) =>
        p.top == 0 &&
        p.bottom < 0.65 * rows &&
        (large.any((o) => o != p && o.top >= p.bottom - 1) ||
            (p.saturation < 0.45 && p.texture < 0.03));
    Rect? area;
    for (final p in parts) {
      if (isSky(p)) {
        for (final i in p.cells) {
          pool[i] = 0;
        }
      } else if (large.contains(p)) {
        final rect = Rect.fromLTRB(
          p.left / columns,
          p.top / rows,
          (p.right + 1) / columns,
          (p.bottom + 1) / rows,
        );
        area = area?.expandToInclude(rect) ?? rect;
      }
    }
    poolRect = area;
  }

  /// Share of water cells inside [zone], and the mean brightness step between
  /// neighbouring ones. Without a zone, of the whole frame and without the sky.
  /// Cells covered by [people] are left out: blue clothes are not a pool.
  ({double coverage, double texture}) measure({
    PoolZone? zone,
    List<Rect> people = const [],
  }) {
    final water = zone == null ? pool : this.water;
    var cells = 0, wet = 0, steps = 0;
    var change = 0.0;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        final p = Offset((x + 0.5) / columns, (y + 0.5) / rows);
        if (zone != null && !zone.contains(p)) continue;
        if (people.any((box) => box.contains(p))) continue;
        cells++;
        final i = y * columns + x;
        if (water[i] == 0) continue;
        wet++;
        if (x + 1 < columns && water[i + 1] == 1) {
          change += (luma[i + 1] - luma[i]).abs();
          steps++;
        }
      }
    }
    return (
      coverage: cells == 0 ? 0 : wet / cells,
      texture: steps == 0 ? 0 : change / steps,
    );
  }

  /// Share of water in the margin around [box], leaving out [others] so that a
  /// neighbour in a crowd does not count as dry land.
  /// [poolOnly] ignores the sky.
  double around(
    Rect box, {
    Iterable<Rect> others = const [],
    bool poolOnly = true,
  }) {
    final water = poolOnly ? pool : this.water;
    final outer = Rect.fromLTRB(
      box.left - math.max(0.35 * box.width, 2 / columns),
      box.top - math.max(0.35 * box.height, 2 / rows),
      box.right + math.max(0.35 * box.width, 2 / columns),
      box.bottom + math.max(0.35 * box.height, 2 / rows),
    );
    final near = [
      for (final o in others)
        if (o != box && o.overlaps(outer)) o,
    ];
    var cells = 0, wet = 0;
    for (
      var y = math.max(0, (outer.top * rows).floor());
      y < math.min(rows, (outer.bottom * rows).ceil());
      y++
    ) {
      for (
        var x = math.max(0, (outer.left * columns).floor());
        x < math.min(columns, (outer.right * columns).ceil());
        x++
      ) {
        final p = Offset((x + 0.5) / columns, (y + 0.5) / rows);
        if (box.contains(p) || near.any((o) => o.contains(p))) continue;
        cells++;
        wet += water[y * columns + x];
      }
    }
    return cells == 0 ? 0 : wet / cells;
  }

  /// Whether [box] lies in the water itself: water around it, and on each of
  /// its four sides. False at the edge of the pool, on the deck, and where the
  /// frame cuts the surroundings off.
  bool encloses(Rect box, {bool poolOnly = true}) {
    if (around(box, poolOnly: poolOnly) < INSIDE_WATER_MIN) return false;
    final dx = math.max(0.35 * box.width, 2 / columns);
    final dy = math.max(0.35 * box.height, 2 / rows);
    final water = poolOnly ? pool : this.water;
    return [
      Rect.fromLTRB(box.left - dx, box.top, box.left, box.bottom),
      Rect.fromLTRB(box.right, box.top, box.right + dx, box.bottom),
      Rect.fromLTRB(box.left, box.top - dy, box.right, box.top),
      Rect.fromLTRB(box.left, box.bottom, box.right, box.bottom + dy),
    ].every((side) => _share(water, side) >= INSIDE_WATER_SIDE_MIN);
  }

  /// Share of water among the cells that [area] touches, 0 outside the frame.
  double _share(Uint8List water, Rect area) {
    var cells = 0, wet = 0;
    for (
      var y = (area.top * rows).floor();
      y < (area.bottom * rows).ceil();
      y++
    ) {
      for (
        var x = (area.left * columns).floor();
        x < (area.right * columns).ceil();
        x++
      ) {
        cells++;
        if (x < 0 || y < 0 || x >= columns || y >= rows) continue;
        wet += water[y * columns + x];
      }
    }
    return cells == 0 ? 0 : wet / cells;
  }

  /// Share of water just under [box]: someone standing on the deck in front of
  /// a pool has water behind them, but not at their feet. Zero for a box that
  /// reaches the bottom of the frame.
  double below(Rect box) {
    final from = (box.bottom * rows).ceil();
    final to = math.min(
      rows,
      from + math.max(2, (0.25 * box.height * rows).round()),
    );
    var cells = 0, wet = 0;
    for (var y = from; y < to; y++) {
      for (
        var x = math.max(0, (box.left * columns).floor());
        x < math.min(columns, (box.right * columns).ceil());
        x++
      ) {
        cells++;
        wet += pool[y * columns + x];
      }
    }
    return cells == 0 ? 0 : wet / cells;
  }
}

/// One connected area of water color.
class _Part {
  final List<int> cells = [];
  int left = 1 << 30, top = 1 << 30, right = 0, bottom = 0;
  double _saturation = 0, _change = 0;
  int _steps = 0;

  double get saturation => _saturation / cells.length;
  double get texture => _steps == 0 ? 0 : _change / _steps;

  void add(int cell, int x, int y, double saturation) {
    cells.add(cell);
    left = math.min(left, x);
    right = math.max(right, x);
    top = math.min(top, y);
    bottom = math.max(bottom, y);
    _saturation += saturation;
  }

  void addStep(double change) {
    _change += change;
    _steps++;
  }
}

/// Decides, with hysteresis, whether the camera is looking at a pool.
class WaterGate {
  static const double _appearSeconds = 0.5;
  static const double _vanishSeconds = 2;

  /// Stays on down to this share of the thresholds.
  static const double _keep = 0.7;

  bool _detected = false;
  double? _changingSince;

  /// Smoothed share of water.
  double coverage = 0;
  double texture = 0;

  /// Whether a pool is in view.
  bool get detected => _detected;

  /// Whether the latest frame agrees: false at once when the water is gone,
  /// while [detected] waits for a short occlusion to pass.
  bool get current => _detected && _changingSince == null;

  void update(
    ({double coverage, double texture}) frame,
    double now, {
    required double minRatio,
  }) {
    coverage += (frame.coverage - coverage) * 0.4;
    texture += (frame.texture - texture) * 0.4;
    final factor = _detected ? _keep : 1.0;
    final wet =
        coverage >= minRatio * factor && texture >= WATER_TEXTURE_MIN * factor;
    if (wet == _detected) {
      _changingSince = null;
      return;
    }
    final since = _changingSince ??= now;
    if (now - since >= (_detected ? _vanishSeconds : _appearSeconds) - 1e-6) {
      _detected = wet;
      _changingSince = null;
    }
  }

  void reset() {
    _detected = false;
    _changingSince = null;
    coverage = 0;
    texture = 0;
  }
}
