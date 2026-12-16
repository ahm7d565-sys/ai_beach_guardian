import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:ai_beach_guardian/services/alarm_verifier.dart';
import 'package:ai_beach_guardian/services/alert_snapshot.dart';
import 'package:ai_beach_guardian/services/gemini_client.dart';
import 'package:ai_beach_guardian/services/guardian_monitor.dart';
import 'package:ai_beach_guardian/services/image_preprocessor.dart';
import 'package:ai_beach_guardian/services/verification.dart';
import 'package:flutter_test/flutter_test.dart';

const _alarm = DrowningAlarm(
  7,
  AlarmReason.stationary,
  box: Rect.fromLTRB(0.4, 0.4, 0.6, 0.6),
  seconds: 12,
);

final _frame = RgbaFrame(bytes: Uint8List(4 * 64 * 48), width: 64, height: 48);

String _answer(Object? text) => jsonEncode({
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': text is String ? text : jsonEncode(text)},
        ],
      },
    },
  ],
});

Map<String, Object> _verdict({bool pool = true, bool danger = true}) => {
  'is_water_or_pool_scene': pool,
  'is_human_in_water': true,
  'is_drowning_or_distress': danger,
  'confidence': 0.9,
  'reason': 'Because.',
};

void main() {
  late HttpServer server;
  late Future<void> Function(HttpRequest request) handler;
  final requests = <HttpRequest>[];

  setUp(() async {
    requests.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      await handler(request);
    });
  });
  tearDown(() => server.close(force: true));

  Future<void> reply(HttpRequest request, int status, String body) async {
    await request.drain<void>();
    request.response
      ..statusCode = status
      ..write(body);
    await request.response.close();
  }

  Uri local(String host, String model) =>
      Uri.parse('http://127.0.0.1:${server.port}/$host/$model');

  AlarmVerifier verifier({
    String key = 'AQ.test',
    List<GeminiEndpoint>? endpoints,
    Duration timeout = const Duration(milliseconds: 2500),
  }) => AlarmVerifier(
    client: GeminiClient(
      apiKey: key,
      models: const ['a', 'b'],
      hedgeAfter: const Duration(milliseconds: 1200),
      endpoints: endpoints ?? [(m) => local('one', m)],
    ),
    encode: (_, _) async => Uint8List.fromList([1, 2, 3]),
    timeout: timeout,
  );

  test('confirms and dismisses; the key travels in a header', () async {
    handler = (r) => reply(r, 200, _answer(_verdict()));
    final check = verifier();
    final yes = await check.verify(_alarm, _frame);
    expect(yes.by, VerifiedBy.ai);
    expect(yes.dismisses, isFalse);
    expect(requests.single.headers.value('x-goog-api-key'), 'AQ.test');
    expect('${requests.single.uri}', isNot(contains('AQ.')));

    handler = (r) => reply(r, 200, _answer(_verdict(danger: false)));
    expect((await check.verify(_alarm, _frame)).dismisses, isTrue);
    handler = (r) => reply(r, 200, _answer(_verdict(pool: false)));
    expect((await check.verify(_alarm, _frame)).dismisses, isTrue);
  });

  test('every failure falls back to the local alarm', () async {
    Future<void> expectLocal(String reason) async {
      final result = await verifier().verify(_alarm, _frame);
      expect(result.by, VerifiedBy.local);
      expect(result.dismisses, isFalse);
      expect(result.reason, reason);
    }

    handler = (r) => reply(r, 200, _answer('not json'));
    await expectLocal('AI answer not usable');
    handler = (r) => reply(r, 200, _answer({'reason': 'fields missing'}));
    await expectLocal('AI answer not usable');
    handler = (r) => reply(r, 429, '{}');
    await expectLocal('AI rate limit reached');
    handler = (r) => reply(r, 403, '{}');
    await expectLocal('API key rejected');
    handler = (r) => reply(r, 500, '<html>');
    await expectLocal('AI service unavailable');

    final offline = verifier(
      endpoints: [(m) => Uri.parse('http://127.0.0.1:1/$m')],
    );
    expect((await offline.verify(_alarm, _frame)).reason, 'Offline');
    final noKey = await verifier(key: '').verify(_alarm, _frame);
    expect(noKey.by, VerifiedBy.local);
  });

  test('a silent server cannot delay the alarm past the timeout', () async {
    final release = Completer<void>();
    handler = (_) => release.future;
    final clock = Stopwatch()..start();
    final result = await verifier(timeout: const Duration(milliseconds: 300))
        .verify(_alarm, _frame);
    expect(result.reason, 'AI check timed out');
    expect(clock.elapsedMilliseconds, lessThan(1000));
    release.complete();
  });

  test('a busy model is replaced by the next one', () async {
    handler = (r) => r.uri.path.endsWith('/a')
        ? reply(r, 503, '{}')
        : reply(r, 200, _answer(_verdict()));
    expect((await verifier().verify(_alarm, _frame)).by, VerifiedBy.ai);
    expect(requests.map((r) => r.uri.path), ['/one/a', '/one/b']);
  });

  test('a silent model is hedged with the next one', () async {
    final release = Completer<void>();
    handler = (r) => r.uri.path.endsWith('/a')
        ? release.future
        : reply(r, 200, _answer(_verdict()));
    final clock = Stopwatch()..start();
    expect((await verifier().verify(_alarm, _frame)).by, VerifiedBy.ai);
    expect(clock.elapsedMilliseconds, inInclusiveRange(1000, 2400));
    release.complete();
  });

  test('a refused key tries the other endpoint and remembers it', () async {
    handler = (r) => r.uri.path.startsWith('/one')
        ? reply(r, 403, '{}')
        : reply(r, 200, _answer(_verdict()));
    final check = verifier(
      endpoints: [(m) => local('one', m), (m) => local('two', m)],
    );
    await check.verify(_alarm, _frame);
    await check.verify(_alarm, _frame);
    expect(requests.map((r) => r.uri.path), ['/one/a', '/two/a', '/two/a']);
  });

  test('a rate limit pauses the calls', () async {
    handler = (r) => reply(r, 429, '{}');
    final check = verifier();
    await check.verify(_alarm, _frame);
    await check.verify(_alarm, _frame);
    expect(requests, hasLength(1));
  });

  test('AQ. keys may use Vertex AI, AIza keys only the Gemini API', () {
    List<String> hosts(String key) => [
      for (final e in GeminiClient.endpointsFor(key)) e('m').host,
    ];
    expect(hosts('AQ.x'), [
      'generativelanguage.googleapis.com',
      'aiplatform.googleapis.com',
    ]);
    expect(hosts('AIzax'), ['generativelanguage.googleapis.com']);
  });

  test('the picture marks the person without painting over them', () {
    final frame = RgbaFrame(
      bytes: Uint8List(4 * 640 * 480),
      width: 640,
      height: 480,
    );
    final (:rgba, :width, :height) = markedPixels(
      frame,
      const Rect.fromLTRB(0.4, 0.4, 0.6, 0.6),
    );
    expect((width, height), (640, 480));
    List<int> at(int x, int y) =>
        rgba.sublist(4 * (y * width + x), 4 * (y * width + x) + 3);
    expect(at(253, 240), [255, 0, 255]);
    expect(at(320, 240), [0, 0, 0]);
  });
}
