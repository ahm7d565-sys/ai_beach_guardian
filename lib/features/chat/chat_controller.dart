import 'package:flutter/foundation.dart';

import '../../models/first_aid_guide.dart';
import '../../services/gemini_client.dart';
import 'offline_answers.dart';

enum ChatAuthor {
  user,
  gemini,

  /// A built-in answer, because Gemini could not be reached.
  offline,
}

@immutable
class ChatMessage {
  const ChatMessage(this.author, this.text);

  final ChatAuthor author;
  final String text;

  bool get isArabic => languageOf(text) == GuideLanguage.arabic;
}

/// The conversation with the safety assistant, kept until the app closes. Every
/// question gets an answer: Gemini's, or a built-in one.
class ChatController extends ChangeNotifier {
  ChatController({
    GeminiClient? client,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? GeminiClient();

  /// Its own client, so that a chat never gets in the way of an alarm check.
  final GeminiClient _client;
  final Duration timeout;

  /// How much of the conversation Gemini is reminded of.
  static const int _memory = 12;

  List<ChatMessage> _messages = const [];
  bool _busy = false;
  bool _disposed = false;

  /// Bumped by [clear], so that a late answer does not open the new chat.
  int _conversation = 0;

  List<ChatMessage> get messages => _messages;

  /// An answer is on its way.
  bool get busy => _busy;

  Future<void> ask(String question) async {
    final text = question.trim();
    if (text.isEmpty || _busy) return;
    final conversation = _conversation;
    _busy = true;
    _add(ChatMessage(ChatAuthor.user, text));
    final answer = await _answer(text);
    if (_disposed || conversation != _conversation) return;
    _busy = false;
    _add(answer);
  }

  Future<ChatMessage> _answer(String question) async {
    final arabic = languageOf(question) == GuideLanguage.arabic;
    if (_client.isConfigured) {
      try {
        final recent = _messages.skip(
          _messages.length > _memory ? _messages.length - _memory : 0,
        );
        // A conversation has to start with the user.
        final turns = recent.skipWhile((m) => m.author != ChatAuthor.user);
        final text = await _client.chat(
          [
            for (final m in turns)
              (fromUser: m.author == ChatAuthor.user, text: m.text),
          ],
          instructions:
              '$_instructions\n- Answer in ${arabic ? 'Arabic' : 'English'}, '
              'whatever language the conversation used before.',
          timeout: timeout,
        );
        return ChatMessage(ChatAuthor.gemini, _plain(text));
      } catch (error) {
        debugPrint('Assistant is offline: $error');
      }
    }
    return ChatMessage(
      ChatAuthor.offline,
      offlineAnswer(question, arabic: arabic),
    );
  }

  void clear() {
    _conversation++;
    _busy = false;
    _messages = const [];
    notifyListeners();
  }

  void _add(ChatMessage message) {
    _messages = List.unmodifiable([..._messages, message]);
    notifyListeners();
  }

  /// Bubbles show plain text: Markdown marks are taken out.
  static String _plain(String text) => text
      .replaceAll(RegExp(r'\*\*|__|`'), '')
      .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '')
      .replaceAll(RegExp(r'^(\s*)[*-]\s+', multiLine: true), '• ')
      .trim();

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }

  static const String _instructions =
      'You are the SAVER AI Assistant, inside SAVER, a pool safety app. You help '
      'with swimming, drowning prevention, pool rules, water rescue, first aid '
      'and CPR after drowning.\n'
      '- In Arabic, use clear and simple modern standard Arabic.\n'
      '- Be warm, practical and short: at most 120 words, plain text, with short '
      'lines starting with "•" for steps. No Markdown, no headings.\n'
      '- If someone may be in danger right now, the first line tells them to '
      'call the local emergency number, then the next steps.\n'
      '- CPR after drowning follows the European guidelines: 5 rescue breaths '
      'first, then 30 compressions to 2 breaths, 100 to 120 per minute. Never '
      'advise pressing the belly or hanging the person upside down.\n'
      '- Do not diagnose or recommend medicines; send medical questions to a '
      'doctor.\n'
      '- Politely decline other subjects and offer a water safety topic '
      'instead.\n'
      '- Only when the user asks who or what you are: you are the SAVER AI '
      'Assistant ("مساعد SAVER الذكي"). Only when they ask which model, company '
      'or technology is behind you: the SAVER team can answer that. Name none, '
      'also not to confirm or deny one. In every other answer do not mention '
      'yourself, the team or the technology at all.\n'
      '- Always write the name SAVER in Latin letters, in Arabic too.';
}
