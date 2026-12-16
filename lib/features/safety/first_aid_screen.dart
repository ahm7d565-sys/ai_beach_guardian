import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import '../../widgets/cpr_metronome.dart';
import '../../widgets/emergency_sheet.dart';

/// One step of the drowning rescue.
typedef _Step = ({IconData icon, Bilingual title, Bilingual text});

const List<_Step> _steps = [
  (
    icon: Icons.call,
    title: Bilingual('Call emergency', 'اتصل بالطوارئ'),
    text: Bilingual(
      'Shout for help and get someone to call. Reach or throw something that '
          'floats; go in only if you are trained.',
      'اطلب المساعدة وكلّف شخصاً بالاتصال. مدّ أو ارمِ شيئاً يطفو، ولا تنزل '
          'الماء إلا إذا كنت مدرباً.',
    ),
  ),
  (
    icon: Icons.hearing,
    title: Bilingual('Check breathing', 'تحقق من التنفس'),
    text: Bilingual(
      'On a firm, flat surface: tap and shout, tilt the head back, lift the '
          'chin. Look, listen and feel for no more than 10 seconds. Gasping is '
          'not normal breathing.',
      'على سطح صلب ومستوٍ: اربت عليه ونادِه، أمِل الرأس للخلف وارفع الذقن. '
          'انظر واستمع وتحسس لمدة لا تزيد على 10 ثوانٍ. الشهقات ليست تنفساً '
          'طبيعياً.',
    ),
  ),
  (
    icon: Icons.air,
    title: Bilingual('5 rescue breaths', '5 أنفاس إنقاذ'),
    text: Bilingual(
      'Not breathing normally: pinch the nose, seal the mouth and breathe in '
          'for 1 second each, until the chest rises. For a baby, cover mouth '
          'and nose.',
      'إذا لم يتنفس طبيعياً: أغلق الأنف، أطبق على الفم وانفخ ثانية واحدة لكل '
          'نفَس حتى يرتفع الصدر. للرضيع غطِّ الفم والأنف معاً.',
    ),
  ),
  (
    icon: Icons.favorite,
    title: Bilingual('30 chest compressions', '30 ضغطة على الصدر'),
    text: Bilingual(
      'Middle of the chest, hard and fast: 5 to 6 cm deep for an adult, about '
          'one third of the chest for a child. Then 2 breaths, and repeat '
          '30 : 2. Follow the pulse below.',
      'في منتصف الصدر بقوة وسرعة: 5–6 سم للبالغ، ونحو ثلث عمق الصدر للطفل. ثم '
          'نفَسان، وكرر 30 : 2. اتبع النبض في الأسفل.',
    ),
  ),
  (
    icon: Icons.volunteer_activism,
    title: Bilingual('Do not stop', 'لا تتوقف'),
    text: Bilingual(
      'Go on until they breathe, help takes over, or an AED tells you to pause. '
          'Once they breathe, lay them on their side and keep them warm.',
      'استمر حتى يتنفس، أو يتولى المسعفون الأمر، أو يطلب جهاز الصدمات التوقف. '
          'إذا عاد التنفس فضعه على جانبه وأبقِه دافئاً.',
    ),
  ),
];

/// The emergency guide: a checklist for a rescue, with the CPR pulse. Nothing
/// on it needs a network.
class FirstAidScreen extends StatefulWidget {
  const FirstAidScreen({super.key});

  @override
  State<FirstAidScreen> createState() => _FirstAidScreenState();
}

class _FirstAidScreenState extends State<FirstAidScreen> {
  final Set<int> _done = {};

  /// The first step that is not ticked off.
  int get _current =>
      [for (var i = 0; i < _steps.length; i++) i]
          .where((i) => !_done.contains(i))
          .firstOrNull ??
      _steps.length;

  void _toggle(int step) => setState(
    () => _done.contains(step) ? _done.remove(step) : _done.add(step),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Emergency First Aid', 'الإسعافات الأولية')),
      actions: [
        TextButton(
          onPressed: _done.isEmpty ? null : () => setState(_done.clear),
          child: Text(context.tr('Start over', 'من البداية')),
        ),
      ],
    ),
    body: SafeArea(
      child: PageBody(
        children: [
          const EmergencyCallButtons(),
          const SizedBox(height: AppSpacing.lg),
          for (final (i, step) in _steps.indexed) ...[
            _StepCard(
              number: i + 1,
              step: step,
              done: _done.contains(i),
              current: i == _current,
              onTap: () => _toggle(i),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.sm),
          const CprMetronome(),
          const SizedBox(height: AppSpacing.lg),
          Text(
            context.tr(
              'General guidance for drowning. It does not replace certified '
                  'training or the instructions of the emergency operator. '
                  'Everyone who nearly drowned needs a medical check.',
              'إرشاد عام لحالات الغرق، ولا يغني عن التدريب المعتمد أو تعليمات '
                  'موظف الطوارئ. كل من تعرض للغرق يحتاج إلى فحص طبي.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.step,
    required this.done,
    required this.current,
    required this.onTap,
  });

  final int number;
  final _Step step;
  final bool done;

  /// The step to do now.
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final color = done
        ? palette.safe
        : current
        ? palette.alarm
        : palette.textSecondary;
    return Semantics(
      button: true,
      checked: done,
      child: AnimatedOpacity(
        duration: AppMotion.medium,
        opacity: done ? 0.65 : 1,
        child: Card(
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: current ? palette.alarm : palette.border,
              width: current ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: InkWell(
            key: ValueKey('step$number'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: color.withValues(alpha: 0.15),
                    foregroundColor: color,
                    child: done
                        ? const Icon(Icons.check)
                        : Text(
                            '$number',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step.title.of(context),
                          style: theme.titleMedium?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(step.text.of(context), style: theme.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(step.icon, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
