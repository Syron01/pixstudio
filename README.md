```
             _______
            /       \
           | [] []  |
           | []  [] |
           |  [] [] |
            \      /
             \    /
             |    |
             |    |
            /     \
           /_______\
```

# PixStudio

A free painting studio for Android. Layers, frames, symmetry rulers, a brush
engine with stabilizers, 38 filters, timelapse capture and keyboard shortcuts.
Local-first, no account required.

## Features

- Brush, smudge, eraser, fill, shapes, text and transform tools.
- Layer stack with blend modes, alpha lock, clipping and merge.
- Animation frames with onion skins and playback.
- Rulers: line, circle, ellipse, mirror, kaleidoscope, rotational symmetry
  and one-point perspective.
- QuickShape hold-to-snap, gesture undo/redo, pressure-sensitive strokes.
- 38 filters and timelapse capture.
- Autosave that keeps working while you draw, survives backgrounding, and
  falls back to the last good archive if a project file is damaged.
- Heavy work runs off the UI thread: fill masks, magic-wand selection,
  project decoding and onion-skin composites are computed in isolates.
- Optional cloud backup and share codes (Google sign-in), built for the free
  Firebase Spark plan: Firestore metadata plus chunked Realtime Database
  blobs, with strict per-user security rules.

## Build

```bash
flutter pub get
flutter analyze
flutter test
flutter build appbundle --release
```

Android only: `com.pixstudio.pixstudio`, minSdk 24, signed with
`android/key.properties` (kept out of git). The release AAB reads
`android/app/google-services.json`; the Firebase project is `pixstudio-art`
and the CLI rules live in `firestore.rules` / `database.rules.json`.

## Firebase setup

Already done for release builds. To reproduce:

1. Enable Google sign-in (OAuth consent screen published to Production).
2. Register the app's SHA-1 and SHA-256 for both the upload key and the
   Google Play app-signing key.
3. `firebase deploy --only firestore:rules,database --project pixstudio-art`.
4. Restrict the Android API key to `com.pixstudio.pixstudio` and those
   fingerprints in Google Cloud Console.

Cloud limits are deliberate: 8 MB per project, 30-day share codes, and no
Cloud Storage (new Firebase projects require the paid Blaze plan for it).

## Tests

`flutter test` runs 314 tests: the controller/engine suite, multi-device
layout audits, accessibility target checks, deep UI flows, save-safety, undo
scope, archive recovery and cloud round-trip. `flutter analyze` is clean.

## Limitations

- Android only.
- Cloud backup and sharing require Google sign-in and are optional; the app
  works fully offline.
- Cloud projects are capped at 8 MB, share codes expire after 30 days.

## Status

Version 1.3.0+10. Live co-drawing rooms ("Atolye") are the next release; the
data model and rules are designed to fit inside the Spark plan's 100
simultaneous connections.
