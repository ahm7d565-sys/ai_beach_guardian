import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_view.dart';
import 'academy_view.dart';

/// The Learn tab: the video academy and the AI assistant.
class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key, this.chat});

  /// Passed by tests; otherwise the screen makes its own.
  final ChatController? chat;

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  late final ChatController _chat = widget.chat ?? ChatController();
  bool _assistant = false;

  @override
  void dispose() {
    if (widget.chat == null) _chat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        _assistant
            ? context.tr('SAVER AI Assistant', 'مساعد SAVER الذكي')
            : context.tr('Learn & AI', 'التعلم والمساعد'),
      ),
      actions: [
        if (_assistant)
          ListenableBuilder(
            listenable: _chat,
            builder: (context, _) => IconButton(
              tooltip: context.tr('New conversation', 'محادثة جديدة'),
              onPressed: _chat.messages.isEmpty ? null : _chat.clear,
              icon: const Icon(Icons.add_comment_outlined),
            ),
          ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.play_circle_outline, size: 18),
                  label: Text(context.tr('Academy', 'الأكاديمية')),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(context.tr('AI Assistant', 'المساعد الذكي')),
                ),
              ],
              selected: {_assistant},
              onSelectionChanged: (s) => setState(() => _assistant = s.single),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _assistant ? 1 : 0,
            sizing: StackFit.expand,
            children: [
              const AcademyView(),
              ChatView(chat: _chat),
            ],
          ),
        ),
      ],
    ),
  );
}
