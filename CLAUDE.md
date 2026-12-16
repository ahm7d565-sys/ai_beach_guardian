# SAVER - Flutter App

Package and application id stay `ai_beach_guardian` (the tests and `google-services.json` depend on
them); the name shown everywhere is **SAVER**. The engine (models, gates, rules, below) is separate
from the interface (`core/`, `features/`): interface work does not change the engine.

## Models (`assets/models/`, shapes verified from the files)

All inputs are `float32`, **NCHW**, RGB, `[0, 1]`, letterboxed with gray 114/255.
Layouts are still read from the interpreter at load time (NCHW or NHWC input,
`[1, C, N]` or `[1, N, C]` output); never hard-code them.

| Role | File | Input | Output | Classes |
|---|---|---|---|---|
| Side-view detector (default) | `z5cc_s448_final.tflite` | `[1,3,448,448]` | `[1,6,4116]` | `0 swimming, 1 drowning` |
| Overhead detector | `ddt_v2_s640.tflite` | `[1,3,640,640]` | `[1,7,8400]` | `0 swimming, 1 drowning, 2 out_of_water` |
| Person safety net | `yolo11n_person_s320.tflite` | `[1,3,320,320]` | `[1,84,2100]` (as specified) | COCO; only class 0 `person` is read |
| Pose (visual only) | `yolo11s_pose_s320.tflite` | `[1,3,320,320]` | `[1,56,2100]` | `person` + 17 COCO keypoints |

- Raw YOLO11 heads without NMS: rows 0..3 `cx, cy, w, h` (0..1 or pixels, both handled),
  then already-sigmoided scores. Pose rows 5..55 are `x, y, visibility` per keypoint.
- Only one drowning detector is loaded at a time (the person net always runs beside it); switching closes the old interpreter first.
  The pose model is loaded only while "Show Skeleton" is on (default off), runs every
  2nd frame on the pool ROI, and **never affects alerts**.
- Framework: `tflite_flutter`. Load models with `Interpreter.fromFile`
  (`fromBuffer` leaks its model copy). Always close interpreters inside their isolate.
- Backends (`inference_worker.dart`): GPU delegate only with the "GPU acceleration"
  setting (default off; drowning detector only), then XNNPACK, then plain CPU, each a
  fallback for the one before; a GPU that loads but fails to run falls back once. The
  backend in use is logged and shown in the HUD. Threads: `4` for the drowning detector,
  `2` for the person net and pose (they run beside it).
- Performance mode (`fullSafetyNet`, default off = Balanced): the person net runs on every
  2nd frame. On skipped frames, tracks last seen by the net are held (neither matched nor
  lost, `ByteTracker.update(isUnobserved:)`), so skipping never starts a submersion timer;
  a track last seen by the drowning detector is never held.
- Camera: 480p (`ResolutionPreset.medium`) by default; "High-resolution camera" (720p)
  restarts the camera. Frames arriving while a detection runs are dropped.

## Alarm gates (`lib/config/detection_config.dart`, `guardian_monitor.dart`)
All tunable thresholds sit at the top of `detection_config.dart`. A changed default
replaces the settings saved on the phone (`CONFIG_SIGNATURE`). Every alarm needs all of:
- **Water gate** (`water_scene.dart`): share of water-colored cells (HSV, hue 150..250, clear indigo to 265, 128-cell grid,
  grown into adjacent glare) `>= WATER_SCENE_MIN_RATIO` 0.20 of a hand-drawn zone, or half that of
  the frame, plus some texture, with hysteresis. Cells under people do not count.
  The sky (touches the top edge; above another water area, or pale and flat) is never pool.
- **Automatic zone:** while no hand-drawn zone applies, the bounding box of the pool area is the zone
  (`GuardianMonitor.autoZone`, smoothed) and the AI crop; there a person must also have water just
  below them (`WaterMap.below`), so bystanders on the deck do not count. Without
  a pool: STANDBY: no warnings, no alarms, timers cleared. The Settings slider at 0
  switches it off. Murky, green-brown or night water can read as "no pool".
- **In water:** smoothed share of water in the margin around the box `>= 0.35`.
- **Startup grace:** 4 s of real time (`GuardianMonitor(clock:)`, not frame times) after the camera,
  a video, or a new zone starts.
- **Human** (`GuardianMonitor._isSwimmer`), one of:
  - the person net (COCO class 0) agreed with the track at least `HUMAN_CHECKS` (2) times at
    `>= HUMAN_CHECK_CONF` 0.20. The net is therefore always loaded; "Hybrid person safety net" only decides
    whether people found by it alone are tracked. Without it no alarm is possible (HUD notice).
  - **inside the water**, where that net misses small swimmers: `IN_WATER_CHECKS` (4) clear detections of the
    drowning model with water on all four sides (`WaterMap.encloses`), and a sign of life: 3 of them
    `drowning`, or a move of one box size. Without the sign of life, the far edge of a pool and its
    reflection raised a stillness alarm.
- **Human gate before tracking** (`human_gate.dart`): a drowning box is dropped, not drawn, unless the
  net saw a human there within 3 s, the track is verified, or it lies inside the water (above) at
  `>= IN_WATER_CONF` 0.30 and is not something small at a person; a swimming box needs that or water around
  it. The drowning model reports whole treelines as `drowning` 0.7 to 0.8.
- **Closer look:** on frames it would skip, the net runs on 3x crops around up to 2 unconfirmed
  boxes (`nextLooks`). It confirmed 10 of 16 real swimmers instead of 1, and 0 of 75 background patches.
- **One box per person** (`onePerPerson`, `isSamePerson`): head boxes inside body boxes merge.
- **Shape and persistence:** box area (smaller inside the water) and elongation limits, `CONFIRMATION_FRAMES` (5) in a row.
- **Submersion only:** struggling (below) right before, or the track was clearly detected in `>= 60%` of its frames
  (`SUBMERSION_MIN_RELIABILITY`) and followed for 3 s; flickering tracks caused all false submersions on real footage.
- `GuardianMonitor.rulesOnly()` (tests) runs the temporal rules without these gates.

## Close-ups (`close_up.dart`)
- A small child in a CCTV picture scored 16 % in the pool crop, but 45 to 70 % in a crop 2 to 3 body sizes
  wide. While the pool fills under 70 % of the frame, the drowning model therefore runs a second time on a
  part of it (`GuardianMonitor.nextCloseUp`, `DetectorService.detect(closeUp:)`): four overlapping
  parts in turn on every 2nd frame; with a hint of someone (`>= 0.15` inside the water), a crop around
  them instead, at two zooms in turn, with every 4th frame for the rest of the pool. It doubles the
  detector's time on those frames. Off with "Focus AI on pool zone".
- `mergeCloseUps` drops boxes cut off by the region. Tracks last seen in a close-up (`Detection.closeUp`) are
  held while it looks elsewhere, and their single sightings are not drawn.

## Second stage: Gemini (`alarm_verifier.dart`, `gemini_client.dart`)
- Candidates wait in `MonitorSnapshot.pending` (no siren) for `GuardianMonitor.resolve`. One 640 px
  JPEG with the person outlined goes to both `GEMINI_MODELS` at once; the first answer counts. Any of the
  three booleans false dismisses the candidate, and the same swimmer is asked about again after 12 s.
- Timeout 2.5 s. Any failure (offline, 429, auth, bad JSON) raises the local alarm: "Local Mode".
- Key: `GEMINI_API_KEY` in the gitignored `.env`, passed with `--dart-define-from-file=.env`; a
  build without it runs in Local Mode. `AQ.` keys are tried on the Gemini API first, then on Vertex AI.
- Never called on ordinary frames. A warning only opens the connection (no picture).

## Detection
- Internal confidence `0.10`, **class-agnostic NMS** IoU `0.70`, at most `300` boxes per
  frame (`kMaxDetections`). No other caps: tracker and overlay take any number.
- Per-class (alert) thresholds (Settings, 0.10..0.80): `drowning` `0.25`, `swimming`/`person`
  `0.35`. `out_of_water` boxes and skeletons are shown from `0.25`.
- Tracking & display floor (Settings, `trackingConfidence`, default `0.28`, 0.10..0.50):
  detections above it are boxed and may start tracks (`GuardianSettings.isTrackable`), so
  crowds and distant swimmers are followed. Alerts still need the class thresholds.
- Hybrid safety net (Settings, default on): a `person` box is added when its IoU with
  every primary box above the tracking floor is `< 0.45`. It is labeled `PERSON` and never
  counts as drowning or submerged, but it can raise the stillness alarm (the fallback).
  If it fails, the primary detector carries on (HUD: net off).
- Pool Zone Mask: polygon (editor: drag each corner on its own; starts as a 4-corner
  perspective trapezoid; taps place corners only until 4; long-press adds one to the
  nearest edge). **In the water** (`PoolZone.containsBox`): the box center is inside AND
  at least 60% of the box area is (polygon clipping); deck bystanders are never tracked.
  Outside-zone boxes are hidden unless "Show outside-zone boxes" (default off).
- Untracked boxes (sightings) are shown only above the class threshold; a weaker box
  appears only as a confirmed track (two frames in a row). Only armed tracks coast and
  show `LOST`.
- With "Focus AI on pool zone" (`focusOnZone`, default on),
  detection and pose run on its bounding box +10% (boxes mapped back by `Letterbox`).
- `out_of_water` is drawn gray and never tracked.

## Tracking (ByteTrack-style, `lib/services/tracker.dart`)
- The tracking floor marks a detection as high and lets it start a track; weaker ones
  down to `0.10` only sustain visible tracks. Only detections above the class threshold
  count as strong (`Track.strongHits`, which arms a track). (`0.50 / 0.60` apply only
  without settings.)
- **Armed tracks are strict** (`isStrict`): they keep the pre-floor matching. A lost
  armed track is picked up only by a strong detection, and weaker ones keep it alive
  only while visible at IoU `0.50`, so a weak ripple can never hide a submersion.
- Lost confirmed tracks keep their box for `1.0 s` (coasting), or until the
  `MISSING` marker replaces it.
- Match IoU `0.20` (high) and `0.50` (low, only tracks seen in the previous frame).
- `2` consecutive hits confirm a track; lost tracks are kept `5.0 s`, without motion
  prediction once lost.

## Temporal rules (`drowning_filter.dart`, `guardian_monitor.dart`)
All rules need a pool zone, hand-drawn or automatic. Box size = mean of width and height, averaged over
the track, as a fraction of the shorter image side.
- **Armed tracks:** only these can raise Level 2 (Rule 1 sustained, stationary, Rule 3): followed `>= 1.5 s`
  with `>= 3` detections above the class threshold, and verified human
  (`GuardianMonitor.isArmed`). Rule 3 also needs a detection by the primary detector. Stops 2-frame false positives that vanish, and
  person-net-only tracks, from alarming. The siren has no other automatic trigger.
- **Rule 1:** 2.0 s rolling average of drowning confidence (swimming/lost = 0.0), from
  track age 1.9 s (and 1.9 s after an acknowledgement). `>= 0.50` on an armed track is a Level 1 WARNING;
  kept without a break for `3.0 s` more (`DrowningScoreRule.alarmSeconds`) it raises a
  Level 2 ALARM (`AlarmReason.drowning`, armed tracks only). Any dip restarts the count.
  Added at the user's request (2026-12-10); the teammate's spec had warning only.
- **Struggling** (`_isStruggling`, only with the second stage on): `>= 4` `drowning` frames within 2 s, at least
  60 % of the frames in it, by someone who ranges no further than half a box size, is a candidate at once.
  The range keeps out lap swimmers and divers, whom the model also takes for drowning. Follows the
  "Sustained drowning alarm" switch.
- **Rule 2:** a track with `>= 2` strong hits, created after a disappearance, appearing within `2.5 x box size`
  of the spot, cancels that submersion timer.
- **Rule 3:** disappearances within `1.0 x box size` of the zone border are ignored.
  An interior track missing longer than `submersionSeconds` (default `SUBMERSION_SECONDS` 4, 3..15) raises
  a latched Level 2 ALARM, with a `MISSING Xs` countdown before it.
- **Stationary rule (STILL):** on by default (can be switched off), `stationarySeconds`
  default 12, 4..20, warning at half time. The timer runs only while the track is armed,
  visible, above its class threshold and `>= 0.45` (`stationaryMinConfidence`); a dip of 1 s
  (`STILLNESS_DIP_SECONDS`) restarts it, and no `STILL` is shown otherwise. It raises a Level 2 ALARM
  unless "Raise a Level 2 alarm" (`stationaryAlarm`, default on) is off: then warning only.
- With "Auto-trigger net on Level 2 alarm" on (**default off**, `RescueNetController.autoTrigger`),
  a new live Level 2 alarm starts the simulated net countdown (10 s, both modes,
  cancellable; acknowledging cancels it). Test videos never start it. No hardware yet.
- The sustained drowning alarm (Rule 1) can be switched off and its duration set (1..10 s,
  default 3) in Settings (`GuardianSettings.sustainedDrowningAlarm/Seconds`).

These rules were ported from a written description of the teammate's
`models/registry.yaml` setup; the repo itself was not available to compare against.

## Folder structure (`lib/`)
- `app.dart` / `main.dart`: `MaterialApp`, startup. `core/app_services.dart`: `AppServices` (preferences,
  session, incident log, cloud sync), reached with `AppScope.of(context)`.
- `core/theme`, `core/l10n`, `core/widgets` (logo painter, cards), `core/app_preferences.dart` (theme, language,
  emergency number), `core/external_links.dart` (dialer, YouTube).
- `features/`: `splash` (`SessionGate`), `auth`, `sync`, `home` (`home_shell.dart`: models, shared
  state, 4 tabs), `monitor` (dashboard), `learn`, `chat`, `safety`, `profile`.
- `services/`, `config/`: the engine: detector, tracker, zone, temporal rules, Gemini.
- `widgets/`: live camera view, test video screen, HUD, overlays, alarm card, CPR metronome.
- `screens/`: advanced settings, sources, rescue net. `logs_screen.dart` and `theme/app_theme.dart` only
  re-export moved code for the original tests.
- `state/`: source, rescue net, incident log and recorder, `display_settings.dart`. `models/`: incident,
  input source, `first_aid_guide.dart`.

## Languages
- Arabic and English. Every text is written as a pair where it is used: `context.tr('Safe', 'آمن')`, or
  `Bilingual` for constant data. Without a `Localizations` ancestor (old tests) it is English.
- The engine speaks English; `core/l10n/engine_labels.dart` names its states (`arabicTag` for box labels).
- No letter spacing in Arabic (`context.tracking`, `buildAppTheme(arabic:)`). Use directional paddings and
  alignments. The picture and its overlays are always left to right.
- Not translated: Gemini's own sentences, the performance read-out.

## Accounts and cloud (`features/auth`, `features/sync`)
- All Firebase use is behind `CloudBackend`; tests use a fake. Every wait has a limit, nothing online may
  block the app. Never await Firestore writes in the interface: offline they stay open.
- `SessionController`: loading, signedOut, needsProfile, guest, signedIn. A guest is purely local.
- Firestore: `users/{uid}`, `drowning_alerts/{incidentId}` (status `active`/`resolved`, trigger, Gemini
  verdict; never a picture), `system_status/live`. Rules: `firestore.rules`, published by hand.
- The phone's incident log is the source of truth; `CloudSync` sends entries of the signed-in owner, and
  adds that account's alerts from other phones. Accounts on one phone do not see each other's entries.

## Assistant and academy
- `ChatController` has its own `GeminiClient` (`chat()`), apart from the alarm check. Any failure gives a
  built-in answer (`offline_answers.dart`, then the first-aid guide), labelled as offline.
- **White label:** nothing on screen names Gemini, Google AI, an API or a raw error (a test checks the string
  literals); say "Dual-Stage AI Verification", "AI Verified", "Local Mode", "SAVER AI Assistant". Raw errors
  go to `debugPrint`. The setting still says that a picture is sent over the internet.
- `academy_videos.dart`: checked YouTube ids, opened outside the app, with a search as fallback.

## Overlay (`widgets/track_overlay.dart`)
- Tracked boxes are corner brackets with a pill label `#id · CLASS · NN%` plus any timer.
  Teal (safe): swimming/person; amber (tinted): drowning class not yet confirmed
  (`DROWNING?`) or Level 1; red (tinted, pulsing): Level 2. A bar under the box fills
  towards the alarm (`TrackedPerson.alarmProgress`); a MISSING marker has a filling ring.
  Calm boxes narrower than 72 px get `#id · NN%` (below 30 px: `#id`) when more than one
  box is drawn; warning and alarm boxes keep the full label (`personLabel`).
  Labels are capped to the frame width, and shrink (0.8, then 0.7) above 8 and 20 boxes;
  an alarm label never shrinks.
- Detections above the tracking floor that are not tracked (tentative, or outside the
  zone) are drawn thin (`MonitorSnapshot.sightings`; gray when outside the zone).
- `FrameFit` (`pool_view.dart`) maps the overlay onto the preview when the image stream
  and preview aspect ratios differ (long sides matched, centred).
- `services/pipeline_debug_log.dart` prints per-stage timings (`StageTimes`: source,
  preprocess, drowning model, person model, pose, postprocess incl. tracking, total, and
  the slowest stage; the perf HUD shows the same in one line), backend, shapes, raw/NMS counts, raw boxes above 0.15 / 0.25 / floor / class thresholds, top 3 detections and
  track/alarm state once per second (`kPipelineDebugLog`).

## App UI
- Orientation: while the Monitor tab or a test video is open, the screen follows the
  phone's physical orientation even with the system rotation lock on
  (`ScreenOrientation`, `SCREEN_ORIENTATION_FULL_SENSOR` in `MainActivity.kt`). The
  camera plugin rotates frames by the *screen* orientation, so a locked portrait screen
  held sideways fed the models sideways frames. The plugin only learns of a new screen
  orientation from its next sensor reading; if frames stay sideways to the screen for
  1.5 s, the live view reopens the camera once (`_checkRotation`).
- Tabs: Monitor, Learn & AI, Safety, Profile. Monitor opens on a dashboard; the live monitor starts only
  with "Live Camera" and keeps running behind the dashboard and other tabs until "Stop". A new Level 2
  alarm closes pages in front (except the CPR guide) and brings it forward; it cannot be left while an
  alarm is latched. "Pause" releases the camera.
- Sources: Phone Camera and Fixed IP Cam pair with `z5cc`, Drone with `ddt_v2`, Test
  Video keeps the current model; Settings can override. Selecting Fixed IP Cam also
  re-enables a drawn pool zone.
- Test videos play in real time: a slow phone skips frames (`nextVideoPosition`). They are decoded
  front to back by `FrameReader.kt` (MediaCodec); the retriever re-decodes from the last key frame
  for every picture (1 s and more) and is only the fallback.
- The fallback reads with `MediaMetadataRetriever` (`MainActivity.kt`). A fragmented
  MP4 (no duration in its header, common for web clips) is first remuxed, without
  decoding, into an indexed copy in the app cache; otherwise seeking returns frame 0.
- **IP cam and drone streams are not decoded.** Monitor shows NOT MONITORING, and the URL
  badge never says "connected". Telemetry is placeholder text.
- The app always starts on Phone Camera; only the phone's model choice is saved.
- Rescue Net is a local simulation ("Simulation / Hardware Pending"); no network calls.
- Emergency button: opens the dialer (number from the profile, default 112; a person presses call),
  first-aid guide, manual siren, simulated net raise.
- The live monitor and test videos are always dark: a floating glass top bar (status MONITORING · SAFE /
  WARNING / DROWNING ALERT, STANDBY (no pool), STABILISING (grace), or NOT MONITORING / ALERTS OFF;
  swimmers; settings) and a dock (zone, sound, pause, emergency; videos: restart and first aid) at the
  bottom, or down the right side in landscape.
  The perf pill (FPS, ms, model) shows only with "Performance HUD" on.
- The alarm card shows who confirmed it (`VerificationBadge`: AI Verified / Local Mode) and why.
- An acknowledged swimmer cannot alarm again for 10 s, unless they go under.
- A Level 2 alarm is dismissed only by Slide to acknowledge (a tap does nothing); raising
  the net by hand must be held 1.5 s. Haptics follow the Vibration setting.
- Mute ("Alarm sound" off) silences Level 2 alarms only, is never saved, and ends when a test video
  opens. While muted, the top bar and the alarm card offer one-tap unmute.
  The manual siren and Settings' "Test alarm (3 s)" always sound.
- ESP32 "Test connection" is shown disabled until Stage 3; no network calls.
- First aid (`features/safety/first_aid_screen.dart`): 5-step drowning checklist, offline, with the CPR metronome.
- Incident log: one entry per newly raised Level 2 alarm (live or test video), saved with
  a thumbnail in the app documents directory (`path_provider`), newest 200 kept.
- Rescue Assistant is offline and rule-based: 6 topics with quick chips and keyword matching
  (`models/first_aid_guide.dart`; edit both languages together). First-aid texts (there, in the checklist and
  in `offline_answers.dart`) follow the European guidelines and have not been reviewed by a medical
  professional. `widgets/cpr_metronome.dart`: 110 BPM pulse with tick, vibration and a 30:2 breath pause.
- The manual siren and the alarm share one `AlarmPlayer` (two would fight for audio focus). `HomeShell`'s
  own player is used only while no live monitor is open.

## Design tokens (`lib/core/theme/app_theme.dart`: use these, no color literals)
Material 3, light and dark. Ordinary screens use `context.palette` (`AppPalette.light/dark`);
`AppColors` (the dark values) is for what is drawn on or over the video. Dark: background `#0B1622`,
surface `#12212F`, border `#27404F`, accent (ocean teal) `#35C6CC`, safe `#3DDC97`, warning `#FFB547`,
alarm (coral) `#F2484F`. Light: background `#F2F7F9`, accent `#0B7A84`. Card radius 16, control radius 12,
spacing `4/8/12/16/24` (`AppSpacing`), motion `AppMotion` (150/250 ms).
Glass (`GlassPanel`, blurred) only for chrome floating over the video; keep that chrome
to the top bar, the dock and alerts, never over the middle of the frame.
Launcher icon: `tool/render_icon.dart` renders the logo painter, then `dart run flutter_launcher_icons`.

## Stages
- Stage 1 (camera, inference, overlay, FPS) and Stage 2 (zone, tracker, temporal rules,
  alert UI): implemented.
- SAVER redesign (bilingual, light/dark, accounts, cloud sync, academy, assistant): implemented.
- Stage 3: ESP32 communication (HTTP/MQTT/BLE - ask before implementing).
- Step 2B (offline First-Aid/Rescue Assistant and CPR metronome): implemented.
- Tuning: `tool/replay.dart` runs clips through the real decoder, models and rules on an emulator and logs
  every frame. After any change to gates or rules, replay pools, swimmers and the treeline clip.
- Later: stream decoding (IP cam, drone Phase 2).
