import 'package:flutter/material.dart';

import '../../features/auth/session_controller.dart';
import '../app_preferences.dart';
import '../l10n/l10n.dart';
import '../theme/app_theme.dart';

/// Widest a column of text and controls gets, on tablets and in landscape.
const double kContentWidth = 640;

/// The scrolling body of an ordinary screen.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.xl,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// A card of related things under a title.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(icon),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    ),
  );
}

/// An icon on a small tinted square.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color, this.size = 36});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.palette.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.56, color: tint),
    );
  }
}

/// A tappable row that leads somewhere.
class LinkTile extends StatelessWidget {
  const LinkTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xs,
    ),
    enabled: onTap != null,
    leading: IconTile(icon, color: color),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

/// A short message with an icon, colored by its meaning.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text)),
        ],
      ),
    ),
  );
}

class LanguageSelector extends StatelessWidget {
  const LanguageSelector(this.preferences, {super.key});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) => SegmentedButton<String>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'ar', label: Text('العربية')),
        ButtonSegment(value: 'en', label: Text('English')),
      ],
      selected: {preferences.locale.languageCode},
      onSelectionChanged: (s) => preferences.locale = Locale(s.single),
    ),
  );
}

class ThemeSelector extends StatelessWidget {
  const ThemeSelector(this.preferences, {super.key});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) => SegmentedButton<ThemeMode>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: ThemeMode.light,
          icon: const Icon(Icons.light_mode_outlined, size: 18),
          label: Text(context.tr('Light', 'فاتح')),
        ),
        ButtonSegment(
          value: ThemeMode.dark,
          icon: const Icon(Icons.dark_mode_outlined, size: 18),
          label: Text(context.tr('Dark', 'داكن')),
        ),
        ButtonSegment(
          value: ThemeMode.system,
          icon: const Icon(Icons.brightness_auto_outlined, size: 18),
          label: Text(context.tr('Auto', 'تلقائي')),
        ),
      ],
      selected: {preferences.themeMode},
      onSelectionChanged: (s) => preferences.themeMode = s.single,
    ),
  );
}

/// The state of the cloud in a few words, with its color.
(String, Color) describeCloud(BuildContext context, CloudState state) {
  final palette = context.palette;
  return switch (state) {
    CloudState.synced => (context.tr('Synced', 'متزامن'), palette.safe),
    CloudState.connecting => (
      context.tr('Connecting…', 'جارٍ الاتصال…'),
      palette.warning,
    ),
    CloudState.offline => (context.tr('Offline', 'دون اتصال'), palette.neutral),
    CloudState.denied => (
      context.tr('No access', 'لا توجد صلاحية'),
      palette.alarm,
    ),
    CloudState.guest => (
      context.tr('On this phone', 'على هذا الهاتف'),
      palette.neutral,
    ),
    CloudState.unavailable => (
      context.tr('Cloud unavailable', 'السحابة غير متاحة'),
      palette.neutral,
    ),
  };
}
