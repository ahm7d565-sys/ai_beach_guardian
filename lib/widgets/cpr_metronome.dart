import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/l10n/l10n.dart';
import '../theme/app_theme.dart';

const int cprBeatsPerMinute = 110;
const int cprCompressionsPerSet = 30;

/// Beat slots left free for the 2 breaths, about 5 s.
const int cprBreathBeats = 9;

/// Where the metronome is after a given time.
typedef CprBeat = ({
  /// 1..30 within the set, or 0 during the breath pause.
  int count,
  int set,
  bool breathing,

  /// 0..1 through the current beat.
  double phase,
});

/// Derived from the elapsed time alone, so late frames never shift the rhythm.
CprBeat cprBeatAt(Duration elapsed, {required bool withBreaths}) {
  final beats =
      elapsed.inMicroseconds *
      cprBeatsPerMinute /
      Duration.microsecondsPerMinute;
  final index = beats.floor();
  final length = cprCompressionsPerSet + (withBreaths ? cprBreathBeats : 0);
  final position = index % length;
  final breathing = position >= cprCompressionsPerSet;
  return (
    count: breathing ? 0 : position + 1,
    set: index ~/ length + 1,
    breathing: breathing,
    phase: beats - index,
  );
}

/// The tick of every compression. A phone that cannot play it still shows and
/// vibrates the beat.
class _Tick {
  Future<AudioPlayer>? _player;

  static Future<AudioPlayer> _open() async {
    final player = AudioPlayer();
    await player.setPlayerMode(PlayerMode.lowLatency);
    // Beside whatever else plays, such as a running alarm.
    await player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.assistanceSonification,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.none,
        ),
      ),
    );
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setSource(AssetSource('sounds/tick.wav'));
    return player;
  }

  Future<void> play() async {
    try {
      final player = await (_player ??= _open());
      await player.stop();
      await player.resume();
    } catch (error) {
      debugPrint('Metronome tick failed: $error');
    }
  }

  void dispose() =>
      _player?.then((player) => player.dispose()).catchError((Object _) {});
}

/// A 110 per minute chest-compression guide: a pulse to follow, with a tick and
/// a vibration on every beat.
class CprMetronome extends StatefulWidget {
  const CprMetronome({super.key, this.audible = true});

  /// Whether it starts with the tick and vibration on.
  final bool audible;

  @override
  State<CprMetronome> createState() => _CprMetronomeState();
}

class _CprMetronomeState extends State<CprMetronome>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _Tick _tick = _Tick();
  Duration _elapsed = Duration.zero;
  bool _withBreaths = true;
  late bool _audible = widget.audible;

  /// The last beat that was sounded.
  (int, int)? _sounded;

  @override
  void dispose() {
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    setState(() => _elapsed = elapsed);
    final beat = cprBeatAt(elapsed, withBreaths: _withBreaths);
    if (beat.breathing || _sounded == (beat.set, beat.count)) return;
    _sounded = (beat.set, beat.count);
    if (!_audible) return;
    HapticFeedback.mediumImpact();
    _tick.play();
  }

  void _setRunning(bool run) => setState(() {
    _elapsed = Duration.zero;
    _sounded = null;
    if (run) {
      _ticker.start();
    } else {
      _ticker.stop();
    }
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final running = _ticker.isActive;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.favorite, color: palette.alarm),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    context.tr(
                      'CPR Metronome · $cprBeatsPerMinute BPM',
                      'إيقاع الإنعاش · $cprBeatsPerMinute ضغطة/د',
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (running) ..._guide(context),
            FilledButton.icon(
              key: const ValueKey('metronome'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: running ? palette.surfaceHigh : palette.alarm,
                foregroundColor: running ? palette.textPrimary : Colors.white,
              ),
              onPressed: () => _setRunning(!running),
              icon: Icon(running ? Icons.stop : Icons.play_arrow),
              label: Text(
                running
                    ? context.tr('Stop', 'إيقاف')
                    : context.tr('Start the pulse', 'ابدأ الإيقاع'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _guide(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = context.palette;
    final beat = cprBeatAt(_elapsed, withBreaths: _withBreaths);
    final color = beat.breathing ? palette.accent : palette.alarm;
    // Full size and solid on the beat, then fading until the next one.
    final pulse = beat.breathing ? 1.0 : 1 - beat.phase;
    return [
      SizedBox(
        height: 180,
        child: Center(
          child: Container(
            width: 132 + 48 * pulse,
            height: 132 + 48 * pulse,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.2 + 0.8 * pulse),
              border: Border.all(color: color, width: 4),
            ),
            child: Text(
              beat.breathing ? '2' : '${beat.count}',
              style: theme.displayLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: pulse > 0.5 ? Colors.white : palette.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        beat.breathing
            ? context.tr('GIVE 2 BREATHS', 'أعطِ نفَسين')
            : context.tr('PUSH', 'اضغط'),
        textAlign: TextAlign.center,
        style: theme.titleLarge?.copyWith(color: color),
      ),
      Text(
        context.tr('Set ${beat.set}', 'المجموعة ${beat.set}'),
        textAlign: TextAlign.center,
        style: theme.bodySmall,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _withBreaths,
        // Restart, so the count begins at 1 in the new pattern.
        onChanged: (v) {
          _withBreaths = v;
          _ticker.stop();
          _setRunning(true);
        },
        title: Text(
          context.tr('Pause for 2 breaths (30:2)', 'وقفة لنفَسين (30:2)'),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _audible,
        onChanged: (v) => setState(() => _audible = v),
        title: Text(context.tr('Tick and vibrate', 'صوت واهتزاز')),
      ),
      const SizedBox(height: AppSpacing.sm),
    ];
  }
}
