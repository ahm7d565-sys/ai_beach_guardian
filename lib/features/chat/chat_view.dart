import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import 'chat_controller.dart';

const List<(IconData, Bilingual)> _quickQuestions = [
  (
    Icons.waves,
    Bilingual('How do I stay calm & float?', 'كيف أبقى هادئاً وأطفو؟'),
  ),
  (
    Icons.medical_services_outlined,
    Bilingual('Steps for drowning first aid', 'ما خطوات إسعاف الغريق؟'),
  ),
  (
    Icons.child_care,
    Bilingual('Pool safety tips for kids', 'نصائح لسلامة الأطفال في المسبح'),
  ),
  (
    Icons.pool,
    Bilingual('How do I start learning to swim?', 'كيف أبدأ تعلم السباحة؟'),
  ),
];

/// The chat with the safety assistant.
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.chat});

  final ChatController chat;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send(String question) {
    if (widget.chat.busy || question.trim().isEmpty) return;
    _text.clear();
    widget.chat.ask(question);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.chat,
    builder: (context, _) {
      final messages = widget.chat.messages;
      final busy = widget.chat.busy;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentWidth),
          child: Column(
            children: [
              Expanded(
                child: messages.isEmpty
                    ? _Welcome(onAsk: _send)
                    // From the bottom up, so the newest message is in view.
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        itemCount: messages.length + (busy ? 1 : 0),
                        itemBuilder: (context, i) {
                          if (busy && i == 0) return const _Typing();
                          final back = busy ? i - 1 : i;
                          return _Bubble(messages[messages.length - 1 - back]);
                        },
                      ),
              ),
              if (messages.isNotEmpty)
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    children: [
                      for (final (_, question) in _quickQuestions)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          child: ActionChip(
                            label: Text(question.of(context)),
                            onPressed: busy
                                ? null
                                : () => _send(question.of(context)),
                          ),
                        ),
                    ],
                  ),
                ),
              _input(context, busy),
            ],
          ),
        ),
      );
    },
  );

  Widget _input(BuildContext context, bool busy) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.md,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('chatInput'),
            controller: _text,
            minLines: 1,
            maxLines: 4,
            maxLength: 500,
            textInputAction: TextInputAction.send,
            onSubmitted: _send,
            decoration: InputDecoration(
              counterText: '',
              hintText: context.tr(
                'Ask about water safety…',
                'اسأل عن السلامة المائية…',
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        IconButton.filled(
          key: const ValueKey('chatSend'),
          tooltip: context.tr('Send', 'إرسال'),
          style: IconButton.styleFrom(minimumSize: const Size.square(52)),
          onPressed: busy ? null : () => _send(_text.text),
          icon: const Icon(Icons.send_rounded),
        ),
      ],
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onAsk});

  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          const IconTile(Icons.auto_awesome, size: 64),
          const SizedBox(height: AppSpacing.md),
          Text(
            context.tr('SAVER AI Assistant', 'مساعد SAVER الذكي'),
            style: theme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            context.tr(
              'Swimming, pool safety and rescue, in English or Arabic. In an '
                  'emergency, call for help first.',
              'السباحة وسلامة المسابح والإنقاذ، بالعربية أو الإنجليزية. في '
                  'الطوارئ اتصل بالإسعاف أولاً.',
            ),
            textAlign: TextAlign.center,
            style: theme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final (icon, question) in _quickQuestions)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Card(
                child: LinkTile(
                  icon: icon,
                  title: question.of(context),
                  onTap: () => onAsk(question.of(context)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message);

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final mine = message.author == ChatAuthor.user;
    final offline = message.author == ChatAuthor.offline;
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: mine ? palette.accent : palette.surface,
          border: mine ? null : Border.all(color: palette.border),
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(AppRadius.card),
            topEnd: const Radius.circular(AppRadius.card),
            bottomStart: Radius.circular(mine ? AppRadius.card : 4),
            bottomEnd: Radius.circular(mine ? 4 : AppRadius.card),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              message.text,
              // By the message's own language, not the interface's.
              textDirection: message.isArabic
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              style: TextStyle(
                color: mine ? palette.onAccent : palette.textPrimary,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            if (!mine) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    offline ? Icons.cloud_off : Icons.auto_awesome,
                    size: 14,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      offline
                          ? context.tr(
                              'Assistant is currently using offline safety guide',
                              'المساعد يعمل حالياً بالوضع المحلي',
                            )
                          : context.tr(
                              'SAVER AI Assistant · check important advice',
                              'مساعد SAVER الذكي · تحقق من النصائح المهمة',
                            ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            context.tr('Thinking…', 'يفكر…'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}
