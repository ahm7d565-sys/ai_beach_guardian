import 'package:flutter/widgets.dart';

import '../../models/incident.dart';
import '../../models/input_source.dart';
import '../../services/detector_models.dart';
import '../../services/drowning_filter.dart' show AlertLevel;
import '../../services/guardian_monitor.dart';
import '../../services/verification.dart';
import '../../state/rescue_net_controller.dart';
import 'l10n.dart';

// The detection engine speaks English (logs, tests, saved incidents). These
// give its states their names in the interface language.

extension InputSourceLabel on InputSource {
  String label(BuildContext context) => context.tr(title, switch (this) {
    InputSource.phoneCamera => 'كاميرا الهاتف',
    InputSource.testVideo => 'فيديو اختبار',
    InputSource.fixedCamera => 'كاميرا مسبح ثابتة (IP)',
    InputSource.drone => 'بث الدرون',
  });
}

/// [title] is an [InputSource.title], as saved in the incident log.
String sourceLabel(BuildContext context, String title) {
  for (final source in InputSource.values) {
    if (source.title == title) return source.label(context);
  }
  return title;
}

extension StreamUrlStatusLabel on StreamUrlStatus {
  String text(BuildContext context) => context.tr(label, switch (this) {
    StreamUrlStatus.notConfigured => 'غير مُعدّ',
    StreamUrlStatus.invalid => 'رابط غير صالح',
    StreamUrlStatus.saved => 'محفوظ · غير متصل',
  });
}

extension CameraAngleLabel on CameraAngle {
  String label(BuildContext context) => context.tr(title, switch (this) {
    CameraAngle.side => 'منظر جانبي',
    CameraAngle.overhead => 'منظر علوي',
  });
}

extension NetStateLabel on NetState {
  String text(BuildContext context) =>
      context.tr('$label (simulated)', switch (this) {
        NetState.lowered => 'منخفضة (محاكاة)',
        NetState.raised => 'مرفوعة (محاكاة)',
        NetState.stopped => 'إيقاف طارئ (محاكاة)',
      });
}

/// Which rule raised an alarm, in a few words.
extension AlarmReasonLabel on AlarmReason {
  String trigger(BuildContext context) => switch (this) {
    AlarmReason.drowning => context.tr(
      'Primary model: drowning',
      'النموذج الأساسي: غرق',
    ),
    AlarmReason.stationary => context.tr(
      'Stillness fallback',
      'قاعدة السكون الاحتياطية',
    ),
    AlarmReason.submerged => context.tr(
      'Submersion: did not resurface',
      'غمر: لم يظهر على السطح',
    ),
  };

  String explain(BuildContext context, int swimmer) => switch (this) {
    AlarmReason.stationary => context.tr(
      'Swimmer #$swimmer is not moving',
      'السبّاح رقم $swimmer لا يتحرك',
    ),
    AlarmReason.drowning => context.tr(
      'Swimmer #$swimmer has looked like they are drowning for several seconds',
      'السبّاح رقم $swimmer تظهر عليه علامات الغرق منذ عدة ثوانٍ',
    ),
    AlarmReason.submerged => context.tr(
      'Swimmer #$swimmer went under and has not resurfaced',
      'السبّاح رقم $swimmer غاص تحت الماء ولم يظهر بعد',
    ),
  };
}

extension IncidentStatusLabel on IncidentStatus {
  String text(BuildContext context) => switch (this) {
    IncidentStatus.active => context.tr('Alarm raised', 'إنذار نشط'),
    IncidentStatus.resolved => context.tr('Resolved', 'تم التعامل معه'),
  };
}

extension VerifiedByLabel on VerifiedBy {
  String text(BuildContext context) => context.tr(label, switch (this) {
    VerifiedBy.ai => 'تحقق ذكي',
    VerifiedBy.local => 'وضع محلي',
  });
}

/// What to show under the verdict: the AI's own sentence as written, or in plain
/// words why the phone decided alone. The engine's technical reason never
/// reaches the screen; it stays in the log.
String verificationReason(BuildContext context, VerifiedBy by, String reason) {
  if (by == VerifiedBy.ai || reason.isEmpty) return reason;
  return switch (reason) {
    'Offline' => context.tr(
      'No internet: decided on the phone.',
      'لا يوجد إنترنت: تم القرار على الهاتف.',
    ),
    'AI check timed out' => context.tr(
      'The second check took too long: decided on the phone.',
      'استغرق التحقق الإضافي وقتاً طويلاً: تم القرار على الهاتف.',
    ),
    _ => context.tr('Decided on the phone.', 'تم القرار على الهاتف.'),
  };
}

/// The engine's box labels (`#3 · SWIMMING · 82% · STILL 4s/12s`) in Arabic.
/// The mark after each word keeps the numbers beside it in order.
String arabicTag(String tag) {
  var text = tag;
  for (final (english, arabic) in _tagWords) {
    text = text.replaceAll(english, '$arabic\u200E');
  }
  return text;
}

/// The same for a status inside an Arabic sentence.
String arabicStatus(String status) =>
    arabicTag(status)
        .replaceAll('\u200E', '')
        .replaceAllMapped(RegExp(r'(\d)s\b'), (m) => '${m[1]} ث');

/// Longer phrases first: some contain others.
const _tagWords = [
  ('NOT MONITORED', 'غير مراقَب'),
  ('last seen here', 'آخر ظهور هنا'),
  ('outside zone', 'خارج المنطقة'),
  ('OUT_OF_WATER', 'خارج الماء'),
  ('out_of_water', 'خارج الماء'),
  ('not monitored', 'غير مراقَب'),
  ('ALARM IN', 'إنذار خلال'),
  ('SWIMMING', 'سباحة'),
  ('swimming', 'سباحة'),
  ('DROWNING', 'غرق'),
  ('drowning', 'غرق'),
  ('PERSON', 'شخص'),
  ('person', 'شخص'),
  ('MISSING', 'مفقود'),
  ('ALARM', 'إنذار'),
  ('STILL', 'ساكن'),
  ('LOST', 'غائب'),
  ('AVG', 'متوسط'),
];

extension AlertLevelLabel on AlertLevel {
  bool get isAlarm => this == AlertLevel.alarm;
}
