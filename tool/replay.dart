// Replays videos through the app's real decoder, models and rules, as fast as
// they run, and logs what happened. For tuning on an emulator:
//
//   flutter build apk --profile -t tool/replay.dart
//   adb -s <emulator> install -r build/app/outputs/flutter-apk/app-profile.apk
//   adb -s <emulator> shell am start -n com.example.ai_beach_guardian/.MainActivity
//   adb -s <emulator> push clip.mp4 <files dir>/in/
//   adb -s <emulator> shell touch <files dir>/in/go
//
// Results go to `<files dir>/out/<clip>.jsonl`, one line per analyzed frame,
// and `<clip>_<ms>.png` pictures. Nothing is sent anywhere: the second stage is
// never asked.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/detector_service.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/services/verification.dart';
import 'package:ai_beach_guardian/services/video_frames.dart';
import 'package:ai_beach_guardian/services/water_scene.dart';
import 'package:ai_beach_guardian/widgets/pool_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

/// Milliseconds between analyzed frames: every clip is replayed at each of them.
/// With close-ups a phone needs 250 to 350, and rules that only work on faster
/// ones do not work.
final List<int> _steps = [
  for (final s in const String.fromEnvironment(
    'STEPS',
    defaultValue: '200,270,350',
  ).split(','))
    int.parse(s),
];

/// As with the second stage on; its answer is then always yes.
const bool _hold = bool.fromEnvironment('HOLD', defaultValue: true);

/// Also runs the detector on the whole frame, for comparison.
const bool _compare = bool.fromEnvironment('COMPARE');

const String _dir = '/sdcard/Android/data/com.example.ai_beach_guardian/files';

void main() => runApp(const MaterialApp(home: _Replay()));

class _Replay extends StatefulWidget {
  const _Replay();

  @override
  State<_Replay> createState() => _ReplayState();
}

class _ReplayState extends State<_Replay> {
  final GlobalKey _canvas = GlobalKey();
  String _status = 'Loading';
  ui.Image? _image;
  MonitorSnapshot _snapshot = const MonitorSnapshot();
  Rect? _crop;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      // Asking for it is what makes Android create it.
      await getExternalStorageDirectory();
      // Made by the app, which could not write to folders made by adb.
      final out = Directory('$_dir/out')..createSync(recursive: true);
      Directory('$_dir/in').createSync(recursive: true);
      setState(() => _status = 'Waiting for in/go');
      final go = File('$_dir/in/go');
      while (!go.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      go.deleteSync();
      for (final angle in CameraAngle.values) {
        if (const String.fromEnvironment('ANGLE', defaultValue: 'side') !=
            angle.name) {
          continue;
        }
        final detector = await DetectorService.load(angle);
        await detector.setPersonNet(true);
        final clips =
            Directory('$_dir/in')
                .listSync()
                .whereType<File>()
                .where((f) => f.path.endsWith('.mp4'))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));
        for (final clip in clips) {
          for (final step in _steps) {
            await _replay(detector, clip, out, step);
          }
        }
        detector.dispose();
      }
      File('$_dir/out/done').writeAsStringSync('ok');
      setState(() => _status = 'Done');
    } catch (error, stack) {
      File('$_dir/out/done').writeAsStringSync('$error\n$stack');
      setState(() => _status = '$error');
    }
  }

  static List<num> _box(Rect r) => [
    for (final v in [r.left, r.top, r.right, r.bottom])
      (v * 1000).round() / 1000,
  ];

  static List<Object> _list(Iterable<Detection>? all, [double min = 0.1]) => [
    for (final d in all ?? const <Detection>[])
      if (d.confidence >= min)
        [d.label, (d.confidence * 100).round(), _box(d.box)],
  ];

  Future<void> _replay(
    DetectorService detector,
    File clip,
    Directory out,
    int stepMs,
  ) async {
    final name = '${clip.uri.pathSegments.last.split('.').first}_$stepMs';
    final log = File('${out.path}/$name.jsonl').openWrite();
    final length = await VideoFrames.open(clip.path);
    var now = Duration.zero;
    final monitor = GuardianMonitor(clock: () => now);
    const settings = GuardianSettings();
    var n = 0;
    for (; now < length; now += Duration(milliseconds: stepMs), n++) {
      final frame = await VideoFrames.frameAt(now);
      if (frame == null) continue;
      final shape = frame.width / frame.height;
      final roi = monitor.autoZone(shape)?.cropFor(shape);
      final clock = Stopwatch()..start();
      final result = await detector.detect(
        frame,
        roi: roi,
        isUsable: settings.isTrackable,
        personEvery: settings.personNetEvery,
        addMissedPersons: settings.hybridPersonNet,
        lookCloser: monitor.nextLooks(shape),
        closeUp: monitor.nextCloseUp(roi, shape),
      );
      final ms = clock.elapsedMilliseconds;
      final water = WaterMap.of(frame);
      var snapshot = monitor.process(
        result.detections,
        now: now.inMicroseconds / 1e6,
        aspectRatio: shape,
        settings: settings,
        zone: const PoolZone(),
        personNetSkipped: result.personSkipped,
        persons: result.persons,
        closerLooks: result.closerLooks,
        closeUp: result.closeUp,
        water: water,
        // As with the second stage on: candidates are what it would be asked.
        holdAlarms: _hold,
      );
      for (final candidate in snapshot.pending) {
        snapshot = monitor.resolve(candidate, const Verification.local());
      }
      DetectionResult? whole;
      if (_compare) {
        whole = await detector.detect(
          frame,
          isUsable: settings.isTrackable,
          addMissedPersons: false,
          personEvery: 1,
        );
      }
      log.writeln(
        jsonEncode({
          't': now.inMilliseconds / 1000,
          'size': [frame.width, frame.height],
          'ms': ms,
          'roi': roi == null ? null : _box(roi),
          'close': result.closeUp == null ? null : _box(result.closeUp!),
          'zoom': (result.zoom * 100).round() / 100,
          'pool': water.poolRect == null ? null : _box(water.poolRect!),
          'cover': (water.measure().coverage * 100).round(),
          'on': snapshot.poolDetected,
          'dets': _list(result.detections.where((d) => !d.fromPersonNet)),
          'in': [
            for (final d in result.detections)
              if (!d.fromPersonNet) water.encloses(d.box) ? 1 : 0,
          ],
          'around': [
            for (final d in result.detections)
              if (!d.fromPersonNet) (water.around(d.box) * 100).round(),
          ],
          'persons': _list(result.persons),
          'looks': _list(result.closerLooks),
          if (whole != null) 'whole': _list(whole.detections),
          if (whole != null) 'wholePersons': _list(whole.persons),
          'people': [
            for (final p in snapshot.people) [p.tag, p.humanHits, p.armed],
          ],
          'sight': snapshot.sightings.length,
          'missing': [for (final m in snapshot.missing) m.id],
          'level': snapshot.level.name,
          'alarms': [
            for (final a in snapshot.alarms) '#${a.trackId} ${a.reason.name}',
          ],
        }),
      );
      // A new alarm is acknowledged at once, to see every one of them.
      final raised = snapshot.alarms.isNotEmpty;
      if (n % (2000 ~/ stepMs) == 0 || raised) {
        await _picture(
          frame,
          snapshot,
          roi,
          '${out.path}/${name}_${now.inMilliseconds.toString().padLeft(6, '0')}'
          '${raised ? '_ALARM' : ''}.png',
        );
      }
      if (raised) monitor.acknowledge();
      if (mounted) setState(() => _status = '$name ${now.inMilliseconds} ms');
    }
    await log.close();
    await VideoFrames.close();
  }

  Future<void> _picture(
    RgbaFrame frame,
    MonitorSnapshot snapshot,
    Rect? crop,
    String path,
  ) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(frame.bytes);
    final codec = await ui.ImageDescriptor.raw(
      buffer,
      width: frame.width,
      height: frame.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    ).instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    setState(() {
      _image = image;
      _snapshot = snapshot;
      _crop = crop;
    });
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        _canvas.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final picture = await boundary.toImage(pixelRatio: 1.5);
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    File(path).writeAsBytesSync(png!.buffer.asUint8List());
    picture.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Text(_status),
            if (image != null)
              Expanded(
                child: Center(
                  child: RepaintBoundary(
                    key: _canvas,
                    child: AspectRatio(
                      aspectRatio: image.width / image.height,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RawImage(image: image, fit: BoxFit.fill),
                          PoolOverlays(
                            snapshot: _snapshot,
                            zone: const PoolZone(),
                            landscape: image.width > image.height,
                            draft: null,
                            onDraftChanged: (_) {},
                          ),
                          if (_crop case final crop?)
                            CustomPaint(painter: _CropPainter(crop)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.crop);

  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTRB(
      crop.left * size.width,
      crop.top * size.height,
      crop.right * size.width,
      crop.bottom * size.height,
    ),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.yellow,
  );

  @override
  bool shouldRepaint(_CropPainter oldDelegate) => oldDelegate.crop != crop;
}
