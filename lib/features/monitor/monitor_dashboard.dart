import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../core/l10n/engine_labels.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/saver_logo.dart';
import '../../core/widgets/ui.dart';
import '../../models/input_source.dart';
import '../../widgets/command_ui.dart';
import '../../widgets/monitor_hud.dart';
import '../../widgets/status_badge.dart';
import '../auth/session_controller.dart';

/// The first page of the Monitor tab: greeting, live status, and the two ways
/// to start.
class MonitorDashboard extends StatelessWidget {
  const MonitorDashboard({
    super.key,
    required this.session,
    required this.summary,
    required this.running,
    required this.source,
    required this.ready,
    required this.loadFailed,
    required this.onLive,
    required this.onTestVideo,
    required this.onStop,
    required this.onFirstAid,
    required this.onSources,
    required this.onPhoto,
    required this.onNet,
    required this.onProfile,
  });

  final SessionController session;

  /// What the live monitor is doing.
  final ValueListenable<LiveSummary> summary;

  /// Whether the live monitor is open behind this page.
  final bool running;
  final InputSource source;

  /// False until the detection models are loaded.
  final bool ready;
  final bool loadFailed;

  final VoidCallback onLive;
  final VoidCallback onTestVideo;
  final VoidCallback onStop;
  final VoidCallback onFirstAid;
  final VoidCallback onSources;
  final VoidCallback onPhoto;
  final VoidCallback onNet;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const SizedBox(height: AppSpacing.sm),
      _Greeting(session: session, onProfile: onProfile),
      const SizedBox(height: AppSpacing.md),
      _SyncBadge(session: session),
      const SizedBox(height: AppSpacing.lg),
      if (loadFailed)
        InfoBanner(
          icon: Icons.error_outline,
          text: context.tr(
            'The detection models could not be loaded. Restart the app.',
            'تعذّر تحميل نماذج الكشف. أعد تشغيل التطبيق.',
          ),
          color: context.palette.alarm,
        )
      else
        ValueListenableBuilder(
          valueListenable: summary,
          builder: (context, value, _) => _StatusCard(
            summary: value,
            running: running,
            ready: ready,
            onOpen: onLive,
            onStop: onStop,
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ActionCard(
                key: const ValueKey('liveCamera'),
                icon: Icons.videocam_rounded,
                title: context.tr('Live Camera', 'الكاميرا المباشرة'),
                subtitle: source.label(context),
                primary: true,
                onTap: ready ? onLive : null,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: _ActionCard(
                key: const ValueKey('testVideo'),
                icon: Icons.movie_outlined,
                title: context.tr('Test Video', 'فيديو اختبار'),
                subtitle: context.tr('From the gallery', 'من المعرض'),
                primary: false,
                onTap: ready ? onTestVideo : null,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      _FirstAidCard(onTap: onFirstAid),
      const SizedBox(height: AppSpacing.lg),
      Card(
        child: Column(
          children: [
            LinkTile(
              icon: Icons.switch_video_outlined,
              title: context.tr('Video sources', 'مصادر الفيديو'),
              subtitle: context.tr(
                'Phone, pool camera, drone',
                'الهاتف، كاميرا المسبح، الدرون',
              ),
              onTap: onSources,
            ),
            const Divider(),
            LinkTile(
              icon: Icons.photo_outlined,
              title: context.tr('Analyze a photo', 'تحليل صورة'),
              onTap: ready ? onPhoto : null,
            ),
            const Divider(),
            LinkTile(
              icon: Icons.grid_on,
              title: context.tr('Rescue net', 'شبكة الإنقاذ'),
              subtitle: context.tr(
                'Simulation, no hardware yet',
                'محاكاة، لا يوجد عتاد بعد',
              ),
              onTap: onNet,
            ),
          ],
        ),
      ),
    ],
  );
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.session, required this.onProfile});

  final SessionController session;
  final VoidCallback onProfile;

  static String _hello(BuildContext context) {
    final hour = DateTime.now().hour;
    if (hour < 5 || hour >= 17) return context.tr('Good evening', 'مساء الخير');
    return hour < 12
        ? context.tr('Good morning', 'صباح الخير')
        : context.tr('Good afternoon', 'نهارك سعيد');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final theme = Theme.of(context).textTheme;
      final name = session.profile.firstName;
      return Row(
        children: [
          const SaverLogo(size: 48),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_hello(context), style: theme.bodySmall),
                Text(
                  name.isEmpty ? context.tr('Guest', 'ضيفنا') : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ProfileAvatar(session: session, onTap: onProfile),
        ],
      );
    },
  );
}

/// The user's initials, or an icon for a guest.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.session,
    this.size = 44,
    this.onTap,
  });

  final SessionController session;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final initials = session.profile.initials;
    return Semantics(
      button: onTap != null,
      label: context.tr('Profile', 'الملف الشخصي'),
      child: Material(
        color: palette.accentContainer,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: initials.isEmpty
                  ? Icon(
                      Icons.person,
                      size: size * 0.55,
                      color: palette.onAccentContainer,
                    )
                  : Text(
                      initials,
                      style: TextStyle(
                        color: palette.onAccentContainer,
                        fontSize: size * 0.36,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final (label, color) = describeCloud(context, session.cloud);
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: StatusBadge(label: label, color: color),
      );
    },
  );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.summary,
    required this.running,
    required this.ready,
    required this.onOpen,
    required this.onStop,
  });

  final LiveSummary summary;
  final bool running;
  final bool ready;
  final VoidCallback onOpen;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context).textTheme;
    final status = summary.status;
    final color = !running
        ? palette.neutral
        : switch (status) {
            MonitorStatus.safe => palette.safe,
            MonitorStatus.warning => palette.warning,
            MonitorStatus.alarm => palette.alarm,
            _ => palette.neutral,
          };
    final String title;
    final String text;
    if (!ready) {
      title = context.tr('Getting ready…', 'جارٍ التجهيز…');
      text = context.tr(
        'Loading the detection models.',
        'يتم تحميل نماذج الكشف.',
      );
    } else if (!running) {
      title = context.tr('Ready to watch', 'جاهز للمراقبة');
      text = context.tr(
        'Nobody is being watched yet. Start the live camera.',
        'لا يُراقَب أحد بعد. ابدأ بالكاميرا المباشرة.',
      );
    } else {
      title = status.text(context);
      text = summary.swimmers == null
          ? context.tr(
              'The live monitor is open, without a picture.',
              'شاشة المراقبة مفتوحة دون صورة.',
            )
          : context.tr(
              'Swimmers in view: ${summary.swimmers}',
              'السباحون في الصورة: ${summary.swimmers}',
            );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (ready)
                  PulsingDot(color: color, active: running, size: 14)
                else
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.titleMedium),
                      Text(text, style: theme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            if (running) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: onOpen,
                      child: Text(context.tr('Open', 'فتح')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('stopLive'),
                      onPressed: onStop,
                      child: Text(context.tr('Stop', 'إنهاء')),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.primary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final foreground = primary ? Colors.white : palette.textPrimary;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.5 : 1,
        duration: AppMotion.medium,
        child: PressableScale(
          enabled: onTap != null,
          child: Material(
            color: palette.surface,
            shape: RoundedRectangleBorder(
              side: primary
                  ? BorderSide.none
                  : BorderSide(color: palette.accent, width: 1.5),
              borderRadius: BorderRadius.circular(AppRadius.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: primary
                  ? const BoxDecoration(gradient: SaverBrand.gradient)
                  : null,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        icon,
                        size: 44,
                        color: primary ? Colors.white : palette.accent,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Text(
                        title,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: primary
                              ? Colors.white.withValues(alpha: 0.85)
                              : palette.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FirstAidCard extends StatelessWidget {
  const _FirstAidCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final alarm = context.palette.alarm;
    return Card(
      color: Color.alphaBlend(
        alarm.withValues(alpha: 0.1),
        context.palette.surface,
      ),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: alarm.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: LinkTile(
        key: const ValueKey('firstAid'),
        icon: Icons.medical_services,
        color: alarm,
        title: context.tr('Emergency first aid & CPR', 'الإسعاف والإنعاش'),
        subtitle: context.tr(
          'Step by step, works offline',
          'خطوة بخطوة، يعمل دون إنترنت',
        ),
        onTap: onTap,
      ),
    );
  }
}
