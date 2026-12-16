import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import '../../models/incident.dart';
import '../../state/incident_log.dart';
import '../../widgets/rescue_assistant.dart';
import '../sync/cloud_sync.dart';
import 'incident_card.dart';

enum SafetySection { incidents, assistant }

/// The Safety tab: first aid, the incident history and the offline rescue
/// assistant.
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({
    super.key,
    required this.log,
    required this.section,
    required this.onSectionChanged,
    this.sync,
    this.onFirstAid,
  });

  final IncidentLog log;

  /// Adds the account's incidents from other phones. Null shows only [log].
  final CloudSync? sync;
  final SafetySection section;
  final ValueChanged<SafetySection> onSectionChanged;
  final VoidCallback? onFirstAid;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('Safety & History', 'السجل والإسعاف')),
      actions: [
        if (section == SafetySection.incidents)
          ListenableBuilder(
            listenable: Listenable.merge([log, sync]),
            builder: (context, _) => IconButton(
              tooltip: context.tr('Clear history', 'مسح السجل'),
              onPressed: _incidents.isEmpty
                  ? null
                  : () => _confirmClear(context),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (onFirstAid case final open?) ...[
                    _FirstAidButton(onPressed: open),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  SegmentedButton<SafetySection>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: SafetySection.incidents,
                        label: Text(context.tr('Incidents', 'الحوادث')),
                      ),
                      ButtonSegment(
                        value: SafetySection.assistant,
                        label: Text(
                          context.tr('Rescue Assistant', 'مساعد الإنقاذ'),
                        ),
                      ),
                    ],
                    selected: {section},
                    onSelectionChanged: (s) => onSectionChanged(s.single),
                  ),
                ],
              ),
            ),
            Expanded(
              child: section == SafetySection.assistant
                  ? const RescueAssistant()
                  : ListenableBuilder(
                      listenable: Listenable.merge([log, sync]),
                      builder: (context, _) => _timeline(context),
                    ),
            ),
          ],
        ),
      ),
    ),
  );

  List<Incident> get _incidents => sync?.incidents ?? log.entries;

  Widget _timeline(BuildContext context) {
    final entries = _incidents;
    if (entries.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              IconTile(
                Icons.verified_user_outlined,
                size: 64,
                color: context.palette.safe,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                context.tr(
                  'No incidents.\nEvery drowning alarm is recorded here.',
                  'لا توجد حوادث.\nيُسجَّل هنا كل إنذار غرق.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textSecondary),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, i) =>
          IncidentCard(entries[i], log: log, key: ValueKey(entries[i].id)),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final synced = _incidents.any((e) => e.synced);
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Clear the history?', 'مسح السجل؟')),
        content: Text(
          synced
              ? context.tr(
                  'All entries and their pictures are deleted permanently, '
                      'also from your cloud account.',
                  'تُحذف كل الحوادث وصورها نهائياً، ومن حسابك السحابي أيضاً.',
                )
              : context.tr(
                  'All entries and their pictures are deleted permanently.',
                  'تُحذف كل الحوادث وصورها نهائياً.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.alarm,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Clear', 'مسح')),
          ),
        ],
      ),
    );
    if (clear ?? false) await (sync?.clearHistory() ?? log.clear());
  }
}

class _FirstAidButton extends StatelessWidget {
  const _FirstAidButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const ValueKey('openFirstAid'),
    style: FilledButton.styleFrom(
      backgroundColor: context.palette.alarm,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    onPressed: onPressed,
    child: Row(
      children: [
        const Icon(Icons.medical_services, size: 32),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('Emergency first aid & CPR', 'الإسعاف والإنعاش'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                context.tr(
                  'Step by step, works offline',
                  'خطوة بخطوة، يعمل دون إنترنت',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}
