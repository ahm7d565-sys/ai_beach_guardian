import 'package:flutter/material.dart';

import '../../core/external_links.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/saver_logo.dart';
import '../../core/widgets/ui.dart';
import 'academy_videos.dart';

/// The Swim Safety Academy: a short list of good videos per topic.
class AcademyView extends StatefulWidget {
  const AcademyView({super.key});

  @override
  State<AcademyView> createState() => _AcademyViewState();
}

class _AcademyViewState extends State<AcademyView> {
  /// Null shows every topic.
  VideoTopic? _topic;

  @override
  Widget build(BuildContext context) {
    final videos = [
      for (final v in academyVideos)
        if (_topic == null || v.topic == _topic) v,
    ];
    // Videos in the interface language first.
    final arabic = context.isArabic;
    final ordered = [
      ...videos.where((v) => v.arabic == arabic),
      ...videos.where((v) => v.arabic != arabic),
    ];
    final topic = _topic;
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: [
              _chip(context, null, context.tr('All', 'الكل')),
              for (final t in VideoTopic.values)
                _chip(context, t, t.label.of(context)),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kContentWidth),
              child: ListView.separated(
                // Starts at the top again for another topic.
                key: ValueKey(_topic),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xl,
                ),
                itemCount: ordered.length + (topic == null ? 0 : 1),
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, i) => i < ordered.length
                    ? _VideoCard(ordered[i])
                    : OutlinedButton.icon(
                        onPressed: () => openYouTubeSearch(
                          context,
                          topic!.search.of(context),
                        ),
                        icon: const Icon(Icons.search),
                        label: Text(
                          context.tr('More on YouTube', 'المزيد على يوتيوب'),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(BuildContext context, VideoTopic? topic, String label) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
        child: ChoiceChip(
          avatar: topic == null ? null : Icon(topic.icon, size: 18),
          showCheckmark: false,
          label: Text(label),
          selected: _topic == topic,
          onSelected: (_) => setState(() => _topic = topic),
        ),
      );
}

class _VideoCard extends StatelessWidget {
  const _VideoCard(this.video);

  final AcademyVideo video;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final title = video.title.of(context);
    return Card(
      child: InkWell(
        key: ValueKey(video.id),
        onTap: () => openYouTube(context, id: video.id, search: title),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Thumbnail(video),
                  const Center(
                    child: CircleAvatar(
                      radius: 28,
                      backgroundColor: Color(0xB3000000),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 36,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: AppSpacing.sm,
                    bottom: AppSpacing.sm,
                    child: _Tag(video.duration),
                  ),
                  PositionedDirectional(
                    start: AppSpacing.sm,
                    bottom: AppSpacing.sm,
                    child: _Tag(video.arabic ? 'العربية' : 'English'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    [
                      video.channel,
                      video.level.label.of(context),
                      video.topic.label.of(context),
                    ].join(' · '),
                    style: theme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The picture from YouTube, or a drawn one while loading and offline.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail(this.video);

  final AcademyVideo video;

  @override
  Widget build(BuildContext context) {
    final placeholder = DecoratedBox(
      decoration: const BoxDecoration(gradient: SaverBrand.gradient),
      child: Align(
        alignment: const Alignment(0, -0.75),
        child: Icon(video.topic.icon, color: Colors.white38, size: 36),
      ),
    );
    return Image.network(
      video.thumbnail,
      fit: BoxFit.cover,
      cacheWidth: 640,
      excludeFromSemantics: true,
      frameBuilder: (context, child, frame, _) =>
          frame == null ? placeholder : child,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xCC000000),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
