# ANYVIDS - Status & Verification Ledger

Evidence levels: VERIFIED (named passing check), STATIC-ONLY (written but not
compiled here - no toolchain in the writing environment), UNVERIFIED, FAILED.

| Area | Status | Evidence |
|---|---|---|
| Feature map of XPlayer 3.0.1 | VERIFIED | Read from the APK: zip central directories, AndroidManifest.xml (inflated + parsed binary AXML), resources.arsc string pool, native lib list |
| Dependency versions | VERIFIED | pub.dev + Flutter releases + developer.android.com fetched 2027-01-01 |
| Flutter/Dart code (S0-S6) | STATIC-ONLY | No Flutter SDK in writing environment; first truth = CI `flutter build apk` |
| Rust core | STATIC-ONLY | No cargo in writing environment; first truth = CI cargo-ndk step |
| APK artifact | UNVERIFIED | Exists only after a green Actions run |
| Runtime behavior on tablet | UNVERIFIED | Requires install; report back findings |

## Build runs

| Date | Commit | Result | Notes |
|---|---|---|---|
| (none yet) | - | - | Run Actions > Build ANYVIDS APK |

## Failure protocol

If CI is red: copy the last ~50 error lines into the chat, one fix per
attempt, re-run. Update this table with each run (commit, result).

## 2027-01-02 craft pass

- CI: local.properties before any Gradle; removed `video_thumbnail` (jcenter).
- DESIGN.md + theme tokens (ink ladder, Ember default, type roles, 48dp targets).
- S7: Music tab + scan/list/play path.
- Hallmark/impeccable/frontend-ui-engineering applied at Flutter token + shell level
  (native app, not web: no CSS floor; same craft constraints).

## 2027-01-02 — flutter-rust-android-gha v1.1 applied

Skill: `flutter-rust-android-gha` iron laws + verified matrix.

| Pin | Was | Now |
|-----|-----|-----|
| AGP | 9.1.1 | **9.3.1** (Flutter 3.50 template) |
| Gradle | 9.3.1 | **9.5.0** (required for AGP 9.3) |
| KGP | 2.1.0 | **2.4.20** |
| NDK | 27.0.12077973 | **28.2.13676358** (16 KB default) |
| Workflow | empty-env fixed earlier | skill order + NDK r28 |

Evidence: STATIC-ONLY until green Actions run uploads ANYVIDS-apk.

- 2027-01-02 follow-up: platforms;android-37 missing on GHA image → compileSdk 36 + platform 36 only.

## 2027-01-02 03:54 +07 — FIRST GREEN APK (VERIFIED)

Run: https://github.com/BARTFLOYD/ANYVIDS/actions/runs/53197931734  
SHA: `4f42d4f`  
All 17 steps success.

Artifacts:
| Name | Size |
|------|------|
| ANYVIDS-apk | 33,261,832 bytes (~31.7 MB) |
| anyvids-keystore | 2,774 bytes |
| anyvids-source-zip | 20,876,550 bytes |

Evidence level: **VERIFIED** (artifact uploaded).

Skill applied: flutter-rust-android-gha v1.1 matrix
- AGP 9.3.1 / Gradle 9.5.0 / KGP 2.4.20
- NDK 28.2.13676358 (16 KB default)
- compileSdk 36 + permission_handler_android override 13.0.1
- Workflow order per iron laws

## 2027-01-02 — Actions Node 24 deprecation cleanup

- `actions/checkout@v4` → `@v5` (Node 24 runtime)
- `actions/setup-java@v4` → `@v5` (deprecated v4)
- `actions/upload-artifact@v4` → `@v5` (Node 24 runtime)

## 2027-01-02 — Wave 0+1 remediation (security)

Applied audit remediation without capability loss:

| ID | Fix |
|----|-----|
| C-01 | AVENC2: random file_id + base_nonce; dual decrypt AVENC1+AVENC2 |
| C-02 | Export decrypt to app cache only + finally delete |
| H-01 | Import default Copy; Move requires double confirm |
| H-02 | Biometric fail-closed (cancel/error aborts) |
| H-03 | Brightness MethodChannel accepts Map or Number; restore prior brightness |
| H-05 | Stop uploading keystore artifact |
| H-07 | Remove usesCleartextTraffic |
| M-02/M-03 | Remove unused riverpod + home_widget |

Rust unit test `avenc2_roundtrip_and_distinct_nonces` added (run in CI/native host).

## 2027-01-02 — Wave 2 library + DB

| ID | Fix |
|----|-----|
| H-04 | Dual library: MediaStore default + optional Deep scan (MES on demand) |
| M-06 | SQLite v2 + FOREIGN KEY ON DELETE CASCADE |
| M-07 | History timer 15s; AB loop 400ms |
| Player | Open `playable` (content URI or path) |

Permissions onboarding requests videos/audio first — not All-files.

## 2027-01-02 — Wave 3 R8, icon, tests

| ID | Fix |
|----|-----|
| R8 | minifyEnabled + shrinkResources + proguard-rules.pro (media_kit, FFI, Flutter, local_auth) |
| Icon | Adaptive vector launcher (ember chevron on near-black) |
| FGS | POST_NOTIFICATIONS; existing FOREGROUND_SERVICE_MEDIA_PLAYBACK |
| Tests | scanner_test + theme_test; CI `flutter test` before APK |

## 2027-01-02 — MediaSession + size report

| Item | Detail |
|------|--------|
| MediaSession | Native FGS MediaPlaybackService + notification actions |
| Dart bridge | sessionStart/Update/Stop + sessionEvents EventChannel |
| Player | Push state 2s; handle play/pause/next/prev/seek/stop |
| CI | Flutter tests + APK size in job summary |

## 2027-01-02 — Lock-screen seek + raster icons

| Item | Detail |
|------|--------|
| MediaSession | ACTION_SEEK_TO + duration metadata (seekable timeline) |
| Artwork | METADATA_KEY_ART/ALBUM_ART + notification large icon; default + optional file path |
| Icons | mipmap mdpi–xxxhdpi PNG launcher + adaptive layers + 512px media artwork |

## 2027-01-02 — Exhaustive audit hardening pass

| ID | Fix |
|----|-----|
| C-10 | getrandom CSPRNG; remove weak time/pid entropy fallback |
| H-10 | sessionUpdate uses startService (not startForegroundService spam) |
| H-12 | CI uploads R8 mapping.txt |
| M-10 | artPath only for image extensions |
| M-11 | `cargo test` in CI |
| M-12 | ServiceCompat.startForeground + FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK |

See docs/AUDIT_2027-01-02.md for full append-only finding log.

## 2027-01-02 — Single-user unrestricted charter

- Deployment model: **sideload / single-user only** (`docs/DEPLOYMENT_MODEL.md`)
- Deep scan **default ON**; onboarding requests All-files first
- Play Store policy is **not** a design constraint
- H-11 reclassified: MES is intentional capability, not a defect
