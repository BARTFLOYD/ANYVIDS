# ANYVIDS - Functional Spec (v1 slices)

This spec covers what is implemented or scaffolded NOW. Acceptance criteria
use Given/When/Then. Items marked LATER are recorded in CONTEXT.md roadmap.

## U-ledger (owner request, verbatim)

- U1 "rewrite the apk using flutter & rust" -> whole app in Flutter + Rust core. DONE (S0-S6 code).
- U2 "mostly everything, just exactly excluding only cast to tv and ads & monetization" -> everything except cast + ads/monetization. DEFERRED in slices S7-S13 (documented, tracked), excluded surfaces never implemented.
- U3 "1 & 2 (with a comprehensive instructions & context.md included inside the ZIP)" -> repo + CI APK build + CONTEXT.md + INSTRUCTIONS.md shipped and included in the CI source-zip artifact. DONE at scaffold level.
- U4 App name "ANYVIDS" -> applicationId app.anyvids.player. DONE.

## S1 Permissions

- Given first launch, When the app opens, Then a permissions page explains
  and requests: notifications, photos/videos/audio, all-files-access
  (MANAGE_EXTERNAL_STORAGE). App cannot proceed to library until
  all-files-access is granted (same model as XPlayer).

## S2 Library

- Given all-files-access, When home opens, Then folders under
  /storage/emulated/0 that contain videos are listed with counts.
- Given a folder, When tapped, Then its videos are listed in a grid with
  thumbnails, size, duration, sortable by name/size/date and filterable by
  min duration.

## S3 Player

- Given a video file, When tapped, Then it opens in the player and starts
  (resumed from saved position when the user enabled resume).
- Gestures: horizontal drag = seek, left half vertical = brightness,
  right half vertical = volume, double-tap sides = +-10s,
  long-press = 2x speed while held.
- Controls: play/pause, seek bar, prev/next (queue), speed menu
  (0.25x-4x), loop modes (off/one/all), AB repeat, audio track selection,
  subtitle selection from sibling subtitle files, decoder switch HW/SW.
- PiP: menu action enters Android picture-in-picture.

## S4 History & playlists

- Every playback > 5s writes/updates history (path, position, duration,
  last_played). History page lists and can clear.
- Playlists: create, rename, delete, add videos, play as queue.

## S5 Vault

- Given no PIN set, When vault opens, Then user creates a PIN (+ optional
  fingerprint gate).
- Import: pick files from library, file is AES-256-GCM encrypted into the
  app-private vault dir, original deleted (with confirm).
- Export: decrypt out of the vault and share.
- Rust core does all crypto; key is PBKDF2-HMAC-SHA256(PIN, salt, 310000 iters).
- Forgetting the PIN = vault data unrecoverable. Stated in UI.

## S6 Settings & themes

- Theme mode (system/light/dark), accent color, default decoder,
  resume-playback on/off, autoplay-next on/off, clear history.
