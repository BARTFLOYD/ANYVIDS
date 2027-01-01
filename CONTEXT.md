# ANYVIDS - Project Context

Read this file before touching anything. It is the single source of truth for
what this project is, why it looks the way it does, what is real and what is
not yet.

## 1. What ANYVIDS is

ANYVIDS is a clean-room, XPlayer-style media player for Android:

- Written in **Flutter** (UI) and **Rust** (core engine), per the owner's stack decision.
- Feature target = XPlayer 3.0.1 (`com.inshot.xplayer`, versionCode 301001) **minus**:
  - cast-to-TV (explicitly excluded by the owner), and
  - every ads / monetization surface (explicitly excluded).
- Private, side-load-only, no Play Store, no accounts, no analytics.

The feature target was derived by static analysis of the real XPlayer APK
(manifest, resources.arsc string pool, native library list). See section 6.

## 2. Verified facts from the XPlayer analysis (evidence base)

Observed directly inside `Video_Player_All_Format_3.0.1_APKPure.xapk`:

- Package `com.inshot.xplayer`, versionCode 301001, minSdk 24, targetSdk 36.
- Native engine: `libinxffm` (custom FFmpeg), `libinxplayer`, `libdav1d` (AV1),
  `libx264` + `libmp3lame` (encode/export), `libusb` (OTG), `libmmkv`.
- Feature surface (from manifest components + resources.arsc strings):
  - Player: HW/SW decoder switch, 4K/HDR mode, gestures (brightness / volume /
    seek / zoom), long-press speed, AB repeat, loop, autoplay-next,
    resume-where-left-off, background play, PiP service, screenshot.
  - Audio: equalizer with presets (incl. vocal boost), visual booster,
    music player + playlists, ringtone cutter, video-to-MP3 (premium there).
  - Subtitles: external subtitle loading, style memory, preferred language,
    AI subtitle translation (cloud + quota there).
  - Library: folders, recent, history, rename/delete/share/hide, sort/filter,
    playlists.
  - Private vault: private folder, fingerprint lock, uninstall protection
    (device admin).
  - Extras: junk cleaner, in-app browser + downloader, WhatsApp status saver,
    TubePlayer (online video), home-screen widgets, themes.
  - Monetization (excluded from ANYVIDS): AdMob, AppLovin, Bigo, InMobi,
    Play Billing, IAP paywalls.

## 3. ANYVIDS architecture

```
Flutter (Dart, Material 3)
  features/          screens: library, player, playlists, vault, settings
  core/db/           sqflite: history, playlists, settings
  core/rust/         hand-written dart:ffi bindings (no codegen step)
  core/scan/         Rust-backed folder scanner (video/audio discovery)
  core/vault/        PIN + fingerprint gate, vault storage orchestration

Rust core (cdylib, loaded via dart:ffi, C ABI, no codegen)
  scan_dir()         recursive video/audio file discovery (walkdir)
  sha256_file()      file integrity / duplicate detection
  derive_key()       PBKDF2-HMAC-SHA256 (PIN -> vault key)
  encrypt_file()     AES-256-GCM chunked stream writer (magic AVENC1)
  decrypt_file()     inverse, verifies GCM tags per chunk

Android host
  media_kit (libmpv + FFmpeg) does ALL playback: broad formats, HW decode
  (mediacodec), audio tracks, external subtitles, speed, AB repeat.
  MainActivity: PiP entry + biometric-compatible FragmentActivity base.
```

Key decisions and why:

| Decision | Why |
|---|---|
| `media_kit` for playback | XPlayer's engine is FFmpeg-based; libmpv gives the same broad-format reach (incl. 4K/HDR, AV1) without maintaining our own FFmpeg fork. |
| Rust via hand-written C ABI, not flutter_rust_bridge | No codegen step in CI = fewer moving parts; the core surface is small and stable. |
| Vault = AES-256-GCM, key = PBKDF2(PIN, salt) | No key material stored at rest; fingerprint is an entry gate (local_auth), not the crypto key. Forgetting the PIN means the vault data is unrecoverable (by design). |
| `MANAGE_EXTERNAL_STORAGE` (All files access) | Same model XPlayer uses; a side-loaded personal app can request it. Library scanning is then plain filesystem (Rust `scan_dir`). |
| Pin Flutter 3.50.4 + AGP 8.9.1 + Kotlin 2.1.0 + Gradle 8.11.1 | All versions were verified against pub.dev / Flutter releases / developer.android.com at scaffold time (2027-01-01). |
| No ads SDKs, no Firebase, no billing | Owner requirement. The app must work fully offline. |

## 4. Package identity

- App name: **ANYVIDS**
- applicationId: `app.anyvids.player` (permanent once distributed - do not change casually)
- minSdk 24 (Android 7.0), targetSdk 36, arm64-v8a.

## 5. Roadmap (slices)

Legend: [x] done, [~] partial, [ ] not started.

- [x] S0 scaffold: Flutter project, Rust core, CI APK build, docs
- [x] S1 permissions onboarding (media + all-files-access + notifications)
- [x] S2 library: folder tree, video grid, sort/filter, thumbnails
- [x] S3 player core: gestures, speed, loop, AB repeat, resume, playlist
      queue, external subtitle discovery + load, audio track select,
      HW/SW decoder switch, PiP entry
- [x] S4 history + playlists (sqflite)
- [x] S5 vault: PIN (+ fingerprint gate), import/encrypt, export/decrypt,
      AES-256-GCM Rust core
- [x] S6 settings + themes (dark/light, accent, resume & autoplay defaults)
- [~] S7 music player + playlists (Music tab + audio list + play-through
      media_kit; equalizer/visual booster still open)
- [ ] S8 ringtone cutter + video-to-MP3 (ffmpeg encode/export)
- [ ] S9 junk cleaner module
- [ ] S10 in-app browser + downloader (generic URL + clipboard; Cobalt
      candidate per owner preference, must be validated before claiming)
- [ ] S11 WhatsApp/Telegram status saver
- [ ] S12 home-screen widgets
- [ ] S13 screenshot capture in player, subtitle delay control, background
      audio service hardening

Excluded by decision: cast-to-TV, ads, IAP, AI-subtitle cloud quota (local
subtitle features only; an optional BYO-API translation hook may come later).

## 6. Verification status

- This scaffold was written in a sandbox with **no** Flutter/Gradle/Rust/Java
  toolchain. Every claim about the build is therefore STATIC-ONLY until CI
  says otherwise.
- `ANYVIDS.apk` produced by GitHub Actions = build evidence (VERIFIED for that
  commit). See docs/STATUS.md for the running ledger.
- Dependency versions in pubspec.yaml were checked live on pub.dev
  (2027-01-01). If CI reports a version conflict, fix versions in one place:
  pubspec.yaml / android/settings.gradle.
