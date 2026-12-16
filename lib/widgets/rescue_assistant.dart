import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../models/first_aid_guide.dart';
import '../theme/app_theme.dart';
import 'cpr_metronome.dart';

/// The offline, rule-based first-aid helper of the Safety tab.
class RescueAssistant extends StatefulWidget {
  const RescueAssistant({super.key});

  @override
  State<RescueAssistant> createState() => _RescueAssistantState();
}

class _RescueAssistantState extends State<RescueAssistant> {
  final TextEditingController _query = TextEditingController();
  GuideTopic? _topic;

  /// The last typed question matched nothing.
  bool _unmatched = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _show(GuideTopic topic) => setState(() {
    _topic = topic;
    _unmatched = false;
  });

  void _ask() {
    final text = _query.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _topic = matchTopic(text);
      _unmatched = _topic == null;
    });
  }

  // Not a lazy list: scrolling must not dispose a running metronome.
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.xl,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _ask(),
          decoration: InputDecoration(
            hintText: context.tr('Ask about first aid…', 'اسأل عن الإسعاف…'),
            suffixIcon: IconButton(
              tooltip: context.tr('Search', 'بحث'),
              onPressed: _ask,
              icon: const Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            for (final topic in quickTopics)
              ChoiceChip(
                label: Text(topic.chipLabel(_language(context))),
                selected: _topic == topic,
                onSelected: (_) => _show(topic),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _answerCard(context),
        const SizedBox(height: AppSpacing.md),
        const CprMetronome(),
      ],
    ),
  );

  static GuideLanguage _language(BuildContext context) =>
      context.isArabic ? GuideLanguage.arabic : GuideLanguage.english;

  Widget _answerCard(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final answer = _topic?.answer(_language(context));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: answer == null
            ? Text(_hint(context))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(answer.title, style: theme.titleLarge),
                  for (final (i, step) in answer.steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.md),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}.',
                            style: TextStyle(
                              color: palette.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: Text(step, style: theme.bodyLarge)),
                        ],
                      ),
                    ),
                  if (answer.note case final note?)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.lg),
                      child: Text(
                        note,
                        style: TextStyle(color: palette.warning),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    context.tr(
                      'General guidance, not a substitute for certified '
                          'training or the emergency operator.',
                      'إرشاد عام، ولا يغني عن تدريب معتمد أو تعليمات الطوارئ.',
                    ),
                    style: theme.bodySmall,
                  ),
                ],
              ),
      ),
    );
  }

  String _hint(BuildContext context) => _unmatched
      ? context.tr(
          'I did not understand that. Pick a button above. If someone is not '
              'breathing, call for help and start CPR.',
          'لم أفهم السؤال. اختر أحد الأزرار في الأعلى. إذا كان المصاب لا يتنفس '
              'فاتصل بالطوارئ وابدأ الإنعاش.',
        )
      : context.tr(
          'Pick a topic above or type a question. Works offline.',
          'اختر موضوعاً من الأعلى أو اكتب سؤالك. يعمل دون إنترنت.',
        );
}
