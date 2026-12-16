import 'dart:ui' show Rect;

import '../services/detector_models.dart';
import '../services/guardian_monitor.dart';
import '../services/verification.dart';

/// Whether the alarm still waits to be acknowledged.
enum IncidentStatus { active, resolved }

/// One Level 2 alarm, as kept in the incident log.
class Incident {
  const Incident({
    required this.id,
    required this.time,
    required this.source,
    required this.angle,
    required this.trackId,
    required this.reason,
    this.drowningScore = 0,
    this.box,
    this.thumbnail,
    this.status = IncidentStatus.active,
    this.verifiedBy = VerifiedBy.local,
    this.verifiedReason = '',
    this.verifiedConfidence,
    this.ownerUid,
    this.synced = false,
  });

  /// Unique, also used to name the thumbnail file.
  final String id;
  final DateTime time;

  /// Title of the input source that was being watched.
  final String source;

  /// Which detector was running.
  final CameraAngle angle;

  final int trackId;
  final AlarmReason reason;

  /// Rolling drowning score when the swimmer was last seen, 0 if never raised.
  final double drowningScore;

  /// Where the swimmer was (or was last seen), normalized to the frame.
  final Rect? box;

  /// File name of the captured frame, or null if none was saved.
  final String? thumbnail;

  final IncidentStatus status;

  /// Who confirmed the alarm before it sounded, why, and how sure they were.
  final VerifiedBy verifiedBy;
  final String verifiedReason;
  final double? verifiedConfidence;

  /// The account that was signed in, or null for a guest, whose incidents stay
  /// on the phone.
  final String? ownerUid;

  /// Whether the cloud has this version of the entry.
  final bool synced;

  String get reasonText => switch (reason) {
    AlarmReason.submerged => 'Submersion: went under and did not resurface',
    AlarmReason.stationary => 'Stationary: no progress',
    AlarmReason.drowning => 'Drowning: classified as drowning, sustained',
  };

  Incident withThumbnail(String? file) => copyWith(thumbnail: file);

  Incident copyWith({
    String? thumbnail,
    IncidentStatus? status,
    String? ownerUid,
    bool? synced,
  }) => Incident(
    id: id,
    time: time,
    source: source,
    angle: angle,
    trackId: trackId,
    reason: reason,
    drowningScore: drowningScore,
    box: box,
    thumbnail: thumbnail ?? this.thumbnail,
    status: status ?? this.status,
    verifiedBy: verifiedBy,
    verifiedReason: verifiedReason,
    verifiedConfidence: verifiedConfidence,
    ownerUid: ownerUid ?? this.ownerUid,
    synced: synced ?? this.synced,
  );

  Map<String, Object?> toJson() {
    final box = this.box;
    return {
      'id': id,
      'time': time.toIso8601String(),
      'source': source,
      'angle': angle.name,
      'trackId': trackId,
      'reason': reason.name,
      'drowningScore': drowningScore,
      if (box != null) 'box': [box.left, box.top, box.right, box.bottom],
      'thumbnail': ?thumbnail,
      'status': status.name,
      'verifiedBy': verifiedBy.name,
      if (verifiedReason.isNotEmpty) 'verifiedReason': verifiedReason,
      'verifiedConfidence': ?verifiedConfidence,
      'ownerUid': ?ownerUid,
      if (synced) 'synced': true,
    };
  }

  /// Throws on a malformed entry. Entries from before the status was kept were
  /// acknowledged long ago.
  factory Incident.fromJson(Map<String, Object?> json) {
    final box = (json['box'] as List?)?.cast<num>();
    return Incident(
      id: json['id']! as String,
      time: DateTime.parse(json['time']! as String),
      source: json['source']! as String,
      angle: CameraAngle.values.byName(json['angle']! as String),
      trackId: json['trackId']! as int,
      reason: AlarmReason.values.byName(json['reason']! as String),
      drowningScore: (json['drowningScore'] as num? ?? 0).toDouble(),
      box: box == null
          ? null
          : Rect.fromLTRB(
              box[0].toDouble(),
              box[1].toDouble(),
              box[2].toDouble(),
              box[3].toDouble(),
            ),
      thumbnail: json['thumbnail'] as String?,
      status:
          IncidentStatus.values.asNameMap()[json['status']] ??
          IncidentStatus.resolved,
      verifiedBy:
          VerifiedBy.values.asNameMap()[json['verifiedBy']] ?? VerifiedBy.local,
      verifiedReason: json['verifiedReason'] as String? ?? '',
      verifiedConfidence: (json['verifiedConfidence'] as num?)?.toDouble(),
      ownerUid: json['ownerUid'] as String?,
      synced: json['synced'] == true,
    );
  }
}
