import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../theme/app_theme.dart';

const String kDroneStandby = 'Standby — Ready for Drone Link';

/// Placeholder drone telemetry. No values are shown until a link exists.
class TelemetryHud extends StatelessWidget {
  const TelemetryHud({super.key});

  static const _items = [
    (Icons.battery_unknown, Bilingual('Battery', 'البطارية')),
    (Icons.height, Bilingual('Altitude', 'الارتفاع')),
    (Icons.signal_cellular_off, Bilingual('Signal', 'الإشارة')),
    (Icons.gps_off, Bilingual('GPS', 'GPS')),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth - AppSpacing.sm) / 2;
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final (icon, label) in _items)
            Container(
              width: width,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.palette.surfaceHigh,
                border: Border.all(color: context.palette.border),
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 16, color: context.palette.neutral),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          label.of(context),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    context.tr(kDroneStandby, 'استعداد — جاهز للربط بالدرون'),
                    style: TextStyle(
                      color: context.palette.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
