// ignore_for_file: constant_identifier_names
//
// ===================== DEMO TUNING =====================
// Edit a value, rebuild, done: a changed default replaces whatever was saved
// on the phone. Most can also be changed live in the app's Settings.

/// Share of a hand-drawn pool zone that must look like water; without a zone,
/// half as much of the whole frame. Below it the app is in Standby and no alarm
/// can be raised.
const double WATER_SCENE_MIN_RATIO = 0.20;

/// Share of the margin around a person that must be water.
const double PERSON_SURROUNDING_WATER_RATIO = 0.35;

/// No alarms for this long (real time) after the camera or a video starts.
const double STARTUP_GRACE_SECONDS = 4;

/// Person (COCO class 0) and swimming confidence.
const double PERSON_CONF = 0.35;

/// Drowning class confidence.
const double DROWNING_CONF = 0.25;

/// Time without movement that raises the alarm (a warning at half time).
const double STILLNESS_SECONDS = 12;

/// Movement smaller than this many body sizes counts as still.
const double MOVEMENT_TOLERANCE = 0.6;

/// A swimmer missing inside the pool this long raises the alarm.
const double SUBMERSION_SECONDS = 4;

/// Consecutive frames a person must be tracked before any danger rule applies.
const int CONFIRMATION_FRAMES = 5;

const bool ENABLE_GEMINI_VERIFIER = true;

/// No answer by then: the local decision stands. Measured answers take 0.8 to
/// 5 s, so 4 here means more AI verdicts and a later alarm.
const double GEMINI_TIMEOUT_SECONDS = 2.5;

/// Before the same swimmer is sent to Gemini again, and the pause after a
/// rate limit or a rejected key.
const double GEMINI_COOLDOWN_SECONDS = 12;
// =======================================================

/// Changes with any default above. Saved next to the user's settings, so that
/// an edited default is not hidden by an older saved value.
const String CONFIG_SIGNATURE =
    '$WATER_SCENE_MIN_RATIO|$PERSON_CONF|$DROWNING_CONF|$STILLNESS_SECONDS|'
    '$MOVEMENT_TOLERANCE|$ENABLE_GEMINI_VERIFIER|$SUBMERSION_SECONDS';

// ----- Fine tuning, normally left alone -----

/// Least person-net (COCO class 0) score that confirms a tracked box is human.
/// Lower than [PERSON_CONF] on purpose: the net knows people on land, and on
/// real pool footage it gave only about 1 in 6 clear swimmers 0.35 or more. It
/// has to agree with a box that already passed its own threshold.
const double HUMAN_CHECK_CONF = 0.20;

/// How long such a sighting vouches for the boxes at that spot. The net runs on
/// every other frame and often misses a swimmer for a moment.
const double HUMAN_MEMORY_SECONDS = 3;

/// Least share of water around a box on a single frame. The smoothed share has
/// to reach [PERSON_SURROUNDING_WATER_RATIO] before an alarm.
const double IN_WATER_MIN = 0.25;

/// The person net also looks at the surroundings of unconfirmed boxes, this
/// many box sizes wide, on the frames it would otherwise skip. On real footage
/// that confirmed 10 of 16 swimmers instead of 1, and none of 75 patches of
/// trees, roof, tiles, sky and empty water.
const double CLOSER_LOOK_ZOOM = 3;
const int CLOSER_LOOKS_PER_FRAME = 2;

/// ----- Inside the water -----
/// The person net knows people on land: a small, half submerged child it does
/// not see at all. Where a box has water on all four sides, the drowning model
/// is believed without it, from this confidence on. Everywhere else (trees,
/// roofs, deck, pool edge) the person net still has to agree.
const double IN_WATER_CONF = 0.30;

/// "Inside": least share of water around the box, and on each of its sides.
const double INSIDE_WATER_MIN = 0.6;
const double INSIDE_WATER_SIDE_MIN = 0.35;

/// Clear detections inside the water that stand in for [HUMAN_CHECKS], together
/// with a sign of life: so many of them `drowning`, or a move of this many box
/// sizes. The far edge of a pool and its reflection have neither, however long
/// the model takes them for a swimmer.
const int IN_WATER_CHECKS = 4;
const int IN_WATER_DROWNING_CHECKS = 3;
const double IN_WATER_MOVE = 1;

/// Smallest box inside the water, as a share of the frame.
const double IN_WATER_MIN_BOX_AREA = 0.0002;

/// So many `drowning` sightings within the window, over at least so many
/// seconds, and at least this share of all sightings in it, make a candidate
/// alarm for the second stage at once. Seconds, not only frames: a phone
/// analyzes 3 to 10 a second.
const int FAST_DROWNING_FRAMES = 3;
const double FAST_DROWNING_SECONDS = 0.6;
const double FAST_DROWNING_WINDOW = 2.5;
const double FAST_DROWNING_SHARE = 0.7;

/// Ranging further than this within the window, in box sizes, is swimming, not
/// struggling. On real footage the model took a butterfly swimmer (1.1) and a
/// diving boy (0.7) for drowning; a drowning child drifted by 0.1 to 0.25.
const double FAST_DROWNING_MAX_MOVE = 0.5;

/// ----- Close-ups -----
/// While the pool fills less than this share of the frame, the drowning model
/// also runs on a part of it: on real CCTV footage a small child got 16 % in
/// the pool crop and 45 to 60 % in a close-up.
const double CLOSE_UP_MAX_POOL = 0.7;

/// A hint this weak is worth a close-up, this many box sizes wide (in turn: the
/// score of a blurry swimmer jumps with the size) but no less than this share
/// of the pool.
const double CLOSE_UP_MIN_CONF = 0.15;
const List<double> CLOSE_UP_ZOOMS = [3, 2.3];
const double CLOSE_UP_MIN_SIZE = 0.28;

/// Person-net sightings that verify a track as human.
const int HUMAN_CHECKS = 2;

/// Weaker detections are ignored for this long before the stillness timer
/// restarts.
const double STILLNESS_DIP_SECONDS = 1;

/// A disappearance counts as going under only for a swimmer who was clearly
/// detected in this share of their frames and followed for this many seconds.
/// On real footage of a busy pool, swimmers the detector merely kept losing
/// stayed under 0.57.
const double SUBMERSION_MIN_RELIABILITY = 0.6;
const double SUBMERSION_MIN_FOLLOWED = 3;

/// Someone last seen this close to the edge of the picture, in box sizes, has
/// left it rather than gone under.
const double SUBMERSION_FRAME_MARGIN = 0.5;

/// Quiet time for a swimmer whose alarm was just acknowledged.
const double ALERT_COOLDOWN_SECONDS = 10;

/// Box limits: smallest and largest share of the frame, and the longest side
/// over the shortest.
const double MIN_BOX_AREA = 0.0003;
const double MAX_BOX_AREA = 0.80;
const double MAX_BOX_ELONGATION = 5;

/// What counts as water: hue in degrees, saturation and value 0..1.
const double WATER_HUE_MIN = 150;
const double WATER_HUE_MAX = 250;
const double WATER_SATURATION_MIN = 0.18;
const double WATER_VALUE_MIN = 0.20;

/// Cameras render deep pools and their shaded edges as indigo. Up to this hue it
/// counts too, if it is clearly colored.
const double WATER_INDIGO_HUE_MAX = 265;
const double WATER_INDIGO_SATURATION_MIN = 0.30;

/// Least brightness variation (0..1) of a water surface. Painted walls are
/// flatter.
const double WATER_TEXTURE_MIN = 0.010;

/// Asked within the one timeout. Larger Flash models take over 10 s.
const List<String> GEMINI_MODELS = [
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
];

/// Without an answer by then, the next model is asked as well and the first
/// answer counts. 0 asks both at once: each alone misses the timeout about
/// every second time.
const double GEMINI_HEDGE_SECONDS = 0;

/// More alerts than this in a minute are decided locally.
const int GEMINI_MAX_CALLS_PER_MINUTE = 10;
