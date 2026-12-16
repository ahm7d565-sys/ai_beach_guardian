import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:ai_beach_guardian/models/incident.dart';
import 'package:ai_beach_guardian/models/input_source.dart';
import 'package:ai_beach_guardian/services/detection.dart';
import 'package:ai_beach_guardian/services/detector_models.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/guardian_settings.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/pool_zone.dart';
import 'package:ai_beach_guardian/state/app_prefs.dart';
import 'package:ai_beach_guardian/state/incident_log.dart';
import 'package:ai_beach_guardian/state/incident_recorder.dart';
import 'package:ai_beach_guardian/state/rescue_net_controller.dart';
import 'package:ai_beach_guardian/state/source_controller.dart';
import 'package:ai_beach_guardian/state/thumbnail.dart';
import 'package:flutter_test/flutter_test.dart';

const _zone = PoolZone(
  points: [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)],
  enabled: true,
  landscape: true,
);

/// A swimmer in the middle of the pool.
const _swimmer = Detection(
  box: Rect.fromLTRB(0.45, 0.4, 0.55, 0.6),
  confidence: 0.9,
  state: SwimmerState.drowning,
);

Incident _incident(String id) => Incident(
  id: id,
  time: DateTime(2026, 12, 1, 14, 5, 9),
  source: 'Phone Camera',
  angle: CameraAngle.side,
  trackId: 3,
  reason: AlarmReason.submerged,
  drowningScore: 0.62,
  box: const Rect.fromLTRB(0.1, 0.2, 0.3, 0.4),
);

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('incidents');
  });

  tearDown(() => directory.delete(recursive: true));

  IncidentLog openLog() => IncidentLog(directory: () async => directory);

  group('incident log', () {
    test('keeps entries and pictures across restarts, newest first', () async {
      final log = openLog();
      await log.add(
        _incident('a'),
        thumbnail: Future.value(Uint8List.fromList([1, 2, 3])),
      );
      await log.add(_incident('b'));

      final reopened = openLog();
      await reopened.settled;
      expect(reopened.entries.map((e) => e.id), ['b', 'a']);
      final saved = reopened.entries.last;
      expect(saved.time, DateTime(2026, 12, 1, 14, 5, 9));
      expect(saved.reason, AlarmReason.submerged);
      expect(saved.drowningScore, 0.62);
      expect(saved.box, const Rect.fromLTRB(0.1, 0.2, 0.3, 0.4));
      expect(reopened.thumbnailFile(saved)!.readAsBytesSync(), [1, 2, 3]);
    });

    test('keeps the entry when the picture fails', () async {
      final log = openLog();
      await log.add(_incident('a'), thumbnail: Future.error('no picture'));
      final reopened = openLog();
      await reopened.settled;
      expect(reopened.entries.single.thumbnail, isNull);
    });

    test('clear removes entries and pictures', () async {
      final log = openLog();
      await log.add(
        _incident('a'),
        thumbnail: Future.value(Uint8List.fromList([1])),
      );
      await log.clear();
      expect(log.entries, isEmpty);
      expect(File('${directory.path}/a.png').existsSync(), isFalse);
      final reopened = openLog();
      await reopened.settled;
      expect(reopened.entries, isEmpty);
    });

    test('sets an unreadable file aside instead of overwriting it', () async {
      File('${directory.path}/incidents.json').writeAsStringSync('not json');
      final log = openLog();
      await log.add(_incident('a'));
      expect(log.entries.single.id, 'a');
      expect(
        File('${directory.path}/incidents.json.bad').readAsStringSync(),
        'not json',
      );
    });
  });

  group('incident recorder, driven by the real monitor', () {
    test('logs a submersion once, and again only when re-raised', () async {
      final log = openLog();
      var pictures = 0;
      final recorder = IncidentRecorder(
        log,
        encode: (_) async {
          pictures++;
          return null;
        },
      );
      final monitor = GuardianMonitor.rulesOnly();
      var now = 0.0;
      final frame = RgbaFrame(bytes: Uint8List(16), width: 2, height: 2);

      void run(double seconds, List<Detection> detections) {
        for (final end = now + seconds; now < end; now += 0.2) {
          recorder.observe(
            monitor.process(
              detections,
              now: now,
              aspectRatio: 16 / 9,
              settings: const GuardianSettings(submersionSeconds: 5),
              zone: _zone,
            ),
            source: InputSource.phoneCamera.title,
            angle: CameraAngle.side,
            frame: frame,
          );
        }
      }

      run(3, [_swimmer]);
      await log.settled;
      expect(log.entries, isEmpty, reason: 'a Level 1 warning is not logged');

      // Long after the alarm is raised, it is still only one incident.
      run(10, const []);
      await log.settled;
      final entry = log.entries.single;
      expect(entry.reason, AlarmReason.submerged);
      expect(entry.source, 'Phone Camera');
      expect(entry.angle, CameraAngle.side);
      expect(entry.box, _swimmer.box);
      expect(entry.drowningScore, closeTo(0.9, 1e-9));
      expect(pictures, 1);

      monitor.acknowledge();
      run(3, [_swimmer]);
      run(10, const []);
      await log.settled;
      expect(log.entries, hasLength(2));
      expect(log.entries.first.trackId, isNot(entry.trackId));
    });
  });

  test('thumbnails are small, upright and keep the colors', () {
    // A 640 x 480 sensor frame of mid grey, rotated to portrait.
    final pixels = thumbnailPixels(
      Yuv420Frame(
        y: Uint8List(640 * 480)..fillRange(0, 640 * 480, 100),
        u: Uint8List(320 * 240)..fillRange(0, 320 * 240, 128),
        v: Uint8List(320 * 240)..fillRange(0, 320 * 240, 128),
        width: 640,
        height: 480,
        yRowStride: 640,
        uvRowStride: 320,
        uvPixelStride: 1,
        rotation: 90,
      ),
    );
    expect((pixels.width, pixels.height), (240, 320));
    final middle = 4 * (160 * 240 + 120);
    expect(pixels.rgba.sublist(middle, middle + 4), [100, 100, 100, 255]);
  });

  test('thumbnails encode to a PNG', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final png = await encodeThumbnail(
      RgbaFrame(bytes: Uint8List(8 * 4 * 4), width: 8, height: 4),
    );
    expect(png!.sublist(1, 4), 'PNG'.codeUnits);
  });

  group('sources', () {
    test('pair the fixed camera with side view and the drone overhead', () {
      expect(InputSource.phoneCamera.pairedAngle, CameraAngle.side);
      expect(InputSource.fixedCamera.pairedAngle, CameraAngle.side);
      expect(InputSource.drone.pairedAngle, CameraAngle.overhead);
      expect(InputSource.testVideo.pairedAngle, isNull);
    });

    test('validate URLs by scheme and never claim a connection', () {
      StreamUrlStatus fixed(String url) =>
          streamUrlStatus(InputSource.fixedCamera, url);
      expect(fixed('  '), StreamUrlStatus.notConfigured);
      expect(fixed('rtsp://10.0.0.2:554/live'), StreamUrlStatus.saved);
      expect(fixed('http://10.0.0.2/mjpeg'), StreamUrlStatus.saved);
      expect(fixed('rtmp://10.0.0.2/live'), StreamUrlStatus.invalid);
      expect(fixed('10.0.0.2'), StreamUrlStatus.invalid);
      expect(
        streamUrlStatus(InputSource.drone, 'rtmp://10.0.0.2/live'),
        StreamUrlStatus.saved,
      );
    });

    test('hide credentials when a URL is shown', () {
      expect(
        redactUrl('rtsp://admin:secret@10.0.0.2/live'),
        isNot(contains('secret')),
      );
      expect(redactUrl('rtsp://10.0.0.2/live'), 'rtsp://10.0.0.2/live');
    });

    test('save URLs but start on the phone camera', () async {
      final prefs = MemoryTextPrefs();
      final first = SourceController(prefs: prefs)
        ..setUrl(InputSource.drone, 'rtmp://10.0.0.2/live')
        ..select(InputSource.drone);
      expect(first.active, InputSource.drone);

      final next = SourceController(prefs: prefs);
      await next.load();
      expect(next.active, InputSource.phoneCamera);
      expect(next.urlOf(InputSource.drone), 'rtmp://10.0.0.2/live');
    });
  });

  group('rescue net simulation', () {
    test('auto mode blocks manual moves but not the emergency one', () {
      final net = RescueNetController(prefs: MemoryTextPrefs())..auto = true;
      net.raise();
      expect(net.state, NetState.lowered);
      net.raise(override: true);
      expect(net.state, NetState.raised);
    });

    test('an emergency stop blocks every move until reset', () {
      final net = RescueNetController(prefs: MemoryTextPrefs())
        ..emergencyStop()
        ..raise()
        ..raise(override: true)
        ..lower();
      expect(net.state, NetState.stopped);
      net
        ..resetStop()
        ..raise();
      expect(net.state, NetState.raised);
    });
  });
}
