import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../models/incident.dart';
import '../services/detector_models.dart';
import '../services/guardian_monitor.dart';
import '../services/image_preprocessor.dart';
import 'incident_log.dart';
import 'thumbnail.dart';

/// Writes every newly raised Level 2 alarm of one [GuardianMonitor] to the log.
/// Only reads the snapshots; the alarm rules know nothing about it.
class IncidentRecorder {
  IncidentRecorder(
    this.log, {
    this.now = DateTime.now,
    this.encode = encodeThumbnail,
  });

  final IncidentLog log;
  final DateTime Function() now;
  final Future<Uint8List?> Function(Frame frame) encode;

  /// Alarms already logged. Identity, because the monitor keeps the same object
  /// while an alarm stays latched and makes a new one when it is raised again.
  /// The value is its entry in the log.
  final Map<DrowningAlarm, String> _logged = Map.identity();

  /// What was last seen of each swimmer: a submerged one is gone by the time
  /// the alarm is raised.
  final Map<int, ({double score, Rect box})> _seen = {};

  int _count = 0;

  /// Call with each snapshot returned by [GuardianMonitor.process], and the
  /// frame it came from.
  void observe(
    MonitorSnapshot snapshot, {
    required String source,
    required CameraAngle angle,
    Frame? frame,
  }) {
    for (final person in snapshot.people) {
      // While a lost box is only held, the rolling score decays towards zero.
      if (person.lostSeconds > 0) continue;
      _seen[person.id] = (
        score: person.drowningScore,
        box: person.detection.box,
      );
    }
    // Alarms drop out once they are acknowledged.
    _logged.removeWhere((alarm, id) {
      if (snapshot.alarms.any((a) => identical(a, alarm))) return false;
      log.resolve(id);
      return true;
    });

    Future<Uint8List?>? picture;
    for (final alarm in snapshot.alarms) {
      if (_logged.containsKey(alarm)) continue;
      final time = now();
      final id = '${time.microsecondsSinceEpoch}-${_count++}';
      _logged[alarm] = id;
      final last = _seen[alarm.trackId];
      picture ??= _capture(frame);
      log.add(
        Incident(
          id: id,
          time: time,
          source: source,
          angle: angle,
          trackId: alarm.trackId,
          reason: alarm.reason,
          drowningScore: last?.score ?? 0,
          box: alarm.lastBox ?? last?.box,
          verifiedBy: alarm.verification.by,
          verifiedReason: alarm.verification.reason,
          verifiedConfidence: alarm.verification.confidence,
        ),
        thumbnail: picture,
      );
    }
  }

  /// Every latched alarm was acknowledged. [observe] would notice too, but only
  /// with the next frame, which a finished video does not have.
  void acknowledged() {
    _logged.values.forEach(log.resolve);
    _logged.clear();
  }

  Future<Uint8List?>? _capture(Frame? frame) {
    if (frame == null) return null;
    try {
      return encode(frame).catchError((Object error) {
        debugPrint('Could not capture the incident picture: $error');
        return null;
      });
    } catch (error) {
      debugPrint('Could not capture the incident picture: $error');
      return null;
    }
  }
}
