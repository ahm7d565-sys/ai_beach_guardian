import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../models/input_source.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';
import 'telemetry_hud.dart';

/// Shown instead of video for a source that cannot be decoded yet. It must be
/// unmistakable that nothing is being monitored.
class SourceStandby extends StatelessWidget {
  const SourceStandby({
    super.key,
    required this.source,
    required this.url,
    required this.onOpenSources,
  });

  final InputSource source;
  final String url;
  final VoidCallback onOpenSources;

  @override
  Widget build(BuildContext context) {
    final status = streamUrlStatus(source, url);
    final drone = source == InputSource.drone;
    return SingleChildScrollView(
      // Clear of the HUD pill above.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        72,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        children: [
          Icon(
            drone ? Icons.flight : Icons.videocam_off,
            size: 48,
            color: context.palette.neutral,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            context.tr('NOT MONITORING', 'لا توجد مراقبة'),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: context.palette.warning),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            context.tr(
              '${source.title}: live stream decoding is not available yet, so '
                  'no swimmer is being watched.',
              '${source.label(context)}: فك ترميز البث المباشر غير متاح بعد، لذلك لا يُراقَب أي سبّاح.',
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          StatusBadge(
            label: status.text(context),
            color: status == StreamUrlStatus.invalid
                ? context.palette.alarm
                : context.palette.neutral,
          ),
          if (status == StreamUrlStatus.saved) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(redactUrl(url), style: Theme.of(context).textTheme.bodySmall),
          ],
          if (drone) ...[const SizedBox(height: AppSpacing.lg), TelemetryHud()],
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: onOpenSources,
            icon: const Icon(Icons.swap_horiz),
            label: Text(context.tr('Change source', 'تغيير المصدر')),
          ),
        ],
      ),
    );
  }
}
