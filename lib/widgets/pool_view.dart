import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../services/detection.dart';
import '../services/guardian_monitor.dart';
import '../services/pool_zone.dart';
import 'command_ui.dart';
import 'pool_zone_layer.dart';
import 'skeleton_overlay.dart';
import 'track_overlay.dart';
import '../theme/app_theme.dart';

/// Everything drawn on top of a camera or video frame: tracked people, missing
/// swimmers and the pool zone. Must have the same aspect ratio as the frame.
class PoolOverlays extends StatelessWidget {
  const PoolOverlays({
    super.key,
    required this.snapshot,
    required this.zone,
    required this.landscape,
    required this.draft,
    required this.onDraftChanged,
    this.poses = const [],
    this.showSightings = true,
    this.showOutsideZone = false,
  });

  /// Whether untracked detections are drawn.
  final bool showSightings;

  /// Whether boxes outside the pool zone are drawn.
  final bool showOutsideZone;

  /// Everything the pose model found; only swimmers' skeletons are drawn.
  final List<PersonPose> poses;

  final MonitorSnapshot snapshot;
  final PoolZone zone;

  /// Orientation of the frame.
  final bool landscape;

  /// Polygon being edited, or null outside of edit mode.
  final List<Offset>? draft;
  final ValueChanged<List<Offset>> onDraftChanged;

  @override
  Widget build(BuildContext context) {
    final showSaved = zone.enabled && zone.landscape == landscape;
    return Stack(
      fit: StackFit.expand,
      children: [
        TrackOverlay(
          snapshot: snapshot,
          showSightings: showSightings,
          showOutsideZone: showOutsideZone,
        ),
        if (poses.isNotEmpty)
          SkeletonOverlay(poses: posesOfSwimmers(poses, snapshot.people)),
        PoolZoneLayer(
          points: draft ?? (showSaved ? zone.points : const []),
          onChanged: draft == null ? null : onDraftChanged,
        ),
      ],
    );
  }
}

/// Lays [child] out over the part of a camera preview that the analyzed frame
/// covers, so that boxes normalized to the frame line up with the picture.
///
/// The preview and the image stream are separate crops of the same sensor and
/// need not have the same aspect ratio (for example 16:9 preview, 4:3 stream).
/// Both span the sensor's long side, so the long sides are matched and the
/// other axis is centred; whatever falls outside the preview is clipped. When
/// the ratios agree this changes nothing.
class FrameFit extends StatelessWidget {
  const FrameFit({
    super.key,
    required this.frameAspectRatio,
    required this.child,
  });

  /// Width / height of the upright analyzed frame, or null while unknown.
  final double? frameAspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final frame = frameAspectRatio;
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      if (frame == null ||
          !width.isFinite ||
          !height.isFinite ||
          width <= 0 ||
          height <= 0 ||
          (frame - width / height).abs() < 0.01 * frame) {
        return child;
      }
      final size = width >= height
          ? Size(width, width / frame)
          : Size(height * frame, height);
      return ClipRect(
        child: OverflowBox(
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: child,
        ),
      );
    },
  );
}

/// Buttons shown while the pool zone is being edited.
class ZoneToolbar extends StatelessWidget {
  const ZoneToolbar({
    super.key,
    required this.draft,
    required this.zone,
    required this.onSave,
    required this.onReset,
    required this.onToggle,
    required this.onCancel,
  });

  final List<Offset> draft;
  final PoolZone zone;
  final VoidCallback onSave;
  final VoidCallback onReset;
  final VoidCallback onToggle;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.sm),
    child: GlassPanel(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              draft.length < PoolZone.minPoints
                  ? context.tr(
                      'Tap the corners of the water in order '
                          '(${draft.length} of ${PoolZone.minPoints})',
                      'المس زوايا الماء بالترتيب (${draft.length} من ${PoolZone.minPoints})',
                    )
                  : context.tr(
                      'Drag each corner onto the water\'s edge, leaving the '
                          'deck out. Long-press adds a corner.',
                      'اسحب كل زاوية إلى حافة الماء مع استبعاد الأرضية. الضغط المطوّل يضيف زاوية.',
                    ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton(
                  onPressed: draft.length < PoolZone.minPoints ? null : onSave,
                  child: Text(context.tr('Save', 'حفظ')),
                ),
                OutlinedButton(
                  onPressed: onReset,
                  child: Text(context.tr('Reset', 'مسح')),
                ),
                OutlinedButton(
                  onPressed: zone.isDefined ? onToggle : null,
                  child: Text(
                    zone.enabled
                        ? context.tr('Toggle: on', 'المنطقة: مفعّلة')
                        : context.tr('Toggle: off', 'المنطقة: متوقفة'),
                  ),
                ),
                TextButton(
                  onPressed: onCancel,
                  child: Text(context.tr('Cancel', 'إلغاء')),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// One HUD line about the mask and, when cropping, its resolution gain.
///
/// [automatic]: no hand-drawn zone applies, and the pool itself was found.
String describeZone(
  PoolZone zone, {
  required bool landscape,
  double? zoom,
  bool automatic = false,
}) {
  final gain = zoom == null ? '' : ' · crop zoom ${zoom.toStringAsFixed(1)}×';
  if (automatic) return 'Pool zone: automatic$gain';
  if (!zone.isDefined || !zone.enabled || zone.landscape != landscape) {
    return 'Pool zone: automatic, no pool in view';
  }
  return 'Pool zone: drawn by hand$gain';
}
