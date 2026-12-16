# SAVER

AI Pool Safety & Rescue · حماية ذكية لحمامات السباحة

Watches a pool through the phone's camera and raises an alarm when a swimmer seems to be
drowning: YOLO11 detection on the phone, tracking and time-based rules, with an optional
Gemini check of each alert. Also: a swim safety academy, an AI safety assistant, an offline
CPR guide, and an incident history synced with Firebase. Arabic and English, light and dark.

SAVER can miss someone in trouble. It does not replace a lifeguard.

## Run

Copy `.env.example` to `.env` and add a Gemini API key (optional; without one, alarms are
decided on the phone alone and the assistant uses its built-in answers).

```
flutter run --release --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env
```

The key ends up inside the APK: do not publish a build that contains it.

## Firebase

- Authentication > Sign-in method: switch on **Email/Password**.
- Firestore > Rules: publish `firestore.rules`.

Guest mode needs neither.

## Tune

All detection thresholds are at the top of `lib/config/detection_config.dart`.

## Launcher icon

```
flutter test tool/render_icon.dart
dart run flutter_launcher_icons
```
