import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';

enum VideoTopic {
  floating(
    Bilingual('Floating & Treading', 'الطفو والثبات'),
    Icons.waves,
    Bilingual(
      'how to float and tread water beginners',
      'تعليم الطفو في السباحة للمبتدئين',
    ),
  ),
  swimming(
    Bilingual('Beginner Swimming', 'السباحة للمبتدئين'),
    Icons.pool,
    Bilingual('learn to swim for beginners', 'تعليم السباحة للمبتدئين'),
  ),
  selfRescue(
    Bilingual('Self-Rescue', 'إنقاذ النفس'),
    Icons.support,
    Bilingual('water self rescue techniques', 'كيف تنقذ نفسك من الغرق'),
  ),
  kids(
    Bilingual('Child Pool Safety', 'سلامة الأطفال'),
    Icons.child_care,
    Bilingual('child pool safety', 'سلامة الأطفال في المسبح'),
  ),
  rescue(
    Bilingual('CPR & Water Rescue', 'الإنعاش والإنقاذ'),
    Icons.favorite,
    Bilingual('CPR after drowning first aid', 'إسعاف الغريق والإنعاش القلبي'),
  );

  const VideoTopic(this.label, this.icon, this.search);

  final Bilingual label;
  final IconData icon;

  /// Finds more of the same on YouTube.
  final Bilingual search;
}

enum VideoLevel {
  everyone(Bilingual('Everyone', 'للجميع')),
  beginner(Bilingual('Beginner', 'مبتدئ')),
  intermediate(Bilingual('Intermediate', 'متوسط'));

  const VideoLevel(this.label);

  final Bilingual label;
}

/// One YouTube video. [title] describes it in both languages; [channel] is
/// whose it is.
class AcademyVideo {
  const AcademyVideo({
    required this.id,
    required this.topic,
    required this.title,
    required this.channel,
    required this.duration,
    this.level = VideoLevel.everyone,
    this.arabic = false,
  });

  final String id;
  final VideoTopic topic;
  final Bilingual title;
  final String channel;
  final String duration;
  final VideoLevel level;

  /// Spoken in Arabic, otherwise in English.
  final bool arabic;

  String get thumbnail => 'https://img.youtube.com/vi/$id/hqdefault.jpg';
}

/// Every one was checked to exist and play on 2026-12-16.
const List<AcademyVideo> academyVideos = [
  AcademyVideo(
    id: 'Xg6r3QcHjCk',
    topic: VideoTopic.floating,
    title: Bilingual('Float on your back', 'الطفو على الظهر'),
    channel: 'Christian Wedoy',
    duration: '4:00',
    level: VideoLevel.beginner,
  ),
  AcademyVideo(
    id: 'YV2K19gwXHc',
    topic: VideoTopic.floating,
    title: Bilingual('Floating in 3 steps', 'الطفو في 3 خطوات'),
    channel: 'Marwan Elbaroudy',
    duration: '3:06',
    level: VideoLevel.beginner,
    arabic: true,
  ),
  AcademyVideo(
    id: '9ZV-aryFEeU',
    topic: VideoTopic.floating,
    title: Bilingual(
      'Learning to float, step by step',
      'خطوات تعلم مهارة الطفو',
    ),
    channel: 'Dolphin Academy',
    duration: '4:47',
    level: VideoLevel.beginner,
    arabic: true,
  ),
  AcademyVideo(
    id: '7m8dzlVEPvI',
    topic: VideoTopic.floating,
    title: Bilingual(
      'Tread water in 10 minutes',
      'الثبات في الماء خلال 10 دقائق',
    ),
    channel: 'Rocket Swimming',
    duration: '6:11',
    level: VideoLevel.intermediate,
  ),
  AcademyVideo(
    id: 'KmOe1NEWgZQ',
    topic: VideoTopic.swimming,
    title: Bilingual(
      'Overcome the fear of water, float and glide',
      'التغلب على الخوف من الماء والطفو والانزلاق',
    ),
    channel: 'SWIM WELL',
    duration: '7:54',
    level: VideoLevel.beginner,
    arabic: true,
  ),
  AcademyVideo(
    id: 'VcR_-MqGNS0',
    topic: VideoTopic.swimming,
    title: Bilingual('Learn to swim in 4 steps', 'تعلم السباحة في 4 خطوات'),
    channel: 'Marwan Elbaroudy',
    duration: '1:36',
    level: VideoLevel.beginner,
    arabic: true,
  ),
  AcademyVideo(
    id: 'VNdUONyi2hU',
    topic: VideoTopic.swimming,
    title: Bilingual('How to swim, for beginners', 'كيف تسبح: للمبتدئين'),
    channel: 'Christian Wedoy',
    duration: '5:08',
    level: VideoLevel.beginner,
  ),
  AcademyVideo(
    id: 'Eggwe7Z0XVA',
    topic: VideoTopic.swimming,
    title: Bilingual('Basic swimming in 4 steps', 'أساسيات السباحة في 4 خطوات'),
    channel: 'Rocket Swimming',
    duration: '10:40',
    level: VideoLevel.beginner,
  ),
  AcademyVideo(
    id: 'OdCtZLFZmxQ',
    topic: VideoTopic.swimming,
    title: Bilingual(
      'How to breathe in freestyle',
      'طريقة التنفس في السباحة الحرة',
    ),
    channel: 'Global Triathlon Network',
    duration: '3:27',
    level: VideoLevel.intermediate,
  ),
  AcademyVideo(
    id: 'XiN5hvoouMk',
    topic: VideoTopic.selfRescue,
    title: Bilingual(
      'Float to live: 5 steps that save your life',
      'اطفُ لتنجو: 5 خطوات تنقذ حياتك',
    ),
    channel: 'RNLI',
    duration: '0:35',
  ),
  AcademyVideo(
    id: '6bLRr6OOhn0',
    topic: VideoTopic.selfRescue,
    title: Bilingual('Why floating saves lives', 'لماذا ينقذ الطفو الأرواح'),
    channel: 'RNLI',
    duration: '3:34',
  ),
  AcademyVideo(
    id: 'YRgq-saTbOM',
    topic: VideoTopic.selfRescue,
    title: Bilingual(
      'If you fall into deep water',
      'ماذا تفعل إذا سقطت في ماء عميق',
    ),
    channel: 'Rocket Swimming',
    duration: '3:27',
  ),
  AcademyVideo(
    id: 'Qcf9-TNo-nY',
    topic: VideoTopic.selfRescue,
    title: Bilingual(
      'Leg cramps: stop and prevent them',
      'تشنج الساق: إيقافه والوقاية منه',
    ),
    channel: "Skills N' Talents",
    duration: '2:14',
    level: VideoLevel.intermediate,
  ),
  AcademyVideo(
    id: 'FNg2w2wQwmY',
    topic: VideoTopic.kids,
    title: Bilingual('Water safety for kids', 'سلامة الأطفال حول الماء'),
    channel: 'Twinkl',
    duration: '4:03',
  ),
  AcademyVideo(
    id: '3YzjIgUms_Q',
    topic: VideoTopic.kids,
    title: Bilingual('5 tips to prevent drowning', '5 نصائح للوقاية من الغرق'),
    channel: 'Cleveland Clinic',
    duration: '2:32',
  ),
  AcademyVideo(
    id: 'R4348xEsMfA',
    topic: VideoTopic.kids,
    title: Bilingual(
      'Cartoon: reach or throw, don’t go',
      'كرتون: مدّ أو ارمِ ولا تنزل',
    ),
    channel: 'American Red Cross',
    duration: '2:13',
  ),
  AcademyVideo(
    id: 'h0FH9b1LiwY',
    topic: VideoTopic.kids,
    title: Bilingual(
      'What drowning really looks like',
      'كيف يبدو الغرق في الحقيقة',
    ),
    channel: 'Mayo Clinic',
    duration: '1:10',
  ),
  AcademyVideo(
    id: 'd-LIZx-fQDY',
    topic: VideoTopic.rescue,
    title: Bilingual(
      'The right first aid for drowning',
      'الطريقة الصحيحة لإسعاف الغريق',
    ),
    channel: 'وزارة الصحة السعودية',
    duration: '3:27',
    arabic: true,
  ),
  AcademyVideo(
    id: 'ye3IJWHaVEo',
    topic: VideoTopic.rescue,
    title: Bilingual('Hands-only CPR', 'الإنعاش باستخدام اليدين فقط'),
    channel: 'American Heart Association',
    duration: '1:11',
    arabic: true,
  ),
  AcademyVideo(
    id: 'BQNNOh8c8ks',
    topic: VideoTopic.rescue,
    title: Bilingual('CPR on an adult', 'الإنعاش القلبي للبالغين'),
    channel: 'St John Ambulance',
    duration: '3:56',
  ),
  AcademyVideo(
    id: '0aV9NS0ogiM',
    topic: VideoTopic.rescue,
    title: Bilingual('CPR on a child', 'الإنعاش القلبي للأطفال'),
    channel: 'St John Ambulance',
    duration: '4:22',
  ),
  AcademyVideo(
    id: 'avYRvVHAvfM',
    topic: VideoTopic.rescue,
    title: Bilingual('CPR on a baby', 'الإنعاش القلبي للرضّع'),
    channel: 'St John Ambulance',
    duration: '3:05',
  ),
  AcademyVideo(
    id: 'WyOkVhEEFQI',
    topic: VideoTopic.rescue,
    title: Bilingual(
      'Water rescue: reach, throw, row',
      'الإنقاذ المائي: مدّ، ارمِ، جدّف',
    ),
    channel: 'nashvillecorps',
    duration: '3:03',
    level: VideoLevel.intermediate,
  ),
];
