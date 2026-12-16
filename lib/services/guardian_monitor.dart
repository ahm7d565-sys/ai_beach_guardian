import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../config/detection_config.dart';
import 'close_up.dart';
import 'detection.dart';
import 'drowning_filter.dart';
import 'guardian_settings.dart';
import 'human_gate.dart';
import 'pool_zone.dart';
import 'tracker.dart';
import 'verification.dart';
import 'water_scene.dart';
import 'yolo_postprocessor.dart' show kDisplayConfidence;

enum AlarmReason {
  submerged,
  stationary,

  /// Classified as drowning, without a break, for the Rule 1 warning time plus
  /// [DrowningScoreRule.alarmSeconds].
  drowning,
}

/// A latched Level 2 alert, kept until acknowledged.
class DrowningAlarm {
  const DrowningAlarm(
    this.trackId,
    this.reason, {
    this.lastBox,
    this.box,
    this.seconds = 0,
    this.verification = const Verification.local(),
  });

  DrowningAlarm verified(Verification verification) => DrowningAlarm(
    trackId,
    reason,
    lastBox: lastBox,
    box: box,
    seconds: seconds,
    verification: verification,
  );

  /// Where the person was when the alarm was raised.
  final Rect? box;

  /// How long the danger had lasted by then.
  final double seconds;

  /// Who confirmed the alarm.
  final Verification verification;

  /// Where a submerged swimmer was last seen.
  final Rect? lastBox;

  final int trackId;
  final AlarmReason reason;
}

/// A track as it should be drawn.
class TrackedPerson {
  const TrackedPerson({
    required this.id,
    required this.detection,
    required this.level,
    required this.monitored,
    this.drowningScore = 0,
    this.stillSeconds,
    this.stillTime,
    this.stillTimeout = 0,
    this.lostSeconds = 0,
    this.trail = const [],
    this.armed = false,
    this.strong = true,
    this.alarmIn,
    this.alarmAfter = DrowningScoreRule.alarmSeconds,
    this.humanHits = 0,
    this.waterAround,
  });

  /// Evidence for the human and water gates, for the debug log.
  final int humanHits;
  final double? waterAround;

  /// The full length of the countdown that [alarmIn] counts down.
  final double alarmAfter;

  /// How far a running countdown towards a Level 2 alarm has got, 0..1, or
  /// null when none runs: the sustained drowning countdown, else the
  /// stationary timer of a track that can raise alarms.
  double? get alarmProgress {
    if (level == AlertLevel.alarm) return null;
    final left = alarmIn;
    if (left != null && alarmAfter > 0) {
      return (1 - left / alarmAfter).clamp(0.0, 1.0);
    }
    final still = stillTime;
    if (armed && monitored && still != null && still >= 1 && stillTimeout > 0) {
      return (still / stillTimeout).clamp(0.0, 1.0);
    }
    return null;
  }

  /// Seconds left before a sustained drowning warning becomes an alarm, while
  /// that countdown runs.
  final double? alarmIn;

  final int id;
  final Detection detection;
  final AlertLevel level;

  /// Whether the track has enough evidence to raise a Level 2 alarm
  /// ([GuardianMonitor.isArmed]).
  final bool armed;

  /// Whether the current detection reaches its class threshold. Below it the
  /// person is boxed (tracking floor) but a drowning class is not flagged.
  final bool strong;

  /// Whether the drowning rules apply, which needs an active pool zone.
  final bool monitored;

  /// Rolling average of the drowning confidence (Rule 1).
  final double drowningScore;

  /// Time without horizontal progress, when it is the reason for the level.
  final double? stillSeconds;

  /// The running stationary timer and its limit, while that rule is on.
  final double? stillTime;
  final double stillTimeout;

  /// Time since the last match, while the box is only being held (coasting).
  final double lostSeconds;

  /// Recent centroids, oldest first.
  final List<Offset> trail;

  /// Whether the detector currently classifies this person as drowning,
  /// before any rule has confirmed it: shown as "checking".
  bool get checking =>
      lostSeconds == 0 && strong && detection.state == SwimmerState.drowning;

  String get status {
    final state = detection.label.toUpperCase();
    return switch (level) {
      AlertLevel.none => '$state${_details()}',
      AlertLevel.warning => _details(warning: true).substring(3),
      AlertLevel.alarm => 'ALARM',
    };
  }

  /// The label drawn on the box, `#ID · STATUS · NN%`, then any reason or
  /// running timer.
  String get tag {
    final state = detection.label.toUpperCase();
    final confidence = '${(detection.confidence * 100).round()}%';
    return switch (level) {
      AlertLevel.none =>
        '#$id · $state${checking ? '?' : ''} · $confidence'
            '${_details(tag: true)}',
      AlertLevel.warning =>
        '#$id · $state · $confidence${_details(warning: true, tag: true)}',
      AlertLevel.alarm => '#$id · ALARM · $state · $confidence',
    };
  }

  /// What follows the class: the warning reason or the running timers, each
  /// starting with ' · '. On the box ([tag]) the rolling score reads `AVG`.
  String _details({bool warning = false, bool tag = false}) {
    // Only armed tracks coast; a weak one never shows a LOST timer.
    final lost = lostSeconds > 0 && armed
        ? ' · LOST ${lostSeconds.toStringAsFixed(1)}s'
        : '';
    if (!monitored) {
      return tag ? ' · NOT MONITORED$lost' : ' (not monitored)$lost';
    }
    if (warning) {
      final still = stillSeconds;
      final countdown = alarmIn;
      final score = '${(drowningScore * 100).round()}%';
      final reason = still != null
          ? 'STILL ${still.toStringAsFixed(1)}s'
          : '${tag ? 'AVG' : 'DROWNING'} $score'
                '${countdown == null ? '' : ' · ALARM IN ${countdown.toStringAsFixed(1)}s'}';
      return ' · $reason$lost';
    }
    final timer = stillTime;
    final idle = timer != null && timer >= 1
        ? ' · STILL ${timer.floor()}s/${stillTimeout.round()}s'
        : '';
    return '$idle$lost';
  }
}

/// A detection of the latest frame that is not drawn as a tracked person:
/// its track is not confirmed yet, or it lies outside the pool zone.
class Sighting {
  const Sighting(this.detection, {required this.insideZone});

  final Detection detection;

  /// False when the pool zone applies and the person's bottom-center is
  /// outside it; such people are never tracked.
  final bool insideZone;
}

/// A swimmer who vanished inside the pool and is being timed (Rule 3).
class MissingPerson {
  const MissingPerson({
    required this.id,
    required this.box,
    required this.seconds,
    required this.timeout,
    this.trail = const [],
  });

  final int id;

  /// Last known position.
  final Rect box;
  final double seconds;

  /// The alarm is raised when [seconds] exceeds this.
  final double timeout;

  final List<Offset> trail;

  String get countdown =>
      'MISSING ${seconds.toStringAsFixed(1)}s / ${timeout.round()}s';
}

/// What the monitor concluded after the latest frame.
class MonitorSnapshot {
  const MonitorSnapshot({
    this.people = const [],
    this.missing = const [],
    this.alarms = const [],
    this.bystanders = const [],
    this.sightings = const [],
    this.maskActive = false,
    this.autoZone = false,
    this.pending = const [],
    this.dismissal,
    this.poolDetected = true,
    this.graceSeconds = 0,
    this.waterCoverage = 0,
    this.waterTexture = 0,
  });

  /// Candidate alarms waiting for the second-stage check; not sounding yet.
  final List<DrowningAlarm> pending;

  /// A candidate the second stage has just dismissed.
  final Verification? dismissal;

  /// Whether the water gate sees a pool. False means Standby: nothing can
  /// raise an alarm.
  final bool poolDetected;

  /// Seconds left of the startup grace period.
  final double graceSeconds;

  /// Share of the watched area that looks like water.
  final double waterCoverage;

  /// Its mean brightness step ([WATER_TEXTURE_MIN]).
  final double waterTexture;

  /// Detections that passed their class threshold but are not tracked people
  /// (yet). Drawn so that every detected person has a box.
  final List<Sighting> sightings;

  /// Confirmed swimmers, visible or briefly coasting.
  final List<TrackedPerson> people;

  /// Swimmers currently submerged or missing.
  final List<MissingPerson> missing;

  /// Alarms not yet acknowledged.
  final List<DrowningAlarm> alarms;

  /// People out of the water: shown, never tracked.
  final List<Detection> bystanders;

  /// Whether the pool zone was applied. All drowning rules need it.
  final bool maskActive;

  /// Whether that zone is the pool itself, found automatically.
  final bool autoZone;

  /// The most worrying person among those warned about.
  TrackedPerson? get warning {
    TrackedPerson? worst;
    for (final p in people) {
      if (p.level != AlertLevel.warning) continue;
      if (worst == null || p.drowningScore > worst.drowningScore) worst = p;
    }
    return worst;
  }

  AlertLevel get level => alarms.isNotEmpty
      ? AlertLevel.alarm
      : warning != null || pending.isNotEmpty
      ? AlertLevel.warning
      : AlertLevel.none;
}

/// A swimmer being timed since vanishing. Kept by the monitor, because it must
/// outlive the lost track in the tracker.
class _Submersion {
  _Submersion(this.id, this.box, this.since, this.size, this.trail);

  final int id;
  final Rect box;
  final double since;

  /// Average box size, as a fraction of the shorter image side.
  final double size;
  final List<Offset> trail;
}

/// Pool mask, tracking and the drowning rules for a stream of frames.
///
/// No rule can raise an alarm unless every gate is open: a pool is in view, the
/// startup grace period is over, and the track is a verified human surrounded
/// by water.
class GuardianMonitor {
  GuardianMonitor({
    this.graceSeconds = STARTUP_GRACE_SECONDS,
    this.cooldownSeconds = ALERT_COOLDOWN_SECONDS,
    Duration Function()? clock,
  }) : _gated = true,
       _clock = clock ?? _realTime();

  /// The temporal rules alone, without water, human, shape and startup gates.
  @visibleForTesting
  GuardianMonitor.rulesOnly()
    : _gated = false,
      graceSeconds = 0,
      cooldownSeconds = 0,
      _clock = _realTime();

  static Duration Function() _realTime() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  final bool _gated;

  /// Real time, for the startup period. Frame times will not do: those of a
  /// test video advance only as fast as it is analyzed.
  final Duration Function() _clock;

  /// How long after the first frame alarms stay off, in real seconds.
  final double graceSeconds;

  /// How long an acknowledged swimmer cannot alarm again, unless they go under.
  final double cooldownSeconds;

  /// How long a dismissed candidate stays on screen.
  static const double dismissalSeconds = 6;

  /// A swimmer vanishing within this many box sizes of the zone outline may
  /// simply have left the pool.
  static const double borderBoxSizes = 1.0;

  /// A new track appearing within this many box sizes of where a swimmer
  /// vanished is taken to be that swimmer resurfacing (Rule 2).
  static const double resurfaceBoxSizes = 2.5;

  /// After a longer pause between frames nothing is known about what happened,
  /// so tracking starts over.
  static const double maxFrameGapSeconds = 3;

  /// Shorter gaps are ordinary detector flicker and are not shown.
  static const double missingGraceSeconds = 0.5;

  /// A lost track keeps its box this long, unless it is shown as missing.
  static const double coastSeconds = 1.0;

  /// Evidence a track needs before it can raise a Level 2 alarm (stationary or
  /// submersion): followed this long ...
  static const double armSeconds = 1.5;

  /// ... with this many detections above the class threshold ...
  static const int armStrongHits = 3;

  // ... and, outside of tests, at least one frame run of [CONFIRMATION_FRAMES]
  // and [HUMAN_CHECKS] confirmations by the person net. A person found only by
  // that net can then raise the stillness alarm, the fallback for a swimmer the
  // drowning detector misses; being tracked as submerged needs the detector.

  /// Whether [track] may run the stationary timer: armed, and its current
  /// detection above its class threshold and
  /// [GuardianSettings.stationaryMinConfidence]. (A tracked detection is
  /// already inside the zone by [PoolZone.containsBox].)
  bool _stationaryEligible(Track track, GuardianSettings settings) =>
      _canAlarm(track) &&
      settings.isStrong(track.detection) &&
      track.detection.confidence >=
          GuardianSettings.stationaryMinConfidence - 1e-9;

  /// The stationary timer of [track], counted only from when it became
  /// eligible; null while it is not.
  double? _stillFor(Track track, double now) {
    final since = _stillSince[track.id];
    if (since == null) return null;
    return math.min(_stationary.stillSecondsOf(track.id), now - since);
  }

  /// Whether [track] carries enough evidence to raise a Level 2 alarm. Without
  /// this, a two-frame false positive (a reflection, a pool toy) that then
  /// vanished was timed as a submerged swimmer and raised the alarm.
  bool isArmed(Track track) =>
      track.confirmed &&
      track.longestRun >= CONFIRMATION_FRAMES &&
      (_gated ? _isSwimmer(track) : track.fromPrimary) &&
      track.strongHits >= armStrongHits &&
      track.lastSeen - track.firstSeen >= armSeconds - 1e-6;

  /// Whether [track] is a person: the person net agreed often enough, or the
  /// drowning detector kept seeing it inside the water, with a sign of life.
  static bool _isSwimmer(Track track) =>
      track.humanHits >= HUMAN_CHECKS ||
      (track.insideHits >= IN_WATER_CHECKS &&
          (track.moved || track.insideDrowning >= IN_WATER_DROWNING_CHECKS));

  /// Repeated `drowning` within [FAST_DROWNING_WINDOW]: someone struggling, who
  /// may drift too much for the stillness rule but does not get anywhere.
  bool _isStruggling(Track track, double until) {
    final window = [
      for (final s in track.recent)
        if (until - s.time <= FAST_DROWNING_WINDOW + 1e-6) s,
    ];
    final drowning = window.where((s) => s.drowning).length;
    if (drowning < FAST_DROWNING_FRAMES ||
        drowning < FAST_DROWNING_SHARE * window.length) {
      return false;
    }
    // In units of the shorter image side, like every distance here.
    final sx = math.max(_aspectRatio, 1.0);
    final sy = math.max(1 / _aspectRatio, 1.0);
    final size = (track.meanWidth * sx + track.meanHeight * sy) / 2;
    var range = 0.0;
    for (final (i, a) in window.indexed) {
      for (final b in window.skip(i + 1)) {
        final way = b.center - a.center;
        range = math.max(range, Offset(way.dx * sx, way.dy * sy).distance);
      }
    }
    return range <= FAST_DROWNING_MAX_MOVE * size;
  }

  bool _inWater(Track track) =>
      !_waterChecked ||
      ((track.waterAround ?? 0) >= PERSON_SURROUNDING_WATER_RATIO &&
          (!_auto ||
              (track.waterBelow ?? 0) >= PERSON_SURROUNDING_WATER_RATIO));

  /// Armed, and in the water.
  bool _canAlarm(Track track) => isArmed(track) && _inWater(track);

  bool get _waterChecked => _gated && _settings.waterGate;

  /// Whether a box can be a person at all: not a speck, not the whole frame,
  /// not a thin strip.
  /// Inside the water ([isInside]), distant and small swimmers count too.
  static bool isPlausible(
    Rect box,
    double aspectRatio, {
    bool isInside = false,
  }) {
    final area = box.width * box.height;
    final least = isInside ? IN_WATER_MIN_BOX_AREA : MIN_BOX_AREA;
    if (area < least || area > MAX_BOX_AREA) return false;
    final ratio = box.width * aspectRatio / box.height;
    return ratio <= MAX_BOX_ELONGATION && ratio >= 1 / MAX_BOX_ELONGATION;
  }

  final WaterGate _water = WaterGate();

  final HumanGate _humans = HumanGate();
  final CloseUpPlanner _closeUps = CloseUpPlanner();

  /// Where the pool is, smoothed; used while no hand-drawn zone applies.
  Rect? _poolArea;

  /// Whether the zone in force was found automatically.
  bool _auto = false;

  /// The automatic zone for frames of this shape, or null without a pool. The
  /// detector can focus on it as on a hand-drawn one.
  PoolZone? autoZone(double aspectRatio) {
    final area = _poolArea;
    return area == null || !_water.detected
        ? null
        : PoolZone.around(area, aspectRatio: aspectRatio);
  }

  /// Regions of the next frame in which the person net should look closer.
  List<Rect> nextLooks(double aspectRatio) {
    final now = _lastFrame;
    return now == null
        ? const []
        : _humans.nextLooks(
            now,
            aspectRatio: aspectRatio,
            isStrong: _settings.isStrong,
          );
  }

  /// The part of the next frame that the drowning detector should look at a
  /// second time. [pool] is the region it looks at anyway.
  Rect? nextCloseUp(Rect? pool, double aspectRatio) {
    final now = _lastFrame;
    return now == null || pool == null || (_waterChecked && !_water.detected)
        ? null
        : _closeUps.next(pool, aspectRatio: aspectRatio, now: now);
  }

  void _followPool(Rect? area) {
    if (area == null) return;
    _poolArea = _poolArea == null ? area : Rect.lerp(_poolArea, area, 0.2);
  }

  /// When this run of frames began, on [_clock].
  Duration? _startedAt;

  double get _graceLeft {
    final started = _startedAt;
    if (started == null) return 0;
    final passed = (_clock() - started).inMicroseconds / 1e6;
    return math.max(0, graceSeconds - passed);
  }

  /// Since when the rules have applied without a break.
  double? _activeSince;

  /// Alarms waiting for [resolve].
  final List<DrowningAlarm> _pending = [];

  /// Tracks that may not alarm before a time: just dismissed or acknowledged.
  final Map<int, double> _quietUntil = {};

  /// The same for everyone, after the second stage saw no pool.
  double _allQuietUntil = double.negativeInfinity;

  ({Verification result, double time})? _dismissed;

  final ByteTracker _tracker = ByteTracker();
  final DrowningScoreRule _score = DrowningScoreRule();
  final StationaryRule _stationary = StationaryRule();
  final List<DrowningAlarm> _alarms = [];
  final Map<int, _Submersion> _submerged = {};

  /// Tracks that already accounted for a resurfaced swimmer.
  final Set<int> _resurfaced = {};

  /// Since when each track has been eligible for the stationary timer
  /// ([_stationaryEligible]), and when it last was: [STILLNESS_DIP_SECONDS]
  /// without it resets the timer.
  final Map<int, double> _stillSince = {};
  final Map<int, double> _stillSeen = {};

  double? _lastFrame;
  double _aspectRatio = 1;
  bool _maskActive = false;

  /// Whether the rules apply: zone on, pool in view, startup over.
  bool _active = false;
  bool _holdAlarms = false;
  bool _stationaryEnabled = false;
  GuardianSettings _settings = const GuardianSettings();
  List<MissingPerson> _missing = const [];
  List<Detection> _bystanders = const [];
  List<Sighting> _sightings = const [];

  List<DrowningAlarm> get alarms => List.unmodifiable(_alarms);

  /// Processes one frame captured at [now] seconds on a monotonic clock.
  ///
  /// [personNetSkipped]: the person safety net is on but did not run on this
  /// frame (Balanced mode). Tracks it last saw are then held rather than lost,
  /// so that skipping never starts a submersion timer.
  ///
  /// [water] is the frame's water map and [persons] what the person net found
  /// (null when it did not run), [closerLooks] what it found around
  /// [nextLooks]. [closeUp] is the region of [nextCloseUp] that was looked at:
  /// tracks last seen in another one are held. With
  /// [holdAlarms], alarms become [MonitorSnapshot.pending] until [resolve].
  MonitorSnapshot process(
    List<Detection> detections, {
    required double now,
    required double aspectRatio,
    required GuardianSettings settings,
    required PoolZone zone,
    bool personNetSkipped = false,
    WaterMap? water,
    List<Detection>? persons,
    List<Detection> closerLooks = const [],
    Rect? closeUp,
    bool holdAlarms = false,
  }) {
    final last = _lastFrame;
    if (last != null && now - last > maxFrameGapSeconds) interrupt();
    _lastFrame = now;
    _aspectRatio = aspectRatio;
    _settings = settings;
    _holdAlarms = holdAlarms;
    _startedAt ??= _clock();

    if (_waterChecked) {
      final manual = zone.appliesTo(aspectRatio);
      _water.update(
        water?.measure(
              zone: manual ? zone : null,
              people: [
                for (final p in persons ?? const <Detection>[])
                  if (p.confidence >= PERSON_CONF) p.box,
              ],
            ) ??
            (coverage: 0, texture: 0),
        now,
        minRatio: settings.waterMinRatio * (manual ? 1 : 0.5),
      );
      _followPool(water?.poolRect);
    }
    // A hand-drawn zone comes first; otherwise the pool itself is the zone.
    final automatic = zone.appliesTo(aspectRatio) || !_waterChecked
        ? null
        : autoZone(aspectRatio);
    _auto = automatic != null;
    zone = automatic ?? zone;
    final gateWater = _waterChecked ? water : null;
    final poolOnly = !zone.appliesTo(aspectRatio) || _auto;
    bool encloses(Rect box) =>
        gateWater?.encloses(box, poolOnly: poolOnly) ?? false;
    if (_gated) {
      _suspect(detections, now, encloses);
      _humans.see([...?persons, ...closerLooks], now);
      detections = _humans.apply(
        detections,
        verified: [
          for (final t in _tracker.tracks)
            if (t.humanHits >= HUMAN_CHECKS) t.box,
        ],
        followed: [
          for (final t in _tracker.tracks)
            if (t.visible) t.box,
        ],
        water: gateWater,
        poolOnly: poolOnly,
      );
      detections = onePerPerson(detections, isTrackable: settings.isTrackable);
    }

    final masked = zone.appliesTo(aspectRatio);
    _maskActive = masked;
    _bystanders = [
      for (final d in detections)
        if (d.state == SwimmerState.outOfWater &&
            d.confidence >= kDisplayConfidence)
          d,
    ];
    final swimmers = [
      for (final d in detections)
        if (d.state != SwimmerState.outOfWater &&
            (!_gated ||
                isPlausible(
                  d.box,
                  aspectRatio,
                  isInside: !d.fromPersonNet && encloses(d.box),
                )) &&
            (!masked || zone.containsBox(d.box)))
          d,
    ];

    // Tracks start from the tracking floor, so crowds are followed; only
    // detections above the class thresholds arm a track for alerts.
    final tracks = _tracker.update(
      swimmers,
      now,
      isStrong: settings.isStrong,
      isHigh: settings.isTrackable,
      isStrict: isArmed,
      isUnobserved: (t) =>
          (personNetSkipped && t.detection.fromPersonNet) ||
          (t.detection.closeUp &&
              !CloseUpPlanner.shows(closeUp, t.box, aspectRatio)),
    );
    final boxes = [for (final d in detections) d.box];
    for (final track in tracks) {
      if (!track.visible || track.lastSeen != now) continue;
      if (persons != null && HumanGate.confirms(track.box, persons)) {
        track.humanHits++;
      }
      if (HumanGate.confirms(track.box, closerLooks)) track.humanHits++;
      final seen = track.detection;
      track.inside = !seen.fromPersonNet && encloses(seen.box);
      final clear =
          !seen.fromPersonNet &&
          settings.isStrong(seen) &&
          seen.confidence >= IN_WATER_CONF;
      final drowning = clear && seen.state == SwimmerState.drowning;
      if (track.inside && clear) {
        track.insideHits++;
        if (drowning) track.insideDrowning++;
      }
      track.recent
        ..add((
          time: now,
          drowning:
              drowning && (track.inside || track.humanHits >= HUMAN_CHECKS),
          center: seen.box.center,
        ))
        ..removeWhere((s) => now - s.time > 2 * FAST_DROWNING_WINDOW);
      if (water != null) {
        track.addWater(
          water.around(track.box, others: boxes, poolOnly: _auto),
          water.below(track.box),
        );
      }
    }
    // Everyone the detector found that will not be drawn as a tracked person.
    final drawn = {
      for (final t in tracks)
        if (t.confirmed && t.visible) t.detection,
    };
    _sightings = [
      for (final d in detections)
        // Only detections above the class threshold: a weak box is shown
        // once it is a confirmed track (two frames in a row).
        if (d.state != SwimmerState.outOfWater &&
            settings.isStrong(d) &&
            // One glance of a close-up is not worth a box yet.
            !d.closeUp &&
            !drawn.contains(d))
          Sighting(d, insideZone: !masked || zone.containsBox(d.box)),
    ];
    _quietUntil.removeWhere((_, until) => until <= now);
    final open = (!_waterChecked || _water.detected) && _graceLeft <= 1e-6;
    _active = masked && open;
    if (_active) {
      _activeSince ??= now;
    } else {
      _activeSince = null;
    }
    // Evidence gathered without a pool, or while starting up, does not count.
    if (!open) {
      _score.reset();
      _stillSince.clear();
      _stillSeen.clear();
    }

    _score.update(tracks, now);
    // Switching the stationary rule on starts its timers from now.
    if (settings.stationaryRule && !_stationaryEnabled) {
      _stationary.reset();
      _stillSince.clear();
      _stillSeen.clear();
    }
    _stationaryEnabled = settings.stationaryRule;
    _stationary.update(
      tracks,
      now: now,
      aspectRatio: aspectRatio,
      settings: settings,
    );
    final ids = {for (final t in tracks) t.id};
    _stillSince.removeWhere((id, _) => !ids.contains(id));
    _stillSeen.removeWhere((id, _) => !ids.contains(id));
    for (final track in tracks) {
      // A lost track keeps its state until it is seen again.
      if (!open || !track.visible) continue;
      if (_stationaryEligible(track, settings)) {
        _stillSince.putIfAbsent(track.id, () => now);
        _stillSeen[track.id] = now;
      } else if (now - (_stillSeen[track.id] ?? now) >=
          STILLNESS_DIP_SECONDS - 1e-6) {
        _stillSince.remove(track.id);
        _stillSeen.remove(track.id);
      }
    }

    if (!_active) {
      _submerged.clear();
      _missing = const [];
      return _snapshot();
    }

    // Off by the Level 2 switch, the stationary rule only ever warns.
    if (settings.stationaryRule && settings.stationaryAlarm) {
      for (final track in tracks) {
        // Only while a confident detection still shows the person
        // (a brief dip keeps the timer but cannot raise it): a false positive
        // kept alive by weak detections must not alarm.
        if (!track.visible || !_stationaryEligible(track, settings)) continue;
        final still = _stillFor(track, now);
        if (still != null && StationaryRule.reached(still, settings, 1)) {
          _raise(
            track.id,
            AlarmReason.stationary,
            box: track.box,
            seconds: still,
          );
        }
      }
    }

    // Struggling: the second stage is asked at once. Without it, a swimmer who
    // splashes must look like that for longer (below).
    if (_gated && _holdAlarms && settings.sustainedDrowningAlarm) {
      for (final track in tracks) {
        if (track.visible &&
            track.lastSeen == now &&
            track.confirmed &&
            _inWater(track) &&
            _isStruggling(track, now)) {
          _raise(track.id, AlarmReason.drowning, box: track.box);
        }
      }
    }

    // Rule 1, sustained: the warning has lasted long enough to be an alarm.
    for (final track in tracks) {
      if (settings.sustainedDrowningAlarm &&
          track.visible &&
          _canAlarm(track) &&
          _score.sustained(
            track.id,
            now,
            seconds: settings.sustainedDrowningSeconds,
          )) {
        _raise(track.id, AlarmReason.drowning, box: track.box);
      }
    }

    _followSubmersions(tracks, now: now, aspectRatio: aspectRatio, zone: zone);
    return _snapshot();
  }

  /// Rules 2 and 3.
  void _followSubmersions(
    List<Track> tracks, {
    required double now,
    required double aspectRatio,
    required PoolZone zone,
  }) {
    // Distances are in units of the shorter image side.
    final sx = math.max(aspectRatio, 1.0);
    final sy = math.max(1 / aspectRatio, 1.0);
    double sizeOf(Track t) => (t.meanWidth * sx + t.meanHeight * sy) / 2;
    double distance(Offset a, Offset b) =>
        Offset((a.dx - b.dx) * sx, (a.dy - b.dy) * sy).distance;

    for (final track in tracks) {
      if (track.visible) {
        // The tracker itself found the swimmer again.
        _submerged.remove(track.id);
        continue;
      }
      // Someone who was struggling in the water and is gone needs no long
      // history of clear detections.
      final struggled =
          _gated &&
          track.confirmed &&
          track.inside &&
          _inWater(track) &&
          _isStruggling(track, track.lastSeen);
      if (!track.fromPrimary ||
          (!struggled &&
              (!_canAlarm(track) ||
                  (_gated &&
                      (track.reliability < SUBMERSION_MIN_RELIABILITY ||
                          // Nobody but the drowning detector saw them: they
                          // must have vanished in the water, not at its edge.
                          (track.humanHits < HUMAN_CHECKS && !track.inside) ||
                          track.lastSeen - track.firstSeen <
                              SUBMERSION_MIN_FOLLOWED - 1e-6)))) ||
          // Lost before the rules applied: nobody knows what happened.
          track.lastSeen < _activeSince! ||
          _submerged.containsKey(track.id)) {
        continue;
      }
      final size = sizeOf(track);
      final fromBorder = zone.distanceToBorder(
        track.box.bottomCenter,
        aspectRatio,
      );
      if (fromBorder <= borderBoxSizes * size) continue;
      final fromFrame = [
        track.box.left * sx,
        (1 - track.box.right) * sx,
        track.box.top * sy,
        (1 - track.box.bottom) * sy,
      ].reduce(math.min);
      if (_gated && fromFrame <= SUBMERSION_FRAME_MARGIN * size) continue;
      _submerged[track.id] = _Submersion(
        track.id,
        track.box,
        track.lastSeen,
        size,
        _stationary.trailOf(track.id),
      );
    }

    // Rule 2: each new track can account for one vanished swimmer. It needs
    // as much evidence as a track had before the tracking floor existed (two
    // detections above the class threshold): a weak track, e.g. a
    // reflection, must not cancel a submersion alarm.
    for (final track in tracks) {
      if (!track.visible ||
          !track.confirmed ||
          track.strongHits < ByteTracker.confirmHits ||
          _resurfaced.contains(track.id)) {
        continue;
      }
      _Submersion? nearest;
      var best = double.infinity;
      for (final s in _submerged.values) {
        if (track.firstSeen <= s.since) continue;
        final d = distance(track.firstBox.center, s.box.center);
        if (d <= resurfaceBoxSizes * s.size && d < best) {
          nearest = s;
          best = d;
        }
      }
      if (nearest == null) continue;
      _submerged.remove(nearest.id);
      _tracker.remove(nearest.id);
      _resurfaced.add(track.id);
    }

    // Rule 3.
    final timeout = _settings.submersionSeconds;
    final missing = <MissingPerson>[];
    for (final s in _submerged.values.toList()) {
      final seconds = now - s.since;
      if (seconds > timeout) {
        // While the latest frame shows no water (someone in front of the
        // camera), the alarm waits.
        if (_waterChecked && !_water.current) continue;
        _raise(
          s.id,
          AlarmReason.submerged,
          lastBox: s.box,
          box: s.box,
          seconds: seconds,
        );
        _submerged.remove(s.id);
        _tracker.remove(s.id);
      } else if (seconds >= missingGraceSeconds) {
        missing.add(
          MissingPerson(
            id: s.id,
            box: s.box,
            seconds: seconds,
            timeout: timeout,
            trail: s.trail,
          ),
        );
      }
    }
    _missing = missing;
  }

  /// Dismisses all alarms. A person still in danger has to meet the rules
  /// afresh before the alarm sounds again.
  MonitorSnapshot acknowledge() {
    final now = _lastFrame;
    if (now != null && cooldownSeconds > 0) {
      for (final alarm in _alarms) {
        _quietUntil[alarm.trackId] = now + cooldownSeconds;
      }
    }
    _alarms.clear();
    _stationary.reset();
    _stillSince.clear();
    _stillSeen.clear();
    _score.reset();
    return _snapshot();
  }

  /// Gives the second stage's answer for one of [MonitorSnapshot.pending]. An
  /// alarm that is not pending any more is ignored.
  MonitorSnapshot resolve(DrowningAlarm candidate, Verification result) {
    if (!_pending.remove(candidate)) return _snapshot();
    if (!result.dismisses) {
      _alarms.add(candidate.verified(result));
      return _snapshot();
    }
    final now = _lastFrame;
    if (now != null) {
      _dismissed = (result: result, time: now);
      // Asked again after the cooldown if the danger persists.
      _quietUntil[candidate.trackId] = now + GEMINI_COOLDOWN_SECONDS;
      if (!result.isPoolScene) _allQuietUntil = now + GEMINI_COOLDOWN_SECONDS;
    }
    return _snapshot();
  }

  /// Forgets everything, alarms included.
  MonitorSnapshot reset() {
    _alarms.clear();
    _pending.clear();
    return interrupt();
  }

  /// Call when frames stop, or the zone or model changes. Alarms stay latched.
  MonitorSnapshot interrupt() {
    _tracker.reset();
    _score.reset();
    _stationary.reset();
    _stillSince.clear();
    _stillSeen.clear();
    _submerged.clear();
    _resurfaced.clear();
    _quietUntil.clear();
    _allQuietUntil = double.negativeInfinity;
    _dismissed = null;
    _water.reset();
    _humans.reset();
    _closeUps.reset();
    _poolArea = null;
    _auto = false;
    _startedAt = null;
    _activeSince = null;
    _active = false;
    _lastFrame = null;
    _missing = const [];
    _bystanders = const [];
    _sightings = const [];
    return _snapshot();
  }

  /// Tells the close-up planner where someone small may be: weak boxes inside
  /// the water, and tracks just lost there. Drowning first.
  void _suspect(
    List<Detection> detections,
    double now,
    bool Function(Rect box) encloses,
  ) {
    final hints = [
      for (final d in detections)
        if (!d.fromPersonNet &&
            d.state != SwimmerState.outOfWater &&
            d.confidence >= CLOSE_UP_MIN_CONF &&
            encloses(d.box))
          d,
    ];
    hints.sort((a, b) {
      final byClass = b.state.index.compareTo(a.state.index);
      return byClass != 0 ? byClass : b.confidence.compareTo(a.confidence);
    });
    _closeUps.suspect([for (final d in hints) d.box], now);
  }

  void _raise(
    int trackId,
    AlarmReason reason, {
    Rect? lastBox,
    Rect? box,
    double seconds = 0,
  }) {
    final now = _lastFrame!;
    if (now < _allQuietUntil || (_waterChecked && !_water.current)) return;
    final alarm = DrowningAlarm(
      trackId,
      reason,
      lastBox: lastBox,
      box: box,
      seconds: seconds,
    );
    final latched = _alarms.indexWhere((a) => a.trackId == trackId);
    if (reason == AlarmReason.submerged) {
      // Replaces an earlier alarm: it carries the position. One that already
      // sounds goes on sounding.
      _pending.removeWhere((a) => a.trackId == trackId);
      if (latched >= 0) {
        _alarms[latched] = alarm.verified(_alarms[latched].verification);
        return;
      }
    } else if (latched >= 0 ||
        _pending.any((a) => a.trackId == trackId) ||
        now < (_quietUntil[trackId] ?? double.negativeInfinity)) {
      return;
    }
    (_holdAlarms ? _pending : _alarms).add(alarm);
  }

  /// The current state again, e.g. to count the startup period down between
  /// two frames.
  MonitorSnapshot refresh() => _snapshot();

  MonitorSnapshot _snapshot() {
    final people = <TrackedPerson>[];
    final missingIds = {for (final m in _missing) m.id};
    final now = _lastFrame;
    final seen = [
      for (final t in _tracker.tracks)
        if (t.confirmed && t.visible) t.box,
    ];
    for (final track in _tracker.tracks) {
      if (!track.confirmed) continue;
      // One box per person: a lost one gives way to whoever is there now.
      if (!track.visible &&
          seen.any(
            (b) => b.contains(track.box.center) || isSamePerson(b, track.box),
          )) {
        continue;
      }
      final lost = track.visible || now == null ? 0.0 : now - track.lastSeen;
      // Only an armed track keeps its box while lost: a weak one that
      // vanished is just gone, instead of lingering as a LOST ghost.
      if (!track.visible &&
          (!_canAlarm(track) ||
              lost > coastSeconds ||
              missingIds.contains(track.id))) {
        continue;
      }
      // Only tracks eligible for the stationary rule show or count it.
      final still = now == null ? null : _stillFor(track, now);
      final stillWarning =
          _active &&
          _settings.stationaryRule &&
          still != null &&
          StationaryRule.reached(still, _settings, kStationaryWarningRatio);
      // Armed, like every other alert: a track kept by weak detections never
      // warns.
      final scoreWarning =
          _active && _canAlarm(track) && _score.warns(track.id);
      final alarmed = _alarms.any((a) => a.trackId == track.id);
      final pending = _pending.any((a) => a.trackId == track.id);
      people.add(
        TrackedPerson(
          id: track.id,
          detection: track.detection,
          // The startup period is shown once, at the top of the screen.
          monitored: _maskActive && (!_waterChecked || _water.detected),
          drowningScore: _score.scoreOf(track.id),
          stillSeconds: stillWarning && !scoreWarning ? still : null,
          stillTime: _active && _settings.stationaryRule ? still : null,
          stillTimeout: _settings.stationarySeconds,
          lostSeconds: lost,
          trail: _stationary.trailOf(track.id),
          armed: _canAlarm(track),
          humanHits: track.humanHits,
          waterAround: track.waterAround,
          strong: _settings.isStrong(track.detection),
          alarmIn:
              _settings.sustainedDrowningAlarm &&
                  scoreWarning &&
                  !alarmed &&
                  !pending &&
                  now != null
              ? math.max(
                  0,
                  _settings.sustainedDrowningSeconds -
                      _score.sustainedSeconds(track.id, now),
                )
              : null,
          alarmAfter: _settings.sustainedDrowningSeconds,
          level: alarmed
              ? AlertLevel.alarm
              : scoreWarning || stillWarning || pending
              ? AlertLevel.warning
              : AlertLevel.none,
        ),
      );
    }
    return MonitorSnapshot(
      people: people,
      missing: [
        ..._missing,
        // Still marked while the second stage looks at the spot.
        for (final p in _pending)
          if (p.lastBox case final box? when p.reason == AlarmReason.submerged)
            MissingPerson(
              id: p.trackId,
              box: box,
              seconds: p.seconds,
              timeout: _settings.submersionSeconds,
            ),
      ],
      alarms: alarms,
      pending: List.unmodifiable(_pending),
      dismissal: switch (_dismissed) {
        final d? when now != null && now - d.time < dismissalSeconds =>
          d.result,
        _ => null,
      },
      poolDetected: !_waterChecked || _water.detected,
      graceSeconds: _graceLeft,
      waterCoverage: _water.coverage,
      waterTexture: _water.texture,
      bystanders: _bystanders,
      sightings: _sightings,
      maskActive: _maskActive,
      autoZone: _auto,
    );
  }
}
