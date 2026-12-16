// Renders the launcher icon sources from the in-app logo painter:
//   flutter test tool/render_icon.dart
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ai_beach_guardian/core/widgets/saver_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const double _side = 1024;

void _background(Canvas canvas) {
  const rect = Rect.fromLTWH(0, 0, _side, _side);
  canvas.drawRect(
    rect,
    Paint()..shader = SaverBrand.gradient.createShader(rect),
  );
  canvas
    ..save()
    ..translate(0, _side * 0.5);
  const WavePainter(
    phase: 0.15,
    color: Color(0xFF35C6CC),
  ).paint(canvas, const Size(_side, _side * 0.5));
  canvas.restore();
}

Future<void> _save(String name, void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(
    _side.toInt(),
    _side.toInt(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File('assets/branding/$name.png')
      .writeAsBytes(png!.buffer.asUint8List());
}

void main() {
  testWidgets('render', (tester) async {
    await tester.runAsync(() async {
      const size = Size(_side, _side);
      await _save('icon', (canvas) {
        _background(canvas);
        const SaverMarkPainter(radius: 0.38).paint(canvas, size);
      });
      await _save('icon_background', _background);
      // Android crops adaptive icons to the middle 66 %.
      await _save(
        'icon_foreground',
        (canvas) => const SaverMarkPainter(radius: 0.27).paint(canvas, size),
      );
      await _save(
        'icon_monochrome',
        (canvas) => const SaverMarkPainter(
          radius: 0.27,
          monochrome: true,
        ).paint(canvas, size),
      );
    });
  });
}
