import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../config/detection_config.dart';
import '../models/input_source.dart';
import '../services/detector_models.dart';
import '../services/guardian_settings.dart';
import '../services/pool_zone.dart';
import '../state/display_settings.dart';
import '../state/rescue_net_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/command_ui.dart';
import '../widgets/status_badge.dart';

/// Everything that can be adjusted, in grouped cards. Changes apply at once;
/// the caller saves them when the screen closes.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.display,
    required this.net,
    required this.zone,
    required this.source,
    required this.onTestAlarm,
    required this.onResetZone,
    required this.onResetAll,
    this.geminiConfigured = false,
    this.onEditZone,
  });

  /// Whether this build has a Gemini API key.
  final bool geminiConfigured;

  final ValueNotifier<GuardianSettings> settings;
  final ValueNotifier<DisplaySettings> display;
  final RescueNetController net;
  final ValueListenable<PoolZone> zone;

  /// The source being watched, which has a paired model.
  final InputSource source;

  /// Sounds the alarm briefly.
  final VoidCallback onTestAlarm;

  /// Closes the screen and starts drawing the zone; null when there is no
  /// camera picture to draw on.
  final VoidCallback? onEditZone;
  final VoidCallback onResetZone;

  /// Restores every setting's default.
  final VoidCallback onResetAll;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Settings', 'إعدادات متقدمة'))),
    body: ListenableBuilder(
      listenable: Listenable.merge([settings, display, net, zone]),
      builder: (context, _) {
        final value = settings.value;
        final shown = display.value;
        void set(GuardianSettings next) => settings.value = next;
        void show(DisplaySettings next) => display.value = next;
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xl * 2,
          ),
          children: [
            SettingsSection(
              icon: Icons.verified_user_outlined,
              title: context.tr(
                'False-Alarm Protection',
                'الحماية من الإنذارات الكاذبة',
              ),
              children: [
                SettingSwitch(
                  icon: Icons.auto_awesome,
                  title: context.tr(
                    'Dual-Stage AI Verification',
                    'التحقق الذكي المزدوج',
                  ),
                  description: !geminiConfigured
                      ? context.tr(
                          'Not available in this version: alarms use Local Mode.',
                          'غير متاح في هذا الإصدار: تعمل الإنذارات في الوضع المحلي.',
                        )
                      : context.tr(
                          'Secondary AI check to prevent false alarms. Sends one '
                              'picture of each alert over the internet; without '
                              'an answer in $GEMINI_TIMEOUT_SECONDS s the phone '
                              'decides.',
                          'تأكيد إضافي لتقليل الإنذارات الكاذبة. يرسل صورة واحدة من كل تنبيه عبر الإنترنت، وإذا لم يصل رد خلال $GEMINI_TIMEOUT_SECONDS ث يقرر الهاتف.',
                        ),
                  value: value.geminiVerifier,
                  onChanged: (v) => set(value.copyWith(geminiVerifier: v)),
                ),
                SettingSlider(
                  icon: Icons.water_drop_outlined,
                  title: context.tr(
                    'Water needed in view',
                    'نسبة الماء المطلوبة في الصورة',
                  ),
                  description: value.waterGate
                      ? context.tr(
                          'With less water in the pool zone the app stays in '
                              'Standby and raises no alarm. Lower it if a real '
                              'pool shows Standby.',
                          'إذا قلّ الماء في منطقة المسبح يبقى التطبيق في وضع الاستعداد ولا يطلق أي إنذار. خفّض القيمة إذا ظهر الاستعداد مع مسبح حقيقي.',
                        )
                      : context.tr(
                          'Off: alarms are possible without any water in view.',
                          'متوقف: يمكن أن تنطلق الإنذارات حتى دون ظهور ماء.',
                        ),
                  badge: value.waterGate
                      ? '${(value.waterMinRatio * 100).round()}%'
                      : context.tr('Off', 'متوقف'),
                  value: value.waterMinRatio,
                  min: 0,
                  max: GuardianSettings.maxWaterRatio,
                  divisions: 12,
                  onChanged: (v) => set(value.copyWith(waterMinRatio: v)),
                ),
              ],
            ),
            SettingsSection(
              icon: Icons.memory,
              title: context.tr('AI & Detection', 'الذكاء الاصطناعي والكشف'),
              children: [
                _ModelPicker(value: value, source: source, onChanged: set),
                SettingSlider(
                  icon: Icons.warning_amber,
                  title: context.tr(
                    'Drowning alert confidence',
                    'ثقة تنبيه الغرق',
                  ),
                  description: context.tr(
                    'Only drowning boxes this confident count towards a '
                        'warning or an alarm.',
                    'لا تُحتسب مربعات الغرق في التحذير أو الإنذار إلا عند بلوغ هذه الثقة.',
                  ),
                  badge: '${(value.drowningConfidence * 100).round()}%',
                  value: value.drowningConfidence,
                  min: GuardianSettings.minConfidence,
                  max: GuardianSettings.maxConfidence,
                  divisions: 14,
                  onChanged: (v) => set(value.copyWith(drowningConfidence: v)),
                ),
                SettingSlider(
                  icon: Icons.pool,
                  title: context.tr(
                    'Swimming / person alert confidence',
                    'ثقة تنبيه السباحة / الشخص',
                  ),
                  description: context.tr(
                    'The same for swimming and safety-net boxes: what a '
                        'track needs to be armed for alerts.',
                    'الأمر نفسه لمربعات السباحة وشبكة الأمان: ما يحتاجه المسار ليصبح قادراً على إطلاق التنبيهات.',
                  ),
                  badge: '${(value.swimmingConfidence * 100).round()}%',
                  value: value.swimmingConfidence,
                  min: GuardianSettings.minConfidence,
                  max: GuardianSettings.maxConfidence,
                  divisions: 14,
                  onChanged: (v) => set(value.copyWith(swimmingConfidence: v)),
                ),
                SettingSlider(
                  icon: Icons.groups_outlined,
                  title: context.tr(
                    'Tracking & display floor',
                    'الحد الأدنى للتتبع والعرض',
                  ),
                  description: context.tr(
                    'Weaker boxes are still drawn and tracked, so small or '
                        'half-hidden swimmers in a crowd are followed. Alerts '
                        'keep the thresholds above.',
                    'تُرسم المربعات الأضعف وتُتابَع أيضاً، كي لا يضيع السباحون الصغار أو المحجوبون وسط الزحام. تبقى التنبيهات على الحدود أعلاه.',
                  ),
                  badge: '${(value.trackingConfidence * 100).round()}%',
                  value: value.trackingConfidence,
                  min: GuardianSettings.minTracking,
                  max: GuardianSettings.maxTracking,
                  divisions: 8,
                  onChanged: (v) => set(value.copyWith(trackingConfidence: v)),
                ),
                SettingSwitch(
                  icon: Icons.person_search,
                  title: context.tr(
                    'Hybrid person safety net',
                    'شبكة أمان كشف الأشخاص',
                  ),
                  description: context.tr(
                    'Also tracks people the main model misses, for the '
                        'stillness alarm. The human check itself is always on.',
                    'تتابع أيضاً من يفوتهم النموذج الأساسي لأجل إنذار السكون. أما التحقق من أنه إنسان فيعمل دائماً.',
                  ),
                  value: value.hybridPersonNet,
                  onChanged: (v) => set(value.copyWith(hybridPersonNet: v)),
                ),
                SettingSwitch(
                  icon: Icons.speed,
                  title: context.tr(
                    'Full performance mode',
                    'وضع الأداء الكامل',
                  ),
                  description: context.tr(
                    'Off (Balanced): the person safety net runs on every '
                        '2nd frame and its boxes are held in between, which '
                        'saves time on phones. On: every frame.',
                    'متوقف (متوازن): تعمل شبكة الأمان كل إطارين وتُثبَّت مربعاتها بينهما لتخفيف الحمل على الهاتف. مفعّل: كل إطار.',
                  ),
                  value: value.fullSafetyNet,
                  onChanged: (v) => set(value.copyWith(fullSafetyNet: v)),
                ),
                SettingSwitch(
                  icon: Icons.memory_outlined,
                  title: context.tr(
                    'GPU acceleration (experimental)',
                    'تسريع GPU (تجريبي)',
                  ),
                  description: context.tr(
                    'Runs the drowning detector on the GPU. Falls back to '
                        'the CPU when the phone cannot. Off for stability.',
                    'يشغّل كاشف الغرق على معالج الرسوم، ويعود إلى المعالج الرئيسي إذا تعذّر ذلك. متوقف حفاظاً على الاستقرار.',
                  ),
                  value: value.gpuDelegate,
                  onChanged: (v) => set(value.copyWith(gpuDelegate: v)),
                ),
                SettingSwitch(
                  icon: Icons.accessibility_new,
                  title: context.tr(
                    'Show skeleton (pose)',
                    'إظهار الهيكل (وضعية الجسم)',
                  ),
                  description: context.tr(
                    'Visual only. Lowers the frame rate.',
                    'للعرض فقط، ويقلل معدل الإطارات.',
                  ),
                  value: value.showSkeleton,
                  onChanged: (v) => set(value.copyWith(showSkeleton: v)),
                ),
                SettingSwitch(
                  icon: Icons.crop_free,
                  title: context.tr(
                    'Show unconfirmed detections',
                    'إظهار الاكتشافات غير المؤكدة',
                  ),
                  description: context.tr(
                    'Thin boxes for confident detections not tracked yet.',
                    'مربعات رفيعة لاكتشافات موثوقة لم تبدأ متابعتها بعد.',
                  ),
                  value: shown.showSightings,
                  onChanged: (v) => show(shown.copyWith(showSightings: v)),
                ),
                SettingSwitch(
                  icon: Icons.deck_outlined,
                  title: context.tr(
                    'Show outside-zone boxes',
                    'إظهار من هم خارج المنطقة',
                  ),
                  description: context.tr(
                    'Gray boxes for people outside the pool zone, such as '
                        'bystanders on the deck.',
                    'مربعات رمادية للأشخاص خارج منطقة المسبح، مثل الواقفين على الحافة.',
                  ),
                  value: shown.showOutsideZone,
                  onChanged: (v) => show(shown.copyWith(showOutsideZone: v)),
                ),
                SettingSwitch(
                  icon: Icons.speed,
                  title: context.tr('Performance HUD', 'لوحة الأداء'),
                  description: context.tr(
                    'FPS, inference time and the active model.',
                    'معدل الإطارات وزمن المعالجة والنموذج المستخدم.',
                  ),
                  value: shown.showDebugHud,
                  onChanged: (v) => show(shown.copyWith(showDebugHud: v)),
                ),
              ],
            ),
            SettingsSection(
              icon: Icons.timer_outlined,
              title: context.tr(
                'Alert & Timing Rules',
                'قواعد التنبيه والتوقيت',
              ),
              children: [
                SettingSlider(
                  icon: Icons.water,
                  title: context.tr(
                    'Submersion alarm after',
                    'إنذار الغمر بعد',
                  ),
                  description: context.tr(
                    'A swimmer missing inside the pool this long raises the '
                        'alarm.',
                    'اختفاء سبّاح داخل المسبح لهذه المدة يطلق الإنذار.',
                  ),
                  badge: context.tr(
                    '${value.submersionSeconds.round()} s',
                    '${value.submersionSeconds.round()} ث',
                  ),
                  value: value.submersionSeconds,
                  min: GuardianSettings.minSubmersion,
                  max: GuardianSettings.maxSubmersion,
                  divisions: 12,
                  onChanged: (v) => set(value.copyWith(submersionSeconds: v)),
                ),
                SettingSwitch(
                  icon: Icons.pause_circle_outline,
                  title: context.tr('Stationary alarm (STILL)', 'إنذار السكون'),
                  description: context.tr(
                    'Also alerts when an armed swimmer, detected at 45% or '
                        'more inside the pool zone, stops moving.',
                    'ينبّه أيضاً عندما يتوقف عن الحركة سبّاح مكتشَف بثقة 45% أو أكثر داخل منطقة المسبح.',
                  ),
                  value: value.stationaryRule,
                  onChanged: (v) => set(value.copyWith(stationaryRule: v)),
                ),
                _Reveal(
                  visible: value.stationaryRule,
                  child: Column(
                    children: [
                      SettingSlider(
                        icon: Icons.hourglass_bottom,
                        title: context.tr('Stationary timer', 'مؤقت السكون'),
                        description: context.tr(
                          'With a warning at half time.',
                          'مع تحذير عند منتصف المدة.',
                        ),
                        badge: context.tr(
                          '${value.stationarySeconds.round()} s',
                          '${value.stationarySeconds.round()} ث',
                        ),
                        value: value.stationarySeconds,
                        min: GuardianSettings.minStationary,
                        max: GuardianSettings.maxStationary,
                        divisions: 16,
                        onChanged: (v) =>
                            set(value.copyWith(stationarySeconds: v)),
                      ),
                      SettingSwitch(
                        icon: Icons.notifications_active_outlined,
                        title: context.tr(
                          'Raise a Level 2 alarm',
                          'إطلاق إنذار من المستوى 2',
                        ),
                        description: context.tr(
                          'Off: warning only, so resting or floating '
                              'swimmers never set off the siren.',
                          'متوقف: تحذير فقط، فلا تنطلق الصفارة بسبب سبّاح يستريح أو يطفو.',
                        ),
                        value: value.stationaryAlarm,
                        onChanged: (v) =>
                            set(value.copyWith(stationaryAlarm: v)),
                      ),
                      SettingSlider(
                        icon: Icons.open_with,
                        title: context.tr('Motion radius', 'نطاق الحركة'),
                        description: context.tr(
                          'Movement smaller than this many body sizes is '
                              'not progress.',
                          'الحركة الأقل من هذا العدد من أحجام الجسم لا تُحتسب تقدماً.',
                        ),
                        badge:
                            '${value.motionRadiusFactor.toStringAsFixed(1)}×',
                        value: value.motionRadiusFactor,
                        min: GuardianSettings.minMotionRadius,
                        max: GuardianSettings.maxMotionRadius,
                        divisions: 13,
                        onChanged: (v) =>
                            set(value.copyWith(motionRadiusFactor: v)),
                      ),
                    ],
                  ),
                ),
                SettingSwitch(
                  icon: Icons.notification_important_outlined,
                  title: context.tr(
                    'Sustained drowning alarm',
                    'إنذار الغرق المستمر',
                  ),
                  description: context.tr(
                    'A drowning warning that lasts becomes a Level 2 alarm.',
                    'تحذير الغرق الذي يستمر يتحول إلى إنذار من المستوى 2.',
                  ),
                  value: value.sustainedDrowningAlarm,
                  onChanged: (v) =>
                      set(value.copyWith(sustainedDrowningAlarm: v)),
                ),
                _Reveal(
                  visible: value.sustainedDrowningAlarm,
                  child: SettingSlider(
                    icon: Icons.av_timer,
                    title: context.tr(
                      'Alarm when the warning lasts',
                      'الإنذار إذا استمر التحذير',
                    ),
                    description: context.tr(
                      'Any break in the warning restarts the count.',
                      'أي انقطاع في التحذير يعيد العد من البداية.',
                    ),
                    badge: context.tr(
                      '${value.sustainedDrowningSeconds.round()} s',
                      '${value.sustainedDrowningSeconds.round()} ث',
                    ),
                    value: value.sustainedDrowningSeconds,
                    min: GuardianSettings.minSustained,
                    max: GuardianSettings.maxSustained,
                    divisions: 9,
                    onChanged: (v) =>
                        set(value.copyWith(sustainedDrowningSeconds: v)),
                  ),
                ),
                SettingSwitch(
                  icon: Icons.volume_up_outlined,
                  title: context.tr('Alarm sound', 'صوت الإنذار'),
                  description: shown.alarmSound
                      ? context.tr(
                          'Level 2 alarms sound on the alarm channel.',
                          'تصدر إنذارات المستوى 2 على قناة المنبّه.',
                        )
                      : context.tr(
                          'Muted until the app restarts or a test video opens.',
                          'صامت حتى إعادة تشغيل التطبيق أو فتح فيديو اختبار.',
                        ),
                  value: shown.alarmSound,
                  onChanged: (v) => show(shown.copyWith(alarmSound: v)),
                ),
                SettingSwitch(
                  icon: Icons.vibration,
                  title: context.tr('Vibration', 'الاهتزاز'),
                  description: context.tr(
                    'On new alarms and confirmations.',
                    'عند الإنذارات الجديدة والتأكيدات.',
                  ),
                  value: shown.haptics,
                  onChanged: (v) => show(shown.copyWith(haptics: v)),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: OutlinedButton.icon(
                    onPressed: onTestAlarm,
                    icon: const Icon(Icons.campaign_outlined),
                    label: Text(
                      context.tr('Test alarm (3 s)', 'تجربة الإنذار (3 ث)'),
                    ),
                  ),
                ),
              ],
            ),
            SettingsSection(
              icon: Icons.crop_square,
              title: context.tr('Pool Zone & Input', 'منطقة المسبح والإدخال'),
              children: [
                _ZoneStatus(zone: zone.value),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: onEditZone,
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(context.tr('Edit zone', 'رسم المنطقة')),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: zone.value.isDefined
                            ? () => _confirm(
                                context,
                                title: context.tr(
                                  'Reset the pool zone?',
                                  'حذف منطقة المسبح؟',
                                ),
                                message: context.tr(
                                  'The polygon is deleted, and the pool is '
                                      'found automatically again.',
                                  'سيُحذف المضلّع ويعود التطبيق إلى العثور على المسبح تلقائياً.',
                                ),
                                action: context.tr('Reset zone', 'حذف المنطقة'),
                                onConfirmed: onResetZone,
                              )
                            : null,
                        icon: const Icon(Icons.delete_outline),
                        label: Text(context.tr('Reset zone', 'حذف المنطقة')),
                      ),
                    ),
                  ],
                ),
                SettingSwitch(
                  icon: Icons.center_focus_strong_outlined,
                  title: context.tr(
                    'Focus AI on pool zone',
                    'تركيز الذكاء الاصطناعي على المنطقة',
                  ),
                  description: context.tr(
                    'Better for distant or crowded pools: the detector sees '
                        'only the zone (+10%), so each swimmer gets more pixels. '
                        'Used while a zone is drawn and on.',
                    'أفضل للمسابح البعيدة أو المزدحمة: يرى الكاشف المنطقة فقط (+10%) فيحصل كل سبّاح على تفاصيل أكثر. يعمل عند رسم المنطقة وتفعيلها.',
                  ),
                  value: value.focusOnZone,
                  onChanged: (v) => set(value.copyWith(focusOnZone: v)),
                ),
                SettingSwitch(
                  icon: Icons.hd_outlined,
                  title: context.tr(
                    'High-resolution camera (720p)',
                    'كاميرا عالية الدقة (720p)',
                  ),
                  description: context.tr(
                    'Sharper for distant pools with Focus AI on, but more '
                        'work per frame. Off: 480p, faster on phones.',
                    'أوضح للمسابح البعيدة مع تركيز المنطقة، لكنه يزيد الحمل لكل إطار. متوقف: 480p وهو أسرع على الهواتف.',
                  ),
                  value: value.highResCamera,
                  onChanged: (v) => set(value.copyWith(highResCamera: v)),
                ),
                SettingSwitch(
                  icon: Icons.aspect_ratio,
                  title: context.tr(
                    'Aspect-fit overlay',
                    'مطابقة أبعاد المربعات',
                  ),
                  description: context.tr(
                    'Lines boxes up with the preview when the camera stream '
                        'and the preview differ in shape.',
                    'يطابق المربعات مع المعاينة عند اختلاف أبعاد بث الكاميرا عن المعاينة.',
                  ),
                  value: shown.frameFit,
                  onChanged: (v) => show(shown.copyWith(frameFit: v)),
                ),
              ],
            ),
            SettingsSection(
              icon: Icons.router_outlined,
              title: context.tr(
                'Hardware / Rescue Net (ESP32)',
                'العتاد / شبكة الإنقاذ (ESP32)',
              ),
              children: [
                _Esp32Address(net: net),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Flexible(
                      child: StatusBadge(
                        label: context.tr(
                          'Not connected · hardware pending',
                          'غير متصل · العتاد قيد التجهيز',
                        ),
                        color: context.palette.neutral,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(
                  onPressed: null,
                  child: Text(context.tr('Test connection', 'اختبار الاتصال')),
                ),
                Text(
                  context.tr(
                    'ESP32 communication is not built yet (Stage 3): nothing is '
                        'sent to this address and no net moves.',
                    'لم يُنفَّذ الاتصال بـ ESP32 بعد (المرحلة 3): لا يُرسل شيء إلى هذا العنوان ولا تتحرك أي شبكة.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                SettingSwitch(
                  icon: Icons.bolt_outlined,
                  title: context.tr(
                    'Auto-trigger net on Level 2 alarm',
                    'رفع الشبكة تلقائياً عند إنذار المستوى 2',
                  ),
                  description: context.tr(
                    'Starts the simulated 10 s raise countdown on each new '
                        'live alarm. Off by default for safety.',
                    'يبدأ عداً تنازلياً وهمياً مدته 10 ثوانٍ مع كل إنذار حي جديد. متوقف افتراضياً للسلامة.',
                  ),
                  value: net.autoTrigger,
                  onChanged: (v) => net.autoTrigger = v,
                ),
              ],
            ),
            SettingsSection(
              icon: Icons.settings_outlined,
              title: context.tr('General', 'عام'),
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.palette.alarm,
                    side: BorderSide(color: context.palette.alarm),
                  ),
                  onPressed: () => _confirm(
                    context,
                    title: context.tr(
                      'Reset all settings?',
                      'إعادة ضبط جميع الإعدادات؟',
                    ),
                    message: context.tr(
                      'Every setting returns to its default. The pool zone, '
                          'the ESP32 address and the incident log are kept.',
                      'تعود كل الإعدادات إلى قيمها الافتراضية، وتبقى منطقة المسبح وعنوان ESP32 وسجل الحوادث.',
                    ),
                    action: context.tr('Reset', 'إعادة الضبط'),
                    onConfirmed: onResetAll,
                  ),
                  icon: const Icon(Icons.restart_alt),
                  label: Text(
                    context.tr(
                      'Reset all settings to defaults',
                      'إعادة كل الإعدادات إلى الافتراضي',
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );

  static Future<void> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
    required VoidCallback onConfirmed,
  }) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Cancel', 'إلغاء')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.alarm,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (yes ?? false) onConfirmed();
  }
}

/// A card of related settings under an icon and a title.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xs,
            bottom: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: context.palette.accent),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  title.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

class _TileLabel extends StatelessWidget {
  const _TileLabel({
    required this.icon,
    required this.title,
    required this.description,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Icon(icon, size: 20, color: context.palette.textSecondary),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(description, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      if (trailing != null) ...[
        const SizedBox(width: AppSpacing.sm),
        trailing!,
      ],
    ],
  );
}

class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.control),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: _TileLabel(
          icon: icon,
          title: title,
          description: description,
          trailing: Switch(value: value, onChanged: onChanged),
        ),
      ),
    ),
  );
}

class SettingSlider extends StatelessWidget {
  const SettingSlider({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.badge,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String description;

  /// The live value, shown beside the title.
  final String badge;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TileLabel(
          icon: icon,
          title: title,
          description: description,
          trailing: AnimatedSwitcher(
            duration: AppMotion.fast,
            child: HudChip(
              key: ValueKey(badge),
              label: badge,
              color: context.palette.accent,
              outline: context.palette.accent,
            ),
          ),
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: badge,
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

/// Grows and fades [child] in and out.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: AppMotion.medium,
    curve: AppMotion.curve,
    alignment: Alignment.topCenter,
    child: visible ? child : const SizedBox(width: double.infinity),
  );
}

class _ModelPicker extends StatelessWidget {
  const _ModelPicker({
    required this.value,
    required this.source,
    required this.onChanged,
  });

  final GuardianSettings value;
  final InputSource source;
  final ValueChanged<GuardianSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = value.cameraAngle;
    final paired = source.pairedAngle;
    final pairing = paired == null
        ? context.tr(
            '${source.title} uses the model selected here.',
            'يستخدم مصدر «${source.label(context)}» النموذج المختار هنا.',
          )
        : paired == selected
        ? context.tr(
            'Auto-paired with ${source.title}.',
            'مقترن تلقائياً بمصدر «${source.label(context)}».',
          )
        : context.tr(
            'Manual override: ${source.title} is normally paired with '
                '${paired.title} (${paired.shortName}).',
            'اختيار يدوي: مصدر «${source.label(context)}» يقترن عادةً بـ ${paired.label(context)} (${paired.shortName}).',
          );
    final classes = SwimmerState.values
        .take(selected.classes)
        .map((s) => s.label)
        .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TileLabel(
          icon: Icons.model_training,
          title: context.tr('Model preset', 'نموذج الكشف'),
          description: context.tr(
            'Pick the camera placement.',
            'اختر موضع الكاميرا.',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<CameraAngle>(
          showSelectedIcon: false,
          segments: [
            for (final angle in CameraAngle.values)
              ButtonSegment(value: angle, label: Text(angle.label(context))),
          ],
          selected: {selected},
          onSelectionChanged: (s) =>
              onChanged(value.copyWith(cameraAngle: s.single)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.tr(
            'Active: ${selected.shortName} · classes: $classes\n$pairing',
            'المستخدم: ${selected.shortName} · الفئات: $classes\n$pairing',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}

class _ZoneStatus extends StatelessWidget {
  const _ZoneStatus({required this.zone});

  final PoolZone zone;

  @override
  Widget build(BuildContext context) {
    final (label, color) = !zone.isDefined
        ? (
            context.tr(
              'Automatic: the pool is found by its water',
              'تلقائي: يُحدَّد المسبح من لون الماء',
            ),
            context.palette.accent,
          )
        : !zone.enabled
        ? (
            context.tr(
              'Drawn zone off: automatic',
              'المنطقة المرسومة متوقفة: تلقائي',
            ),
            context.palette.accent,
          )
        : (
            context.tr(
              'Zone on · ${zone.points.length} corners · '
                  '${zone.landscape ? 'landscape' : 'portrait'}',
              'المنطقة مفعّلة · ${zone.points.length} زوايا · ${zone.landscape ? 'عرضي' : 'طولي'}',
            ),
            context.palette.accent,
          );
    return Row(
      children: [
        Flexible(
          child: StatusBadge(label: label, color: color),
        ),
      ],
    );
  }
}

class _Esp32Address extends StatefulWidget {
  const _Esp32Address({required this.net});

  final RescueNetController net;

  @override
  State<_Esp32Address> createState() => _Esp32AddressState();
}

class _Esp32AddressState extends State<_Esp32Address> {
  late final TextEditingController _text = TextEditingController(
    text: widget.net.ip,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    keyboardType: TextInputType.url,
    autocorrect: false,
    decoration: InputDecoration(
      labelText: context.tr('ESP32 IP address / URL', 'عنوان ESP32 (IP / URL)'),
      hintText: '192.168.4.1',
      prefixIcon: Icon(Icons.lan_outlined),
    ),
    onChanged: (text) => widget.net.ip = text,
    onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
  );
}
