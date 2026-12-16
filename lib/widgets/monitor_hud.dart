import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n/l10n.dart';
import '../services/drowning_filter.dart' show AlertLevel;
import '../services/guardian_monitor.dart';
import '../theme/app_theme.dart';
import 'command_ui.dart';
import 'stats_hud.dart' show HudNotice, kEsp32Status;

/// What the top status badge says.
enum MonitorStatus {
  /// Nothing is being analyzed: no picture, or another screen is in front.
  offline('NOT MONITORING', 'لا توجد مراقبة', AppColors.standby),

  /// Frames are analyzed, but no pool is in view: alarms are blocked.
  standby('STANDBY', 'استعداد', AppColors.standby),

  /// The startup grace period.
  starting('STABILISING', 'جارٍ التثبيت', AppColors.standby),

  /// Frames are analyzed, but there is neither a hand-drawn zone nor, with the
  /// water check off, an automatic one.
  alertsOff('ALERTS OFF', 'التنبيهات متوقفة', AppColors.standby),
  safe('MONITORING · SAFE', 'مراقبة · آمن', AppColors.safe),
  warning('WARNING', 'تحذير', AppColors.warning),
  alarm('DROWNING ALERT', 'إنذار غرق', AppColors.alarm);

  const MonitorStatus(this.label, this.arabic, this.color);

  final String label;
  final String arabic;
  final Color color;

  bool get isLive => this == safe || this == warning || this == alarm;

  String text(BuildContext context) => context.tr(label, arabic);
}

/// The state of a source whose frames are being analyzed.
MonitorStatus monitorStatus(MonitorSnapshot snapshot) =>
    snapshot.level == AlertLevel.alarm
    ? MonitorStatus.alarm
    : snapshot.graceSeconds > 0
    ? MonitorStatus.starting
    : !snapshot.poolDetected
    ? MonitorStatus.standby
    : !snapshot.maskActive
    ? MonitorStatus.alertsOff
    : snapshot.level == AlertLevel.warning
    ? MonitorStatus.warning
    : MonitorStatus.safe;

/// The one line under the top bar that explains the state, if it needs any.
Widget? monitorNotice(MonitorSnapshot snapshot, {required bool personNet}) {
  final seconds = snapshot.graceSeconds.ceil();
  final (String, String, Color)? line = snapshot.graceSeconds > 0
      ? (
          'Stabilising · alarms start in $seconds s',
          'جارٍ التثبيت · تبدأ الإنذارات خلال $seconds ث',
          AppColors.standby,
        )
      : !snapshot.poolDetected
      ? (
          'No pool detected · alarms are blocked',
          'لا يظهر مسبح · الإنذارات متوقفة',
          AppColors.standby,
        )
      : !snapshot.maskActive
      ? (
          'The water check is off: draw a pool zone',
          'فحص الماء متوقف: ارسم منطقة المسبح',
          AppColors.warning,
        )
      : !personNet
      ? (
          'Human check unavailable · alarms are blocked',
          'التحقق من الأشخاص غير متاح · الإنذارات متوقفة',
          AppColors.warning,
        )
      : snapshot.dismissal != null
      ? (
          'AI check: no danger. ${snapshot.dismissal!.reason}',
          // The AI's sentence is English: on its own line, isolated.
          'فحص الذكاء الاصطناعي: لا يوجد خطر\n'
              '\u2066${snapshot.dismissal!.reason}\u2069',
          AppColors.safe,
        )
      : snapshot.missing.isNotEmpty
      ? (
          'Missing: ${snapshot.missing.length}',
          'مفقودون: ${snapshot.missing.length}',
          AppColors.warning,
        )
      : null;
  return line == null
      ? null
      : HudNotice(text: line.$1, arabic: line.$2, color: line.$3);
}

/// What the dashboard shows of the live monitor.
@immutable
class LiveSummary {
  const LiveSummary({this.status = MonitorStatus.offline, this.swimmers});

  final MonitorStatus status;
  final int? swimmers;

  @override
  bool operator ==(Object other) =>
      other is LiveSummary &&
      other.status == status &&
      other.swimmers == swimmers;

  @override
  int get hashCode => Object.hash(status, swimmers);
}

/// The floating bar across the top of the video: live status with a radar
/// pulse, swimmer count, source and settings. Takes taps only on its buttons.
class MonitorTopBar extends StatelessWidget {
  const MonitorTopBar({
    super.key,
    required this.status,
    required this.source,
    this.swimmers,
    this.onUnmute,
    this.onSettings,
    this.leading,
  });

  final MonitorStatus status;
  final String source;

  /// Null while nothing is counted.
  final int? swimmers;

  /// Set while Level 2 alarms are silent: shows a button that turns the sound
  /// back on.
  final VoidCallback? onUnmute;
  final VoidCallback? onSettings;

  /// E.g. a back button.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => GlassPanel(
    radius: AppRadius.pill,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.xs,
      AppSpacing.xs,
    ),
    borderColor: status == MonitorStatus.alarm
        ? AppColors.alarm
        : AppColors.glassBorder,
    child: LayoutBuilder(
      builder: (context, constraints) {
        // The source chip is the first to go: the status is never cut off.
        final room =
            constraints.maxWidth -
            (leading == null ? 0 : 48) -
            (onUnmute == null ? 0 : 40);
        return Row(
          children: [
            ?leading,
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    flex: 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _StatusBadge(status: status),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  HudChip(icon: Icons.pool, label: '${swimmers ?? '–'}'),
                  if (room >= 370) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      flex: 2,
                      child: HudChip(
                        icon: Icons.videocam_outlined,
                        label: source,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onUnmute != null)
              IconButton(
                key: const ValueKey('mutedChip'),
                tooltip: context.tr(
                  'Alarm sound is off. Tap to turn it on',
                  'صوت الإنذار متوقف. المس لتشغيله',
                ),
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.black,
                ),
                iconSize: 18,
                onPressed: onUnmute,
                icon: const Icon(Icons.volume_off),
              ),
            if (onSettings != null)
              IconButton(
                tooltip: context.tr('Settings', 'الإعدادات'),
                visualDensity: VisualDensity.compact,
                onPressed: onSettings,
                icon: const Icon(Icons.tune, color: AppColors.textSecondary),
              ),
          ],
        );
      },
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final MonitorStatus status;

  @override
  Widget build(BuildContext context) {
    final live = status.isLive;
    // Solid: it has to stand out from the red alarm vignette behind it.
    final solid = status == MonitorStatus.alarm;
    final foreground = solid ? Colors.white : status.color;
    return Semantics(
      liveRegion: true,
      label: context.tr('Status: ${status.label}', 'الحالة: ${status.arabic}'),
      child: AnimatedContainer(
        duration: AppMotion.medium,
        curve: AppMotion.curve,
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
        decoration: BoxDecoration(
          color: solid ? status.color : status.color.withValues(alpha: 0.16),
          border: Border.all(color: status.color.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulsingDot(
              color: foreground,
              active: live,
              size: 9,
              period: status == MonitorStatus.alarm
                  ? const Duration(milliseconds: 700)
                  : const Duration(milliseconds: 1800),
            ),
            Text(
              status.text(context),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: foreground,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: context.tracking(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The compact performance pill: FPS, inference time and model. Tapping it
/// shows the [details] lines.
class PerfPill extends StatefulWidget {
  const PerfPill({
    super.key,
    required this.model,
    this.fps,
    this.inferenceMs,
    this.stages,
    this.details = const [],
  });

  final String model;
  final double? fps;

  /// Milliseconds per frame, shown beside the FPS.
  final int? inferenceMs;

  /// The per-stage breakdown, as one short line (see `StageTimes.compact`).
  final String? stages;
  final List<String> details;

  @override
  State<PerfPill> createState() => _PerfPillState();
}

class _PerfPillState extends State<PerfPill> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final fps = widget.fps;
    final ms = widget.inferenceMs;
    // A technical read-out: English and left to right in both languages.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GestureDetector(
        onTap: () => setState(() => _expanded = !_expanded),
        child: GlassPanel(
          blur: false,
          radius: AppRadius.control,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: DefaultTextStyle.merge(
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: AnimatedSize(
              duration: AppMotion.medium,
              curve: AppMotion.curve,
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.speed,
                        size: 13,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text('${fps?.toStringAsFixed(1) ?? '–'} FPS'),
                      const _Separator(),
                      Text('${ms ?? '–'} ms'),
                      const _Separator(),
                      Text(
                        widget.model,
                        style: const TextStyle(color: AppColors.accent),
                      ),
                    ],
                  ),
                  if (widget.stages case final stages?)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        stages,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  if (_expanded)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        [...widget.details, 'ESP32: $kEsp32Status'].join('\n'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                          height: 1.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 6),
    child: Text('·', style: TextStyle(color: AppColors.textSecondary)),
  );
}

/// One button of the [QuickDock].
class DockAction {
  const DockAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.color,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Tinted: the feature is on.
  final bool selected;

  /// Overrides the accent of a selected or [filled] button.
  final Color? color;

  /// Drawn as a solid button (the emergency action).
  final bool filled;
}

/// The floating quick-action dock: across the bottom, or down the side in
/// landscape ([vertical]).
class QuickDock extends StatelessWidget {
  const QuickDock({
    super.key,
    required this.actions,
    this.vertical = false,
    this.haptics = true,
  });

  final List<DockAction> actions;
  final bool vertical;
  final bool haptics;

  @override
  Widget build(BuildContext context) {
    final buttons = [
      for (final action in actions) _DockButton(action, haptics: haptics),
    ];
    return GlassPanel(
      radius: AppRadius.card + 4,
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: vertical
          ? SizedBox(
              width: 72,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: buttons,
                ),
              ),
            )
          : Row(children: [for (final b in buttons) Expanded(child: b)]),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton(this.action, {required this.haptics});

  final DockAction action;
  final bool haptics;

  @override
  Widget build(BuildContext context) {
    final enabled = action.onPressed != null;
    final tint = action.color ?? AppColors.accent;
    final foreground = !enabled
        ? AppColors.neutral.withValues(alpha: 0.6)
        : action.filled
        ? Colors.white
        : action.selected
        ? tint
        : AppColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: PressableScale(
        enabled: enabled,
        child: Tooltip(
          message: action.label,
          child: Material(
            color: action.filled && enabled
                ? tint
                : action.selected
                ? tint.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.control),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled
                  ? () {
                      if (haptics) HapticFeedback.selectionClick();
                      action.onPressed!();
                    }
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 2,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: AppMotion.fast,
                      child: Icon(
                        action.icon,
                        key: ValueKey(action.icon),
                        color: foreground,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 3),
                    // Shrinks rather than losing letters.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        action.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
