# ANYVIDS - Build & Install Instructions

You need ZERO PC knowledge to get the APK. Route A is fully automated.

## Route A - Build in the cloud (no PC, free)

1. Create a GitHub account (or use yours) and sign in on github.com.
2. Tap the `+` (top right) > **New repository** > name it `anyvids` >
   Private > Create (do NOT add README).
3. Upload this project there. Easiest from a PC browser or with the GitHub
   mobile app "Import repository". (If you have the repo created by the
   assistant, skip this step.)
4. Open the repo > **Actions** tab > if asked, press **I understand my
   workflows, go ahead and enable them**.
5. Select the workflow **Build ANYVIDS APK** > **Run workflow** > Run.
6. Wait ~10-20 minutes. When green, open the run and download the artifact
   **ANYVIDS-apk** (contains `app-release.apk` and the signing keystore).
7. On your tablet: install the APK (allow "install unknown apps" if asked).

The same workflow also publishes a **source zip** artifact (with this
CONTEXT.md inside) if you ever need a portable copy.

## Route B - Build locally (needs a computer)

Requirements: Flutter 3.50.x (stable), JDK 17, Android SDK 36,
Rust stable + target `aarch64-linux-android`, cargo-ndk.

```sh
flutter pub get
cd native && cargo ndk -t arm64-v8a -o ../android/app/src/main/jniLibs build --release && cd ..
flutter build apk --release --target-platform android-arm64
```

The APK lands in `build/app/outputs/flutter-apk/app-release.apk`.

## Signing (route A)

The first CI run generates a keystore (`anyvids.keystore`) and uploads it with
the APK. **Download and keep it safe**: reinstall/updates should be signed
with the same key. To make signing stable, add repository secrets:

- `KEYSTORE_BASE64` = base64 of `anyvids.keystore`
- `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`

Create base64 on your tablet with any base64 tool, or ask the assistant to do
it from the artifact.

## Install on your tablet

1. Copy `app-release.apk` to the tablet.
2. Open it from Files; approve the install prompt.
3. First launch: grant "Photos and videos", then "All files access"
   (Settings > Apps > ANYVIDS > Permissions > Files and multimedia > Allow
   management of all files), then notifications (optional, used for
   background playback).

## Troubleshooting a red CI run

Open the failing job, copy the LAST ~50 red lines, and paste them back to the
assistant. Do not retry blindly: the failure loop needs the exact error.
