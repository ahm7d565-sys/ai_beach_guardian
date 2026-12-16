import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../services/drowning_filter.dart';
import '../services/guardian_monitor.dart';
import '../services/verification.dart';
import '../state/rescue_net_controller.dart';
import '../theme/app_theme.dart';
import 'command_ui.dart';

/// Level 1: an amber banner that takes no taps. Level 2: a pulsing crimson
/// vignette around the video and a card that is dismissed only by sliding.
/// Draws nothing otherwise.
class AlertOverlay extends StatelessWidget {
  const AlertOverlay({
    super.key,
    required this.snapshot,
    required this.onAcknowledge,
    this.net,
    this.haptics = true,
    this.bottomInset = 0,
    this.onUnmute,
    this.onFirstAid,
  });

  /// Opens the first-aid guide from the alarm card. The alarm goes on.
  final VoidCallback? onFirstAid;

  /// Set while the alarm sound is off; offered on the alarm card.
  final VoidCallback? onUnmute;

  /// Shows the rescue net countdown. Null where alarms never move the net.
  final RescueNetController? net;

  final MonitorSnapshot snapshot;
  final VoidCallback onAcknowledge;

  /// Vibrate when an alarm is raised.
  final bool haptics;

  /// Room kept free at the bottom for the dock, below the warning banner.
  final double bottomInset;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: AppMotion.medium,
    switchInCurve: AppMotion.curve,
    child: switch (snapshot.level) {
      AlertLevel.none => const SizedBox.expand(key: ValueKey('none')),
      AlertLevel.warning => IgnorePointer(
        key: const ValueKey('warning'),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: _WarningBanner(
              text: snapshot.pending.isNotEmpty
                  ? context.tr(
                      'Possible drowning: verifying with AI…',
                      'احتمال غرق: جارٍ التحقق بالذكاء الاصطناعي…',
                    )
                  : context.tr(
                      'WARNING: swimmer #${snapshot.warning!.id} '
                          '${snapshot.warning!.status}',
                      'تحذير: السبّاح رقم ${snapshot.warning!.id} '
                          '${arabicStatus(snapshot.warning!.status)}',
                    ),
              verifying: snapshot.pending.isNotEmpty,
            ),
          ),
        ),
      ),
      AlertLevel.alarm => _AlarmScreen(
        key: const ValueKey('alarm'),
        alarms: snapshot.alarms,
        onAcknowledge: onAcknowledge,
        net: net,
        haptics: haptics,
        onUnmute: onUnmute,
        onFirstAid: onFirstAid,
      ),
    },
  );
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.text, required this.verifying});

  final String text;
  final bool verifying;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.warning,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: [
          BoxShadow(
            color: AppColors.warning.withValues(alpha: 0.4),
            blurRadius: 16,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (verifying)
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.black,
                ),
              )
            else
              const Icon(Icons.warning_amber, color: Colors.black),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AlarmScreen extends StatefulWidget {
  const _AlarmScreen({
    super.key,
    required this.alarms,
    required this.onAcknowledge,
    required this.haptics,
    this.net,
    this.onUnmute,
    this.onFirstAid,
  });

  final VoidCallback? onUnmute;
  final VoidCallback? onFirstAid;

  final RescueNetController? net;

  final List<DrowningAlarm> alarms;
  final VoidCallback onAcknowledge;
  final bool haptics;

  @override
  State<_AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<_AlarmScreen>
    with SingleTickerProviderStateMixin {
  // Under 3 flashes per second, to stay clear of photosensitive triggers.
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _buzz();
  }

  @override
  void didUpdateWidget(_AlarmScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another swimmer joined the alarm.
    if (widget.alarms.length > oldWidget.alarms.length) _buzz();
  }

  void _buzz() {
    if (widget.haptics) HapticFeedback.heavyImpact();
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // The video stays visible in the middle, to locate the swimmer.
      IgnorePointer(
        child: AnimatedBuilder(
          animation: _flash,
          builder: (context, _) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 1.05,
                colors: [
                  Colors.transparent,
                  AppColors.alarm.withValues(alpha: 0.12 + 0.18 * _flash.value),
                  AppColors.alarm.withValues(alpha: 0.45 + 0.35 * _flash.value),
                ],
                stops: const [0.55, 0.8, 1],
              ),
              border: Border.all(
                color: AppColors.alarm.withValues(
                  alpha: 0.5 + 0.5 * _flash.value,
                ),
                width: 3,
              ),
            ),
          ),
        ),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        // Scrolls on short screens, starting with the slider in view.
        child: SingleChildScrollView(
          reverse: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              color: AppColors.alarmSurface.withValues(alpha: 0.94),
              shape: RoundedRectangleBorder(
                side: const BorderSide(color: AppColors.alarm, width: 1.5),
                borderRadius: BorderRadius.circular(AppRadius.card + 4),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PulsingDot(
                          color: AppColors.alarm,
                          period: const Duration(milliseconds: 700),
                          size: 12,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: Text(
                            context.tr('DROWNING ALARM', 'إنذار غرق'),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: context.tracking(1.2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final alarm in widget.alarms.take(4))
                      Text(
                        alarm.reason.explain(context, alarm.trackId),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    const SizedBox(height: AppSpacing.md),
                    VerificationBadge(widget.alarms.last.verification),
                    if (widget.onUnmute case final unmute?)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.warning,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: unmute,
                          icon: const Icon(Icons.volume_up),
                          label: Text(
                            context.tr(
                              'Sound is off · Turn on',
                              'الصوت متوقف · شغّله',
                            ),
                          ),
                        ),
                      ),
                    if (widget.net case final net?) _NetCountdown(net: net),
                    const SizedBox(height: AppSpacing.lg),
                    if (widget.onFirstAid case final firstAid?) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: firstAid,
                        icon: const Icon(Icons.medical_services_outlined),
                        label: Text(
                          context.tr('First aid & CPR', 'الإسعاف والإنعاش'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    SlideToConfirm(
                      label: context.tr(
                        'Slide to acknowledge',
                        'اسحب لتأكيد الاستلام',
                      ),
                      haptics: widget.haptics,
                      onConfirmed: widget.onAcknowledge,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Who confirmed the alarm, and why.
class VerificationBadge extends StatelessWidget {
  const VerificationBadge(this.verification, {super.key});

  final Verification verification;

  @override
  Widget build(BuildContext context) {
    final ai = verification.by == VerifiedBy.ai;
    final confidence = verification.confidence;
    final reason = verificationReason(
      context,
      verification.by,
      verification.reason,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HudChip(
          icon: ai ? Icons.verified_outlined : Icons.phone_android,
          label: [
            verification.by.text(context),
            if (confidence != null) '${(confidence * 100).round()}%',
          ].join(' · '),
          color: Colors.white,
          outline: ai ? AppColors.safe : AppColors.standby,
        ),
        if (reason.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            reason,
            textDirection: directionOf(reason),
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

/// The pending net raise with its cancel button. Cancelling leaves the alarm on.
class _NetCountdown extends StatelessWidget {
  const _NetCountdown({required this.net});

  final RescueNetController net;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: net,
    builder: (context, _) {
      final seconds = net.countdown;
      if (seconds == null) return const SizedBox.shrink();
      return Column(
        children: [
          const SizedBox(height: AppSpacing.md),
          Text(
            context.tr(
              'Rescue net rises in $seconds s (simulated)',
              'تُرفع شبكة الإنقاذ خلال $seconds ث (محاكاة)',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white),
              minimumSize: const Size(220, 48),
            ),
            onPressed: net.cancelCountdown,
            icon: const Icon(Icons.close),
            label: Text(context.tr('Cancel net raise', 'إلغاء رفع الشبكة')),
          ),
        ],
      );
    },
  );
}
