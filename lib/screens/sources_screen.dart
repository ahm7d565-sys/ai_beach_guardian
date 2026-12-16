import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../models/input_source.dart';
import '../services/detector_models.dart';
import '../services/guardian_settings.dart';
import '../services/pool_zone.dart';
import '../state/source_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';
import '../widgets/telemetry_hud.dart';

/// The Sources tab: the camera and drone hub.
class SourcesScreen extends StatelessWidget {
  const SourcesScreen({
    super.key,
    required this.sources,
    required this.settings,
    required this.zone,
    required this.enabled,
    required this.onSelect,
    required this.onAnalyzePhoto,
  });

  final SourceController sources;
  final ValueNotifier<GuardianSettings> settings;
  final ValueNotifier<PoolZone> zone;

  /// False until the detector is loaded.
  final bool enabled;

  /// [InputSource.testVideo] starts a test instead of becoming the source.
  final ValueChanged<InputSource> onSelect;
  final VoidCallback onAnalyzePhoto;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Sources', 'مصادر الفيديو'))),
    body: ListenableBuilder(
      listenable: Listenable.merge([sources, settings, zone]),
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final source in InputSource.values) ...[
              _SourceCard(
                source: source,
                active: sources.active == source,
                model: settings.value.cameraAngle,
                icon: _icon(source),
                description: _description(context, source),
                button: _button(context, source),
                children: _extras(context, source),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xs,
                ),
                leading: const Icon(Icons.photo_library),
                title: Text(context.tr('Analyze a photo', 'تحليل صورة')),
                subtitle: Text(
                  context.tr(
                    'Run the detector on one still image.',
                    'تشغيل الكاشف على صورة ثابتة واحدة.',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                enabled: enabled,
                onTap: onAnalyzePhoto,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  static IconData _icon(InputSource source) => switch (source) {
    InputSource.phoneCamera => Icons.smartphone,
    InputSource.testVideo => Icons.video_file,
    InputSource.fixedCamera => Icons.videocam,
    InputSource.drone => Icons.flight,
  };

  static String _description(BuildContext context, InputSource source) =>
      switch (source) {
        InputSource.phoneCamera => context.tr(
          'Live monitoring with this phone.',
          'مراقبة مباشرة بهذا الهاتف.',
        ),
        InputSource.testVideo => context.tr(
          'Run the pipeline on a recorded MP4.',
          'تشغيل المراقبة على فيديو MP4 مسجل.',
        ),
        InputSource.fixedCamera => context.tr(
          'Poolside RTSP / MJPEG camera. Video is not decoded yet.',
          'كاميرا RTSP / MJPEG بجانب المسبح. لا يُفك ترميز الفيديو بعد.',
        ),
        InputSource.drone => context.tr(
          'Ready for Phase 2. Video and telemetry are not linked yet.',
          'جاهز للمرحلة الثانية. الفيديو والقياسات غير مرتبطة بعد.',
        ),
      };

  Widget _button(BuildContext context, InputSource source) {
    if (source == InputSource.testVideo) {
      return OutlinedButton.icon(
        onPressed: enabled ? () => onSelect(source) : null,
        icon: const Icon(Icons.folder_open),
        label: Text(context.tr('Choose video', 'اختر فيديو')),
      );
    }
    if (sources.active == source) {
      return OutlinedButton(
        onPressed: null,
        child: Text(context.tr('Selected', 'مُختار')),
      );
    }
    return FilledButton(
      onPressed: enabled ? () => onSelect(source) : null,
      child: Text(context.tr('Use this source', 'استخدم هذا المصدر')),
    );
  }

  List<Widget> _extras(BuildContext context, InputSource source) {
    if (source.urlSchemes.isEmpty) return const [];
    final url = sources.urlOf(source);
    final status = streamUrlStatus(source, url);
    final fixed = source == InputSource.fixedCamera;
    return [
      _UrlField(
        // Rebuilt once the saved address has loaded.
        key: ValueKey(source),
        label: fixed
            ? context.tr('RTSP / MJPEG URL', 'رابط RTSP / MJPEG')
            : context.tr('RTMP / RTSP URL', 'رابط RTMP / RTSP'),
        hint: fixed
            ? 'rtsp://192.168.1.20:554/stream'
            : 'rtmp://192.168.1.30/live/drone',
        value: url,
        onChanged: (text) => sources.setUrl(source, text),
      ),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: StatusBadge(
          label: status.text(context),
          color: status == StreamUrlStatus.invalid
              ? context.palette.alarm
              : context.palette.neutral,
        ),
      ),
      if (fixed) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(
          zone.value.isDefined
              ? context.tr(
                  'Pool Zone Mask: ${zone.value.enabled ? 'on' : 'off'}',
                  'منطقة المسبح: ${zone.value.enabled ? 'مفعّلة' : 'متوقفة'}',
                )
              : context.tr(
                  'Pool Zone Mask: not drawn yet',
                  'منطقة المسبح: لم تُرسم بعد',
                ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ] else ...[
        const SizedBox(height: AppSpacing.md),
        const TelemetryHud(),
      ],
    ];
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.source,
    required this.active,
    required this.model,
    required this.icon,
    required this.description,
    required this.button,
    required this.children,
  });

  final InputSource source;
  final bool active;

  /// The selected detector.
  final CameraAngle model;
  final IconData icon;
  final String description;
  final Widget button;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final paired = source.pairedAngle;
    return Card(
      shape: active
          ? RoundedRectangleBorder(
              side: BorderSide(color: context.palette.accent, width: 1.5),
              borderRadius: BorderRadius.circular(AppRadius.card),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  color: active
                      ? context.palette.accent
                      : context.palette.textSecondary,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(source.label(context), style: theme.titleMedium),
                ),
                if (active)
                  StatusBadge(
                    label: context.tr('Active', 'نشط'),
                    color: context.palette.accent,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(description, style: theme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            Text(
              paired == null
                  ? context.tr(
                      'Model: current selection (${model.shortName})',
                      'النموذج: الاختيار الحالي (${model.shortName})',
                    )
                  : context.tr(
                      'Auto-paired model: ${paired.title} (${paired.shortName})',
                      'النموذج المقترن: ${paired.label(context)} (${paired.shortName})',
                    ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (active && paired != null && paired != model)
              Text(
                context.tr(
                  'Manual override in use: ${model.title} (${model.shortName})',
                  'اختيار يدوي: ${model.label(context)} (${model.shortName})',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.warning,
                ),
              ),
            if (children.isNotEmpty) const SizedBox(height: AppSpacing.md),
            ...children,
            const SizedBox(height: AppSpacing.md),
            button,
          ],
        ),
      ),
    );
  }
}

class _UrlField extends StatefulWidget {
  const _UrlField({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_UrlField> createState() => _UrlFieldState();
}

class _UrlFieldState extends State<_UrlField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(_UrlField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only for changes from outside; typing already matches.
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    keyboardType: TextInputType.url,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: widget.label, hintText: widget.hint),
    onChanged: widget.onChanged,
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
  );
}
