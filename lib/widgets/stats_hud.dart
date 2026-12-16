import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../theme/app_theme.dart';

/// ESP32 status shown until Stage 3 connects real hardware.
const String kEsp32Status = 'Offline / Ready';

/// A short notice under the top bar, e.g. why alerts are off. Never takes taps.
class HudNotice extends StatelessWidget {
  const HudNotice({
    super.key,
    required this.text,
    this.arabic,
    required this.color,
  });

  final String text;

  /// [text] in Arabic, for things worth translating.
  final String? arabic;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.scrim,
        border: Border.all(color: color.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          context.tr(text, arabic ?? text),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}
