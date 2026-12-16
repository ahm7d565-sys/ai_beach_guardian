import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/l10n/l10n.dart';
import '../theme/app_theme.dart';

/// A frosted panel for chrome that floats over the video. The blur is costly
/// over a live texture, so it is used only for the top bar and the dock.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.card,
    this.padding = const EdgeInsets.all(AppSpacing.sm),
    this.borderColor = AppColors.glassBorder,
    this.blur = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color borderColor;

  /// Off for panels that are repainted often or stacked.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: blur ? AppColors.glass : AppColors.scrim,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Padding(padding: padding, child: child),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: blur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: panel,
            )
          : panel,
    );
  }
}

/// Shown in the middle of the monitor when there is no picture.
class MonitorMessage extends StatelessWidget {
  const MonitorMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 96, AppSpacing.xl, 112),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.standby),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.lg),
            action!,
          ],
        ],
      ),
    ),
  );
}

/// Shrinks its child slightly while pressed, for a tactile feel. Takes no taps
/// itself: the child's own button does.
class PressableScale extends StatefulWidget {
  const PressableScale({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  void _set(bool down) {
    if (!widget.enabled || down == _down) return;
    setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.92 : 1,
      duration: AppMotion.fast,
      curve: AppMotion.curve,
      child: widget.child,
    ),
  );
}

/// A status dot. While [active], a radar ring keeps expanding out of it.
class PulsingDot extends StatefulWidget {
  const PulsingDot({
    super.key,
    required this.color,
    this.active = true,
    this.size = 10,
    this.period = const Duration(milliseconds: 1600),
  });

  final Color color;
  final bool active;
  final double size;
  final Duration period;

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PulsingDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) _ring.duration = widget.period;
    _sync();
  }

  void _sync() {
    if (widget.active && !_ring.isAnimating) {
      _ring.repeat();
    } else if (!widget.active && _ring.isAnimating) {
      _ring
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size * 2.4,
    child: AnimatedBuilder(
      animation: _ring,
      builder: (context, _) {
        final t = _ring.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (widget.active)
              Container(
                width: widget.size * (1 + 1.4 * t),
                height: widget.size * (1 + 1.4 * t),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.45 * (1 - t)),
                ),
              ),
            AnimatedContainer(
              duration: AppMotion.medium,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// A small rounded chip for the floating bars.
class HudChip extends StatelessWidget {
  const HudChip({
    super.key,
    required this.label,
    this.icon,
    this.color,
    this.outline,
  });

  final String label;
  final IconData? icon;

  /// The theme's text color unless given.
  final Color? color;

  /// Draws an outline in this color, to make the chip stand out.
  final Color? outline;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: AppMotion.medium,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: (outline ?? context.palette.surfaceHigh).withValues(
        alpha: outline == null ? 0.7 : 0.16,
      ),
      border: Border.all(color: outline ?? context.palette.border),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color ?? context.palette.textPrimary),
          const SizedBox(width: AppSpacing.xs),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color ?? context.palette.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

/// A bar whose thumb must be dragged to the end to confirm, so that a stray tap
/// can never trigger [onConfirmed].
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.color = AppColors.alarm,
    this.icon = Icons.chevron_right,
    this.haptics = true,
  });

  final String label;
  final VoidCallback onConfirmed;
  final Color color;
  final IconData icon;
  final bool haptics;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm>
    with SingleTickerProviderStateMixin {
  static const double _height = 60;

  /// Share of the track to cover before release confirms.
  static const double _threshold = 0.85;

  /// Thumb position, 0..1.
  late final AnimationController _position = AnimationController(
    vsync: this,
    duration: AppMotion.medium,
  );

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _release() {
    if (_position.value >= _threshold) {
      _position.value = 1;
      if (widget.haptics) HapticFeedback.mediumImpact();
      widget.onConfirmed();
      _position.value = 0;
    } else {
      _position.animateBack(0, curve: AppMotion.curve);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final travel = constraints.maxWidth - _height;
      // Slides from the start to the end of the line, so leftwards in Arabic.
      final direction = Directionality.of(context) == TextDirection.rtl
          ? -1
          : 1;
      return Semantics(
        button: true,
        label: widget.label,
        hint: context.tr('Slide to confirm', 'اسحب للتأكيد'),
        onTap: widget.onConfirmed,
        child: SizedBox(
          height: _height,
          child: AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final t = _position.value;
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: widget.color.withValues(alpha: 0.16 + 0.3 * t),
                        border: Border.all(
                          color: widget.color.withValues(alpha: 0.7),
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: _height * 0.8,
                    end: AppSpacing.md,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Opacity(
                        opacity: (1 - 1.6 * t).clamp(0, 1),
                        child: Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            letterSpacing: context.tracking(0.4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: travel * t,
                    top: 0,
                    bottom: 0,
                    child: GestureDetector(
                      key: const ValueKey('slideThumb'),
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) => _position.value +=
                          direction *
                          d.primaryDelta! /
                          (travel <= 0 ? 1 : travel),
                      onHorizontalDragEnd: (_) => _release(),
                      onHorizontalDragCancel: _release,
                      child: Container(
                        width: _height,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: widget.color.withValues(alpha: 0.6),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        child: Icon(widget.icon, color: widget.color, size: 30),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

/// A button that acts only after being held for [duration]; a fill shows the
/// progress. Guards actions that must not happen by accident.
class HoldToConfirm extends StatefulWidget {
  const HoldToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.icon,
    this.color,
    this.duration = const Duration(milliseconds: 1500),
    this.haptics = true,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onConfirmed;
  final IconData? icon;
  final Color? color;
  final Duration duration;
  final bool haptics;

  @override
  State<HoldToConfirm> createState() => _HoldToConfirmState();
}

class _HoldToConfirmState extends State<HoldToConfirm>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(vsync: this, duration: widget.duration)
        ..addStatusListener((status) {
          if (status != AnimationStatus.completed) return;
          if (widget.haptics) HapticFeedback.heavyImpact();
          widget.onConfirmed?.call();
          _hold.value = 0;
        });

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.onConfirmed == null) return;
    if (widget.haptics) HapticFeedback.selectionClick();
    _hold.forward(from: 0);
  }

  void _cancel() {
    if (_hold.isCompleted || _hold.value == 0) return;
    _hold.animateBack(0, duration: AppMotion.medium);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onConfirmed != null;
    final palette = context.palette;
    final color = enabled ? widget.color ?? palette.warning : palette.neutral;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      hint: context.tr('Press and hold to confirm', 'اضغط مطولاً للتأكيد'),
      child: GestureDetector(
        onTapDown: (_) => _start(),
        onTapUp: (_) => _cancel(),
        onTapCancel: _cancel,
        child: PressableScale(
          enabled: enabled,
          child: AnimatedBuilder(
            animation: _hold,
            builder: (context, _) => Container(
              height: 56,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                border: Border.all(color: color.withValues(alpha: 0.7)),
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: _hold.value,
                    heightFactor: 1,
                    child: ColoredBox(color: color.withValues(alpha: 0.4)),
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, color: color),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: enabled
                                  ? palette.textPrimary
                                  : palette.neutral,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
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
