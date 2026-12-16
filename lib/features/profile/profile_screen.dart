import 'package:flutter/material.dart';

import '../../core/app_preferences.dart';
import '../../core/app_services.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/saver_logo.dart';
import '../../core/widgets/ui.dart';
import '../../screens/settings_screen.dart' show SettingSwitch;
import '../../services/guardian_settings.dart';
import '../../state/display_settings.dart';
import '../../widgets/command_ui.dart';
import '../../widgets/status_badge.dart';
import '../auth/auth_messages.dart';
import '../auth/profile_form.dart';
import '../auth/session_controller.dart';
import '../monitor/monitor_dashboard.dart' show ProfileAvatar;
import '../sync/cloud_sync.dart';

/// The Profile tab: who you are, and the settings most people need.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.settings,
    required this.display,
    required this.geminiConfigured,
    required this.onSettingsChanged,
    required this.onAdvanced,
  });

  final ValueNotifier<GuardianSettings> settings;
  final ValueNotifier<DisplaySettings> display;

  /// Whether this build has a Gemini API key.
  final bool geminiConfigured;

  /// Saves [settings].
  final VoidCallback onSettingsChanged;

  /// Opens the detailed detection settings.
  final VoidCallback onAdvanced;

  static const _gap = SizedBox(height: AppSpacing.md);

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final session = services.session;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Profile & Settings', 'الملف والإعدادات')),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          session,
          services.preferences,
          settings,
          display,
        ]),
        builder: (context, _) => PageBody(
          children: [
            _UserCard(session: session),
            _gap,
            _EmergencyCard(services: services),
            _gap,
            SectionCard(
              icon: Icons.palette_outlined,
              title: context.tr('Appearance', 'المظهر'),
              children: [ThemeSelector(services.preferences)],
            ),
            _gap,
            SectionCard(
              icon: Icons.translate,
              title: context.tr('Language', 'اللغة'),
              children: [LanguageSelector(services.preferences)],
            ),
            _gap,
            _aiCard(context),
            _gap,
            _soundCard(context),
            _gap,
            _CloudCard(session: session, sync: services.sync),
            _gap,
            Card(
              child: LinkTile(
                icon: Icons.info_outline,
                title: context.tr('About SAVER', 'عن SAVER'),
                onTap: () => _about(context),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _SignOutButton(session: session),
          ],
        ),
      ),
    );
  }

  Widget _aiCard(BuildContext context) {
    final value = settings.value;
    return SectionCard(
      icon: Icons.psychology_outlined,
      title: context.tr('AI & alerts', 'الذكاء الاصطناعي والتنبيهات'),
      children: [
        SettingSwitch(
          icon: Icons.auto_awesome,
          title: context.tr(
            'Dual-Stage AI Verification',
            'التحقق الذكي المزدوج',
          ),
          description: geminiConfigured
              ? context.tr(
                  'Secondary AI check to prevent false alarms',
                  'تأكيد إضافي لتقليل الإنذارات الكاذبة',
                )
              : context.tr(
                  'Not available in this version: alarms use Local Mode.',
                  'غير متاح في هذا الإصدار: تعمل الإنذارات في الوضع المحلي.',
                ),
          value: value.geminiVerifier,
          onChanged: (v) {
            settings.value = value.copyWith(geminiVerifier: v);
            onSettingsChanged();
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        _ValueRow(
          label: context.tr('Drowning sensitivity', 'حساسية كشف الغرق'),
          value: '${(value.drowningConfidence * 100).round()}%',
        ),
        _ValueRow(
          label: context.tr('Stillness timer', 'مؤقت السكون'),
          value: value.stationaryRule
              ? context.tr(
                  '${value.stationarySeconds.round()} s',
                  '${value.stationarySeconds.round()} ث',
                )
              : context.tr('Off', 'متوقف'),
        ),
        _ValueRow(
          label: context.tr('Underwater timer', 'مؤقت الغمر'),
          value: context.tr(
            '${value.submersionSeconds.round()} s',
            '${value.submersionSeconds.round()} ث',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          key: const ValueKey('advanced'),
          onPressed: onAdvanced,
          icon: const Icon(Icons.tune),
          label: Text(context.tr('Advanced settings', 'إعدادات متقدمة')),
        ),
      ],
    );
  }

  Widget _soundCard(BuildContext context) {
    final value = display.value;
    return SectionCard(
      icon: Icons.volume_up_outlined,
      title: context.tr('Sound & vibration', 'الصوت والاهتزاز'),
      children: [
        SettingSwitch(
          icon: Icons.notifications_active_outlined,
          title: context.tr('Alarm sound', 'صوت الإنذار'),
          description: value.alarmSound
              ? context.tr(
                  'Drowning alarms sound even when the phone is silent.',
                  'يُسمع إنذار الغرق حتى لو كان الهاتف صامتاً.',
                )
              : context.tr(
                  'Muted until the app restarts.',
                  'صامت حتى إعادة تشغيل التطبيق.',
                ),
          value: value.alarmSound,
          onChanged: (v) => display.value = value.copyWith(alarmSound: v),
        ),
        SettingSwitch(
          icon: Icons.vibration,
          title: context.tr('Vibration', 'الاهتزاز'),
          description: context.tr(
            'On new alarms and confirmations.',
            'عند الإنذارات الجديدة والتأكيدات.',
          ),
          value: value.haptics,
          onChanged: (v) => display.value = value.copyWith(haptics: v),
        ),
      ],
    );
  }

  void _about(BuildContext context) => showAboutDialog(
    context: context,
    applicationName: 'SAVER',
    applicationVersion: '1.0.0',
    applicationIcon: const SaverLogo(size: 56),
    children: [
      Text(
        context.tr(
          'AI Pool Safety & Rescue. SAVER watches a pool through the camera '
              'and raises an alarm when a swimmer seems to be drowning. It can '
              'miss someone in trouble and does not replace a lifeguard.',
          'حماية ذكية لحمامات السباحة. يراقب SAVER المسبح بالكاميرا ويطلق '
              'إنذاراً عندما يبدو أن سبّاحاً يغرق. قد لا ينتبه لشخص في خطر، ولا '
              'يغني عن المنقذ.',
        ),
      ),
    ],
  );
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        HudChip(
          label: value,
          color: context.palette.accent,
          outline: context.palette.accent,
        ),
      ],
    ),
  );
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final profile = session.profile;
    final details = [
      if (profile.role case final role?) role.label.of(context),
      if (profile.age case final age?) context.tr('$age years', '$age سنة'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            ProfileAvatar(session: session, size: 64),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.name.trim().isEmpty
                        ? context.tr('Guest', 'ضيف')
                        : profile.name,
                    style: theme.titleLarge,
                  ),
                  if (details.isNotEmpty) Text(details.join(' · ')),
                  Text(
                    session.isGuest
                        ? context.tr(
                            'Guest mode · saved on this phone',
                            'وضع الضيف · محفوظ على هذا الهاتف',
                          )
                        : profile.email,
                    style: theme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              key: const ValueKey('editProfile'),
              tooltip: context.tr('Edit profile', 'تعديل الملف'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditProfileScreen(session: session),
                ),
              ),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Edit profile', 'تعديل الملف'))),
    body: SafeArea(
      child: PageBody(
        children: [
          ProfileForm(
            initial: session.profile,
            submitLabel: context.tr('Save', 'حفظ'),
            onSubmit: (profile) async {
              await session.saveProfile(profile);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
    ),
  );
}

class _EmergencyCard extends StatelessWidget {
  const _EmergencyCard({required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final contact = services.session.profile.emergencyPhone;
    return SectionCard(
      icon: Icons.sos,
      title: context.tr('Emergency numbers', 'أرقام الطوارئ'),
      trailing: IconButton(
        key: const ValueKey('editNumber'),
        tooltip: context.tr('Change the number', 'تغيير الرقم'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => _NumberDialog(preferences: services.preferences),
        ),
        icon: const Icon(Icons.edit_outlined),
      ),
      children: [
        _ValueRow(
          label: context.tr('Emergency services', 'خدمات الطوارئ'),
          value: services.preferences.emergencyNumber,
        ),
        _ValueRow(
          label: context.tr('My contact', 'جهة الاتصال الخاصة بي'),
          value: contact.isEmpty
              ? context.tr('Not set', 'غير محدد')
              : '‎$contact',
        ),
      ],
    );
  }
}

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({required this.preferences});

  final AppPreferences preferences;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final TextEditingController _number = TextEditingController(
    text: widget.preferences.emergencyNumber,
  );

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('Emergency number', 'رقم الطوارئ')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.tr(
            'Enter the ambulance number of your country. 112 works from mobile '
                'phones in many countries.',
            'أدخل رقم الإسعاف في بلدك. يعمل 112 من الهواتف المحمولة في كثير من '
                'البلدان.',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _number,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          autofocus: true,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('Cancel', 'إلغاء')),
      ),
      FilledButton(
        onPressed: () {
          widget.preferences.emergencyNumber = _number.text;
          Navigator.pop(context);
        },
        child: Text(context.tr('Save', 'حفظ')),
      ),
    ],
  );
}

class _CloudCard extends StatefulWidget {
  const _CloudCard({required this.session, required this.sync});

  final SessionController session;
  final CloudSync sync;

  @override
  State<_CloudCard> createState() => _CloudCardState();
}

class _CloudCardState extends State<_CloudCard> {
  bool _testing = false;
  SyncTest? _result;

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _result = null;
    });
    final result = await widget.sync.test();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (label, color) = describeCloud(context, widget.session.cloud);
    final result = _result;
    return SectionCard(
      icon: Icons.cloud_outlined,
      title: context.tr('Firebase sync', 'مزامنة Firebase'),
      trailing: StatusBadge(label: label, color: color),
      children: [
        Text(
          widget.session.isGuest
              ? context.tr(
                  'As a guest, your profile and incidents stay on this phone. '
                      'Sign in to back them up.',
                  'كضيف، يبقى ملفك والحوادث على هذا الهاتف. سجّل الدخول لحفظها '
                      'احتياطياً.',
                )
              : context.tr(
                  'Your profile and incidents are backed up. Pictures stay on '
                      'this phone. Offline changes are sent later.',
                  'يُحفظ ملفك والحوادث احتياطياً، وتبقى الصور على هذا الهاتف. '
                      'تُرسل التغييرات لاحقاً عند عودة الاتصال.',
                ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          key: const ValueKey('testSync'),
          onPressed: _testing ? null : _test,
          icon: _testing
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync),
          label: Text(
            context.tr('Test Firebase Sync', 'اختبار مزامنة Firebase'),
          ),
        ),
        if (result != null) ...[
          const SizedBox(height: AppSpacing.md),
          if (result.took case final took?)
            InfoBanner(
              icon: Icons.check_circle_outline,
              text: context.tr(
                'Firestore answered in ${took.inMilliseconds} ms.',
                'استجاب Firestore خلال ${took.inMilliseconds} مللي ثانية.',
              ),
              color: palette.safe,
            )
          else
            InfoBanner(
              icon: Icons.cloud_off,
              text: failureCodeText(context, result.failure ?? 'unknown'),
              color: palette.alarm,
            ),
        ],
      ],
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    if (session.isGuest) {
      return FilledButton.icon(
        key: const ValueKey('signOut'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: session.signOut,
        icon: const Icon(Icons.login),
        label: Text(
          context.tr(
            'Sign in or create an account',
            'سجّل الدخول أو أنشئ حساباً',
          ),
        ),
      );
    }
    return OutlinedButton.icon(
      key: const ValueKey('signOut'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        foregroundColor: context.palette.alarm,
        side: BorderSide(color: context.palette.alarm),
      ),
      onPressed: () => _confirm(context),
      icon: const Icon(Icons.logout),
      label: Text(
        context.tr('Sign out / switch account', 'تسجيل الخروج / تبديل الحساب'),
      ),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Sign out?', 'تسجيل الخروج؟')),
        content: Text(
          context.tr(
            'Live monitoring stops when you sign out.',
            'تتوقف المراقبة المباشرة عند تسجيل الخروج.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Sign out', 'تسجيل الخروج')),
          ),
        ],
      ),
    );
    if (yes ?? false) await session.signOut();
  }
}
