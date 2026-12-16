import 'package:flutter/material.dart';

import '../../core/l10n/engine_labels.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../models/incident.dart';
import '../../services/verification.dart';
import '../../state/incident_log.dart';
import '../../widgets/command_ui.dart';
import '../../widgets/status_badge.dart';

/// `2026-12-01 14:05:09`
String formatIncidentTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// One alarm: when, what triggered it, who confirmed it and whether it has
/// been acknowledged, with its picture.
class IncidentCard extends StatelessWidget {
  const IncidentCard(this.incident, {super.key, required this.log});

  final Incident incident;
  final IncidentLog log;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final ai = incident.verifiedBy == VerifiedBy.ai;
    final score = incident.drowningScore;
    final confidence = incident.verifiedConfidence;
    final reason = verificationReason(
      context,
      incident.verifiedBy,
      incident.verifiedReason,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Thumbnail(incident: incident, log: log),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        incident.reason.trigger(context),
                        style: theme.titleMedium?.copyWith(
                          color: palette.alarm,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatIncidentTime(incident.time.toLocal()),
                        textDirection: TextDirection.ltr,
                        style: theme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        [
                          context.tr(
                            'Swimmer #${incident.trackId}',
                            'السبّاح رقم ${incident.trackId}',
                          ),
                          sourceLabel(context, incident.source),
                          if (score > 0)
                            context.tr(
                              'score ${(score * 100).round()}%',
                              'النتيجة ${(score * 100).round()}%',
                            ),
                        ].join(' · '),
                        style: theme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  label: incident.status.text(context),
                  color: incident.status == IncidentStatus.active
                      ? palette.alarm
                      : palette.safe,
                ),
                HudChip(
                  icon: ai ? Icons.verified_outlined : Icons.phone_android,
                  label: [
                    incident.verifiedBy.text(context),
                    if (confidence != null) '${(confidence * 100).round()}%',
                  ].join(' · '),
                  color: ai ? palette.accent : palette.textSecondary,
                  outline: ai ? palette.accent : null,
                ),
                if (incident.synced)
                  HudChip(
                    icon: Icons.cloud_done_outlined,
                    label: context.tr('Synced', 'متزامن'),
                    color: palette.textSecondary,
                  ),
              ],
            ),
            if (reason.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                reason,
                textDirection: directionOf(reason),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.incident, required this.log});

  final Incident incident;
  final IncidentLog log;

  @override
  Widget build(BuildContext context) {
    final file = log.thumbnailFile(incident);
    final neutral = context.palette.neutral;
    return SizedBox.square(
      dimension: 84,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: ColoredBox(
          color: context.palette.surfaceHigh,
          child: file == null
              // From another phone, or the picture could not be taken.
              ? Icon(Icons.pool, color: neutral)
              : GestureDetector(
                  onTap: () => _enlarge(context),
                  child: Image.file(
                    file,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Icon(Icons.broken_image, color: neutral),
                  ),
                ),
        ),
      ),
    );
  }

  /// The whole frame, with the swimmer's position marked.
  void _enlarge(BuildContext context) {
    final picture = log.thumbnailFile(incident);
    if (picture == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: InteractiveViewer(
            maxScale: 6,
            child: Stack(
              // Picture coordinates do not mirror in Arabic.
              textDirection: TextDirection.ltr,
              children: [
                // The stack takes the picture's size, so the box lines up.
                Image.file(picture, width: 640, fit: BoxFit.contain),
                if (incident.box case final box?)
                  Positioned.fill(
                    child: CustomPaint(painter: _BoxPainter(box)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlines [box], which is normalized to the picture.
class _BoxPainter extends CustomPainter {
  _BoxPainter(this.box);

  final Rect box;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Rect.fromLTRB(
      box.left * size.width,
      box.top * size.height,
      box.right * size.width,
      box.bottom * size.height,
    ),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.alarm,
  );

  @override
  bool shouldRepaint(_BoxPainter oldDelegate) => oldDelegate.box != box;
}
