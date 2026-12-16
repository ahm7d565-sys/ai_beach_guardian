import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../config/detection_config.dart';
import 'verification.dart';

/// Passed in at build time: `--dart-define-from-file=.env`.
const String kGeminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

class GeminiException implements Exception {
  const GeminiException(this.status, this.message);

  final int status;
  final String message;

  bool get isRateLimit => status == 429;
  bool get isAuth => status == 400 || status == 401 || status == 403;

  @override
  String toString() => 'Gemini HTTP $status: $message';
}

typedef GeminiEndpoint = Uri Function(String model);

Uri _geminiApi(String model) => Uri.https(
  'generativelanguage.googleapis.com',
  '/v1beta/models/$model:generateContent',
);

/// The model's description: a free request that only opens the connection.
Uri _describe(Uri generate) =>
    generate.replace(path: generate.path.replaceFirst(':generateContent', ''));

Uri _vertexAi(String model) => Uri.https(
  'aiplatform.googleapis.com',
  '/v1/publishers/google/models/$model:generateContent',
);

/// Asks a Gemini Flash model about one picture.
class GeminiClient {
  GeminiClient({
    this.apiKey = kGeminiApiKey,
    List<GeminiEndpoint>? endpoints,
    this.models = GEMINI_MODELS,
    this.hedgeAfter = const Duration(
      milliseconds: GEMINI_HEDGE_SECONDS * 1000 ~/ 1,
    ),
  }) : _endpoints = endpoints ?? endpointsFor(apiKey);

  /// `AQ.` keys are issued both by AI Studio and by Vertex AI, and only the
  /// server knows which one it is; `AIza` keys belong to AI Studio.
  static List<GeminiEndpoint> endpointsFor(String key) => [
    _geminiApi,
    if (key.startsWith('AQ.')) _vertexAi,
  ];

  final String apiKey;
  final List<String> models;

  /// Only the one that accepted the key, once there is one.
  List<GeminiEndpoint> _endpoints;

  final Duration hedgeAfter;

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(minutes: 2);

  bool get isConfigured => apiKey.isNotEmpty;

  static const Map<String, Object> _schema = {
    'type': 'OBJECT',
    'properties': {
      'is_water_or_pool_scene': {'type': 'BOOLEAN'},
      'is_human_in_water': {'type': 'BOOLEAN'},
      'is_drowning_or_distress': {'type': 'BOOLEAN'},
      'confidence': {'type': 'NUMBER'},
      'reason': {'type': 'STRING'},
    },
    'required': [
      'is_water_or_pool_scene',
      'is_human_in_water',
      'is_drowning_or_distress',
      'confidence',
      'reason',
    ],
  };

  /// Opens the connection ahead of [verify], which then saves the slow first
  /// handshake. Sends no picture and ignores failures.
  Future<void> connect() async {
    try {
      final request = await _http.getUrl(
        _describe(_endpoints.first(models.first)),
      );
      request.headers.set('x-goog-api-key', apiKey);
      final response = await request.close();
      await response.drain<void>();
    } catch (_) {
      // verify reports whatever is wrong.
    }
  }

  /// Throws when there is no valid answer within [timeout].
  Future<Verification> verify(
    Uint8List jpeg,
    String prompt, {
    required Duration timeout,
  }) async {
    final clock = Stopwatch()..start();
    final body = utf8.encode(
      jsonEncode({
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': prompt},
              {
                'inlineData': {
                  'mimeType': 'image/jpeg',
                  'data': base64Encode(jpeg),
                },
              },
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0,
          'maxOutputTokens': 256,
          'responseMimeType': 'application/json',
          'responseSchema': _schema,
          'thinkingConfig': {'thinkingLevel': 'minimal'},
        },
      }),
    );
    final waiting = [
      for (final endpoint in _endpoints)
        for (final model in models) (endpoint, model),
    ];
    final result = Completer<Verification>();
    GeminiException? failure;
    var running = 0;

    void next() {
      if (result.isCompleted) return;
      final left = timeout - clock.elapsed;
      if (waiting.isEmpty || left <= Duration.zero) {
        if (running == 0) {
          result.completeError(
            failure ?? TimeoutException('No answer in time', timeout),
          );
        }
        return;
      }
      final (endpoint, model) = waiting.removeAt(0);
      running++;
      _post(endpoint(model), body, left)
          .then(_parse)
          .then(
            (verification) {
              // The key belongs here: the other endpoint need not be tried again.
              _endpoints = [endpoint];
              if (!result.isCompleted) result.complete(verification);
            },
            onError: (Object error, StackTrace stack) {
              running--;
              if (result.isCompleted) return;
              if (error is! GeminiException || error.isRateLimit) {
                result.completeError(error, stack);
                return;
              }
              // A refused key says the least: the other endpoint may take it.
              if (failure == null || failure!.isAuth) failure = error;
              if (error.isAuth) waiting.removeWhere((w) => w.$1 == endpoint);
              next();
            },
          );
    }

    next();
    final hedge = Timer(hedgeAfter, next);
    return result.future.whenComplete(hedge.cancel);
  }

  /// A conversation in text, for the safety assistant. Throws when no model
  /// answers within [timeout]. One model is asked after the other, since nobody
  /// is waiting for an alarm; one that is silent for [patience] is passed over.
  Future<String> chat(
    List<({bool fromUser, String text})> turns, {
    required String instructions,
    required Duration timeout,
    Duration patience = const Duration(seconds: 6),
  }) async {
    final clock = Stopwatch()..start();
    final body = utf8.encode(
      jsonEncode({
        'systemInstruction': {
          'parts': [
            {'text': instructions},
          ],
        },
        'contents': [
          for (final turn in turns)
            {
              'role': turn.fromUser ? 'user' : 'model',
              'parts': [
                {'text': turn.text},
              ],
            },
        ],
        'generationConfig': {
          'temperature': 0.4,
          'maxOutputTokens': 900,
          'thinkingConfig': {'thinkingLevel': 'minimal'},
        },
      }),
    );
    GeminiException? failure;
    for (final endpoint in [..._endpoints]) {
      for (final model in models) {
        final left = timeout - clock.elapsed;
        if (left <= Duration.zero) {
          throw failure ?? TimeoutException('No answer in time', timeout);
        }
        try {
          final text = _textOf(
            await _post(
              endpoint(model),
              body,
              left < patience ? left : patience,
            ),
          );
          _endpoints = [endpoint];
          return text;
        } on GeminiException catch (error) {
          if (failure == null || failure.isAuth) failure = error;
          if (error.isAuth) break;
        } on TimeoutException {
          // The next one may be quicker.
        }
      }
    }
    throw failure ?? TimeoutException('No answer in time', timeout);
  }

  static String _textOf(String body) {
    if (jsonDecode(body) case {
      'candidates': [{'content': {'parts': final List<Object?> parts}}, ...],
    }) {
      final text = [
        for (final part in parts)
          if (part case {'text': final String text}) text,
      ].join().trim();
      if (text.isNotEmpty) return text;
    }
    throw const FormatException('Answer without text');
  }

  Future<String> _post(Uri uri, List<int> body, Duration timeout) async {
    HttpClientRequest? request;
    Future<String> send() async {
      final sent = request = await _http.postUrl(uri);
      sent.headers
        ..contentType = ContentType.json
        // A header, so that the key never ends up in a logged URL.
        ..set('x-goog-api-key', apiKey);
      sent.contentLength = body.length;
      sent.add(body);
      final response = await sent.close();
      final text = await utf8.decodeStream(response);
      if (response.statusCode != HttpStatus.ok) {
        throw GeminiException(response.statusCode, _errorOf(text));
      }
      return text;
    }

    return send().timeout(
      timeout,
      onTimeout: () {
        request?.abort();
        throw TimeoutException('No answer in time', timeout);
      },
    );
  }

  static String _errorOf(String body) {
    try {
      if (jsonDecode(body) case {'error': {'message': final String message}}) {
        return message;
      }
    } on FormatException {
      // Not JSON, e.g. a proxy's error page.
    }
    return 'request failed';
  }

  static Verification _parse(String body) {
    if (jsonDecode(body) case {
      'candidates': [
        {'content': {'parts': [{'text': final String text}, ...]}},
        ...,
      ],
    }) {
      return Verification.fromJson(jsonDecode(text));
    }
    throw const FormatException('Answer without text');
  }

  void close() => _http.close(force: true);
}
