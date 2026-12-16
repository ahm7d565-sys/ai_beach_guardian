/// Offline content and keyword rules of the Rescue Assistant. No network, no
/// model: a query is matched to one of a fixed set of topics.
library;

enum GuideLanguage { arabic, english }

/// Declared in priority order: a tie between topics goes to the earlier one, so
/// "child not breathing" answers with the child steps, not the adult ones.
enum GuideTopic { child, cpr, drowning, cramps, esp32, alerts }

/// The order of the quick-action chips.
const quickTopics = [
  GuideTopic.cpr,
  GuideTopic.drowning,
  GuideTopic.child,
  GuideTopic.cramps,
  GuideTopic.esp32,
  GuideTopic.alerts,
];

class GuideAnswer {
  const GuideAnswer(this.title, this.steps, {this.note});

  final String title;
  final List<String> steps;

  /// A caution shown under the steps.
  final String? note;
}

extension GuideTopicText on GuideTopic {
  String chipLabel(GuideLanguage language) {
    final (english, arabic) = switch (this) {
      GuideTopic.cpr => ('CPR steps', 'خطوات الإنعاش'),
      GuideTopic.drowning => ('Drowning first aid', 'إسعاف الغريق'),
      GuideTopic.child => ('Child rescue', 'إنقاذ الأطفال'),
      GuideTopic.cramps => ('Muscle cramps', 'التشنج العضلي'),
      GuideTopic.esp32 => ('ESP32 check', 'فحص ESP32'),
      GuideTopic.alerts => ('Alert levels', 'مستويات الإنذار'),
    };
    return language == GuideLanguage.arabic ? arabic : english;
  }

  GuideAnswer answer(GuideLanguage language) =>
      language == GuideLanguage.arabic ? _arabic[this]! : _english[this]!;
}

/// Arabic if the text has any Arabic letter, else English.
GuideLanguage languageOf(String text) => RegExp(r'[ء-ي]').hasMatch(text)
    ? GuideLanguage.arabic
    : GuideLanguage.english;

/// How many of [keywords] occur in [query].
int keywordHits(String query, List<String> keywords) {
  final text = _normalize(query);
  return keywords.where((k) => _contains(text, k)).length;
}

/// The topic with the most keywords in [query], or null if none matches.
GuideTopic? matchTopic(String query) {
  final text = _normalize(query);
  GuideTopic? best;
  var bestHits = 0;
  for (final topic in GuideTopic.values) {
    final hits = _keywords[topic]!.where((k) => _contains(text, k)).length;
    if (hits > bestHits) {
      best = topic;
      bestHits = hits;
    }
  }
  return best;
}

/// Lower case, without Arabic diacritics, and with one spelling per letter.
String _normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[ً-ْـ]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

/// English keywords match from the start of a word ("kid" also finds "kids",
/// not "skid"). Arabic ones match anywhere, because prefixes attach to words.
bool _contains(String text, String keyword) {
  final key = _normalize(keyword);
  return languageOf(key) == GuideLanguage.arabic
      ? text.contains(key)
      : RegExp('\\b${RegExp.escape(key)}').hasMatch(text);
}

const _keywords = <GuideTopic, List<String>>{
  GuideTopic.child: [
    'child', 'kid', 'infant', 'baby', 'toddler', //
    'طفل', 'اطفال', 'رضيع', 'ولد صغير', 'بنت صغيره',
  ],
  GuideTopic.cpr: [
    'cpr', 'compression', 'resuscitat', 'not breathing', 'no breathing', //
    'no pulse', 'unconscious', 'unresponsive', 'metronome', 'heart',
    'انعاش', 'ضغطات', 'ضغط الصدر', 'لا يتنفس', 'ما يتنفس', 'مش بيتنفس',
    'فاقد الوعي', 'مغمي', 'نبض', 'القلب',
  ],
  GuideTopic.drowning: [
    'drown', 'first aid', 'submer', 'swallowed water', 'recovery position', //
    'غرق', 'غريق', 'اسعاف', 'بلع ماء', 'وضعيه الافاقه',
  ],
  GuideTopic.cramps: [
    'cramp', 'muscle', 'spasm', //
    'تشنج', 'شد عضلي', 'عضل', 'تقلص',
  ],
  GuideTopic.esp32: [
    'esp', 'hardware', 'device', 'rescue net', 'sensor', //
    'شبكه', 'جهاز', 'الاجهزه', 'حساس',
  ],
  GuideTopic.alerts: [
    'alert', 'alarm', 'warning', 'level', 'siren', 'missing', 'stationary', //
    'انذار', 'تنبيه', 'تحذير', 'مستوي', 'صفاره',
  ],
};

const _english = <GuideTopic, GuideAnswer>{
  GuideTopic.cpr: GuideAnswer(
    'CPR after drowning (adult)',
    [
      'Make sure you are safe. Get the person out of the water onto a firm, '
          'flat surface.',
      'Shout and tap. Open the airway (tilt head, lift chin) and check '
          'breathing for no more than 10 seconds. Gasping is not normal '
          'breathing.',
      'Have someone call the emergency number and fetch an AED.',
      'Not breathing normally: give 5 rescue breaths, 1 second each, until the '
          'chest rises.',
      'Push hard in the centre of the chest, 5–6 cm deep, 100–120 per minute. '
          'Let the chest rise fully.',
      'Continue with 30 compressions, then 2 breaths.',
      'Use the AED as soon as it arrives: dry the chest and follow its voice.',
      'Do not stop until the person breathes normally, help takes over, or you '
          'cannot continue.',
    ],
    note:
        'If you cannot or will not give breaths, do compressions without '
        'stopping. Breaths matter a lot after drowning.',
  ),
  GuideTopic.drowning: GuideAnswer(
    'Drowning first aid',
    [
      'Reach or throw before you go: use a pole, rope or float. Enter the water '
          'only if you are trained, and take a float.',
      'Call the emergency number, or tell a specific person to call.',
      'Out of the water, check response and breathing.',
      'Not breathing normally: start CPR with 5 rescue breaths.',
      'Breathing: lay them on their side (recovery position) and keep '
          'checking the breathing.',
      'Remove wet clothes if you can, and cover them to keep warm.',
      'Suspected dive or neck injury: move the head and neck as little as '
          'possible, but breathing comes first.',
    ],
    note:
        'Do not press the belly or hang them upside down to drain water. '
        'Everyone who nearly drowned needs a medical check, even if they seem '
        'fine.',
  ),
  GuideTopic.child: GuideAnswer(
    'Child and infant rescue',
    [
      'Get the child out of the water and shout for help.',
      'Check response and breathing for no more than 10 seconds.',
      'Not breathing normally: give 5 gentle rescue breaths, just enough to '
          'raise the chest. For an infant, cover mouth and nose, head level.',
      'Child: compress the centre of the chest with one or two hands, about '
          'one third of its depth (about 5 cm).',
      'Infant (under 1 year): use two thumbs or two fingers, about one third '
          'of the chest depth (about 4 cm).',
      'Rate 100–120 per minute, 30 compressions then 2 breaths (two trained '
          'rescuers: 15 and 2).',
      'Alone with no phone: do 1 minute of CPR, then go for help.',
    ],
    note:
        'Never shake a child. Any child pulled from the water in trouble '
        'needs a medical check.',
  ),
  GuideTopic.cramps: GuideAnswer(
    'Muscle cramps',
    [
      'In the water: stay calm, float on your back and call or wave for help.',
      'Get the swimmer out; throw a float or reach with a pole.',
      'Calf: straighten the leg and pull the toes gently towards the body.',
      'Thigh: front, bend the knee and bring the heel back; rear, straighten '
          'the leg and lean forward gently.',
      'Rest in the shade, massage gently and sip water.',
    ],
    note:
        'Chest pain, trouble breathing, confusion, or a cramp that does not '
        'ease needs medical help.',
  ),
  GuideTopic.esp32: GuideAnswer('ESP32 check', [
    'This app version does not communicate with any ESP32. It cannot test or '
        'report the device.',
    'The rescue net page is a simulation: no net moves when it counts down.',
    'Keep manual rescue equipment (float, rope, pole) at the pool.',
    'Watch the pool yourself and be ready to act without the net.',
  ], note: 'Do not rely on any automatic rescue hardware.'),
  GuideTopic.alerts: GuideAnswer(
    'Alert levels',
    [
      'Alerts work only while monitoring runs and a pool is in view. Drawing the '
          'pool zone makes them more precise.',
      'Level 1 WARNING: the swimmer looks like they are drowning over about '
          '2 seconds. Look at them now.',
      'Level 2 ALARM (drowning): the warning lasts about 3 more seconds '
          'without a break. Act now.',
      'Level 2 ALARM (missing): a swimmer disappears inside the zone for longer '
          'than the submersion time (default 4 s). Act now.',
      'Level 2 ALARM (still): a swimmer stays still for the stationary time '
          '(default 12 s), with a warning at half time.',
      'If switched on in the settings, a new live Level 2 alarm starts a '
          'simulated 10 s net countdown. Acknowledging the alarm cancels it.',
    ],
    note:
        'The app calls nobody and can miss a swimmer in trouble. It does not '
        'replace a lifeguard. IP camera and drone streams are not monitored.',
  ),
};

const _arabic = <GuideTopic, GuideAnswer>{
  GuideTopic.cpr: GuideAnswer(
    'الإنعاش القلبي الرئوي بعد الغرق (للبالغين)',
    [
      'تأكد من سلامتك، وأخرج المصاب من الماء إلى سطح صلب ومستوٍ.',
      'نادِه واربت عليه. افتح مجرى الهواء (أمِل الرأس وارفع الذقن) وتحقق من '
          'التنفس لمدة لا تزيد على 10 ثوانٍ. الشهقات المتقطعة ليست تنفساً '
          'طبيعياً.',
      'اطلب من شخص الاتصال بالطوارئ وإحضار جهاز الصدمات (AED).',
      'إذا لم يتنفس طبيعياً: أعطِ 5 أنفاس إنقاذ، كل نفَس ثانية واحدة حتى يرتفع '
          'الصدر.',
      'اضغط بقوة في منتصف الصدر بعمق 5–6 سم وبمعدل 100–120 ضغطة في الدقيقة، '
          'ودع الصدر يرتفع بالكامل.',
      'استمر: 30 ضغطة ثم نفَسان.',
      'استخدم جهاز الصدمات فور وصوله: جفف الصدر واتبع تعليماته الصوتية.',
      'لا تتوقف حتى يتنفس طبيعياً، أو يتولى المسعفون الأمر، أو تعجز عن '
          'الاستمرار.',
    ],
    note:
        'إذا لم تستطع إعطاء الأنفاس فواصل الضغطات دون توقف. الأنفاس مهمة '
        'جداً في حالات الغرق.',
  ),
  GuideTopic.drowning: GuideAnswer(
    'إسعاف الغريق',
    [
      'مدّ أو ارمِ قبل أن تنزل: استخدم عصا أو حبلاً أو طوافة. لا تنزل الماء إلا '
          'إذا كنت مدرباً، وخذ معك طوافة.',
      'اتصل بالطوارئ، أو كلّف شخصاً محدداً بالاتصال.',
      'بعد إخراجه من الماء تحقق من الاستجابة والتنفس.',
      'إذا لم يتنفس طبيعياً: ابدأ الإنعاش بـ 5 أنفاس إنقاذ.',
      'إذا كان يتنفس: ضعه على جانبه (وضعية الإفاقة) وراقب تنفسه باستمرار.',
      'انزع الملابس المبللة إن أمكن وغطّه ليبقى دافئاً.',
      'عند الاشتباه بإصابة الرقبة أو القفز في الماء: حرّك الرأس والرقبة أقل ما '
          'يمكن، لكن التنفس أولاً.',
    ],
    note:
        'لا تضغط على البطن ولا تقلبه رأساً على عقب لإخراج الماء. كل من تعرض '
        'للغرق يحتاج إلى فحص طبي حتى لو بدا بخير.',
  ),
  GuideTopic.child: GuideAnswer(
    'إنقاذ الأطفال والرضّع',
    [
      'أخرج الطفل من الماء واطلب المساعدة بصوت عالٍ.',
      'تحقق من الاستجابة والتنفس لمدة لا تزيد على 10 ثوانٍ.',
      'إذا لم يتنفس طبيعياً: أعطِ 5 أنفاس إنقاذ لطيفة تكفي لرفع الصدر. '
          'للرضيع: غطِّ الفم والأنف معاً والرأس في وضع مستوٍ.',
      'الطفل: اضغط منتصف الصدر بيد أو بيدين بعمق ثلث الصدر تقريباً (نحو 5 سم).',
      'الرضيع (أقل من سنة): استخدم إبهامين أو إصبعين بعمق ثلث الصدر تقريباً '
          '(نحو 4 سم).',
      'المعدل 100–120 في الدقيقة، 30 ضغطة ثم نفَسان (مسعفان مدربان: 15 ثم 2).',
      'إذا كنت وحدك دون هاتف: قم بالإنعاش دقيقة واحدة ثم اذهب لطلب المساعدة.',
    ],
    note:
        'لا تهزّ الطفل أبداً. أي طفل أُخرج من الماء وهو في خطر يحتاج إلى فحص '
        'طبي.',
  ),
  GuideTopic.cramps: GuideAnswer(
    'التشنج العضلي',
    [
      'في الماء: ابقَ هادئاً، اطفُ على ظهرك ونادِ أو لوّح طلباً للمساعدة.',
      'أخرج السبّاح من الماء: ارمِ له طوافة أو مدّ له عصا.',
      'بطّة الساق: افرد الرجل واسحب أصابع القدم بلطف نحو الجسم.',
      'الفخذ: من الأمام اثنِ الركبة وقرّب الكعب للخلف، ومن الخلف افرد الرجل '
          'ومِل للأمام بلطف.',
      'ارتَح في الظل، دلّك العضلة بلطف واشرب الماء على رشفات.',
    ],
    note:
        'ألم الصدر أو صعوبة التنفس أو التشوش أو تشنج لا يزول يستدعي مساعدة '
        'طبية.',
  ),
  GuideTopic.esp32: GuideAnswer('فحص ESP32', [
    'هذا الإصدار من التطبيق لا يتصل بأي جهاز ESP32، ولا يمكنه فحصه أو معرفة '
        'حالته.',
    'صفحة شبكة الإنقاذ محاكاة فقط: لا تتحرك أي شبكة عند انتهاء العد التنازلي.',
    'أبقِ معدات الإنقاذ اليدوية (طوافة، حبل، عصا) بجانب المسبح.',
    'راقب المسبح بنفسك وكن مستعداً للتصرف دون الشبكة.',
  ], note: 'لا تعتمد على أي جهاز إنقاذ آلي.'),
  GuideTopic.alerts: GuideAnswer(
    'مستويات الإنذار',
    [
      'لا تعمل التنبيهات إلا أثناء المراقبة ومع ظهور مسبح في الصورة. رسم منطقة '
          'المسبح يجعلها أدق.',
      'المستوى 1 (تحذير WARNING): يبدو السبّاح في حالة غرق خلال نحو ثانيتين. '
          'انظر إليه فوراً.',
      'المستوى 2 (إنذار ALARM - غرق): يستمر التحذير نحو 3 ثوانٍ إضافية دون '
          'انقطاع. تحرك فوراً.',
      'المستوى 2 (إنذار ALARM - اختفاء): يختفي سبّاح داخل المنطقة مدة أطول من '
          'زمن الغمر (الافتراضي 4 ثوانٍ). تحرك فوراً.',
      'المستوى 2 (إنذار ALARM - سكون): يبقى السبّاح بلا حركة طوال زمن السكون '
          '(الافتراضي 12 ثانية)، مع تحذير عند منتصف المدة.',
      'إذا فُعّل ذلك في الإعدادات، يبدأ كل إنذار حي جديد من المستوى 2 عداً '
          'تنازلياً وهمياً للشبكة مدته 10 ثوانٍ، ويلغيه تأكيد الإنذار.',
    ],
    note:
        'التطبيق لا يتصل بأحد وقد لا ينتبه لسبّاح في خطر، ولا يغني عن المنقذ. '
        'بث كاميرا IP والدرون غير مراقَب.',
  ),
};
