import '../../models/first_aid_guide.dart';

/// Built-in answers of the assistant, for when Gemini cannot be reached. The
/// rescue topics come from the first-aid guide; these cover the rest.
enum OfflineTopic { floating, kids, learning, rules, selfRescue }

class OfflineAnswer {
  const OfflineAnswer(this.keywords, this.english, this.arabic);

  final List<String> keywords;
  final String english;
  final String arabic;
}

const Map<OfflineTopic, OfflineAnswer> offlineAnswers = {
  OfflineTopic.floating: OfflineAnswer(
    [
      'float', 'calm', 'panic', 'tread', 'afraid', 'fear', //
      'اطفو', 'طفو', 'هادئ', 'هدوء', 'اهدا', 'خوف', 'خائف', 'ذعر',
    ],
    'Staying calm and floating:\n'
        '• Stop fighting the water. Lean back as if lying on a bed.\n'
        '• Ears in the water, chin up, chest high, arms out to the sides.\n'
        '• Breathe in slowly and hold it for a moment: full lungs lift you.\n'
        '• Move hands and feet gently if your legs sink.\n'
        '• Once your breathing is calm, wave for help or swim to the edge.\n'
        'Practise in shallow water with someone beside you.',
    'للبقاء هادئاً والطفو:\n'
        '• توقف عن مقاومة الماء، ومِل إلى الخلف كأنك تستلقي على سرير.\n'
        '• الأذنان في الماء، الذقن للأعلى، الصدر مرتفع والذراعان مفتوحتان.\n'
        '• خذ نفَساً بطيئاً واحبسه لحظة: الرئتان الممتلئتان ترفعانك.\n'
        '• حرّك يديك وقدميك بلطف إذا نزلت ساقاك.\n'
        '• عندما يهدأ تنفسك لوّح طلباً للمساعدة أو اسبح نحو الحافة.\n'
        'تدرّب في ماء ضحل ومعك شخص آخر.',
  ),
  OfflineTopic.kids: OfflineAnswer(
    [
      'child', 'kid', 'children', 'baby', 'toddler', 'son', 'daughter', //
      'طفل', 'اطفال', 'اولاد', 'ابني', 'ابنتي', 'رضيع',
    ],
    'Pool safety for children:\n'
        '• Stay within arm’s reach, with your phone away. Drowning is quick '
        'and silent.\n'
        '• Name one adult who watches, and change every 15 minutes.\n'
        '• Fence the pool on all sides, with a gate that closes itself.\n'
        '• Use a fitted life jacket. Armbands and inflatables are toys.\n'
        '• No running, no pushing, feet first into the water.\n'
        '• Take toys out of the pool after swimming.\n'
        '• Start swimming lessons early, and learn CPR yourself.',
    'سلامة الأطفال في المسبح:\n'
        '• ابقَ على بُعد ذراع منهم واترك الهاتف. الغرق سريع وصامت.\n'
        '• حدّد شخصاً بالغاً واحداً للمراقبة، وبدّلوا كل 15 دقيقة.\n'
        '• سوّر المسبح من كل الجهات ببوابة تُغلق تلقائياً.\n'
        '• استخدم سترة نجاة بالمقاس المناسب. العوامات المنفوخة ألعاب فقط.\n'
        '• ممنوع الركض والدفع، والنزول بالقدمين أولاً.\n'
        '• أخرج الألعاب من المسبح بعد السباحة.\n'
        '• ابدأ دروس السباحة مبكراً، وتعلّم الإنعاش بنفسك.',
  ),
  OfflineTopic.learning: OfflineAnswer(
    [
      'learn', 'swim', 'beginner', 'breath', 'stroke', 'freestyle', 'kick', //
      'اتعلم', 'تعلم', 'سباحه', 'اسبح', 'مبتدئ', 'حره', 'ضربات',
    ],
    'Learning to swim, in order:\n'
        '1. Get used to the water: face in, blow bubbles.\n'
        '2. Float on your back, then on your front.\n'
        '3. Push off the wall and glide.\n'
        '4. Add a gentle kick from the hips, with loose ankles.\n'
        '5. Add the arms, and breathe to the side.\n'
        'Short lessons two or three times a week work best. Stay where you can '
        'stand, with a teacher or a good swimmer. The Academy has videos for '
        'every step.',
    'تعلم السباحة بالترتيب:\n'
        '1. التأقلم مع الماء: ضع وجهك فيه وأخرج الفقاعات.\n'
        '2. الطفو على الظهر ثم على البطن.\n'
        '3. الدفع من الحائط والانزلاق.\n'
        '4. ضربات رجلين خفيفة من الورك مع كاحلين مرتخيين.\n'
        '5. أضف الذراعين وتنفس من الجانب.\n'
        'الحصص القصيرة مرتين أو ثلاثاً في الأسبوع هي الأفضل. ابقَ في عمق '
        'تستطيع الوقوف فيه مع مدرب أو سبّاح جيد. في الأكاديمية فيديو لكل خطوة.',
  ),
  OfflineTopic.rules: OfflineAnswer(
    [
      'rule', 'pool safety', 'owner', 'fence', 'prevent', 'chlorine', //
      'قواعد', 'قوانين', 'سلامه المسبح', 'حمام سباحه', 'وقايه', 'سور', 'كلور',
    ],
    'Pool safety rules:\n'
        '• Never swim alone, or after alcohol or sedating medicine.\n'
        '• Keep a float, a rope and a pole at the pool.\n'
        '• Show the depth, and allow diving only in deep water.\n'
        '• Fence the pool and keep the gate closed.\n'
        '• Keep the water clear enough to see the bottom.\n'
        '• Know the address to give to the emergency operator.\n'
        'SAVER helps you watch. It does not replace a lifeguard.',
    'قواعد السلامة في المسبح:\n'
        '• لا تسبح وحدك أبداً، ولا بعد تناول أدوية تسبب النعاس.\n'
        '• احتفظ بطوافة وحبل وعصا بجانب المسبح.\n'
        '• وضّح العمق، واسمح بالقفز في الماء العميق فقط.\n'
        '• سوّر المسبح وأبقِ البوابة مغلقة.\n'
        '• حافظ على صفاء الماء بحيث يُرى القاع.\n'
        '• اعرف العنوان الذي ستعطيه لموظف الطوارئ.\n'
        'يساعدك SAVER في المراقبة، لكنه لا يغني عن المنقذ.',
  ),
  OfflineTopic.selfRescue: OfflineAnswer(
    [
      'tired', 'rip', 'current', 'deep water', 'fall in', 'help myself', //
      'sea', 'beach', 'تعبت', 'تيار', 'بحر', 'شاطئ', 'ماء عميق', 'انقذ نفسي',
    ],
    'In trouble in the water yourself:\n'
        '• Float on your back first, until your breathing is calm.\n'
        '• Raise one arm and call for help.\n'
        '• In a rip current do not swim against it. Float, or swim along the '
        'shore until it lets go, then back in.\n'
        '• With a cramp, float and pull the toes towards you.\n'
        '• Keep your clothes on: they hold air and warmth at first.',
    'إذا تعرضت أنت للخطر في الماء:\n'
        '• اطفُ على ظهرك أولاً حتى يهدأ تنفسك.\n'
        '• ارفع ذراعاً واحدة واطلب المساعدة.\n'
        '• في التيار الساحب لا تسبح عكسه. اطفُ أو اسبح بموازاة الشاطئ حتى '
        'تخرج منه ثم عُد.\n'
        '• عند التشنج اطفُ واسحب أصابع القدم نحوك.\n'
        '• أبقِ ملابسك: فهي تحفظ الهواء والدفء في البداية.',
  ),
};

/// Always answers: with the best match, or with what it can help with.
String offlineAnswer(String question, {required bool arabic}) {
  final language = arabic ? GuideLanguage.arabic : GuideLanguage.english;
  final rescue = matchTopic(question);
  // Someone may be in danger: the rescue steps come before any tip.
  if (rescue == GuideTopic.cpr || rescue == GuideTopic.drowning) {
    return guideText(rescue!, language);
  }
  OfflineAnswer? best;
  var bestHits = 0;
  for (final answer in offlineAnswers.values) {
    final hits = keywordHits(question, answer.keywords);
    if (hits > bestHits) {
      best = answer;
      bestHits = hits;
    }
  }
  if (best != null) return arabic ? best.arabic : best.english;
  if (rescue != null) return guideText(rescue, language);
  return arabic
      ? 'أعمل الآن دون إنترنت. اسألني عن: الطفو والهدوء في الماء، إسعاف '
            'الغريق، الإنعاش القلبي، سلامة الأطفال، تعلم السباحة، أو قواعد '
            'المسبح. في حالة الطوارئ اتصل بالإسعاف فوراً.'
      : 'I am working offline right now. Ask me about floating and staying '
            'calm, drowning first aid, CPR, children at the pool, learning to '
            'swim, or pool rules. In an emergency, call for help first.';
}

String guideText(GuideTopic topic, GuideLanguage language) {
  final answer = topic.answer(language);
  return [
    '${answer.title}:',
    for (final (i, step) in answer.steps.indexed) '${i + 1}. $step',
    ?answer.note,
  ].join('\n');
}
