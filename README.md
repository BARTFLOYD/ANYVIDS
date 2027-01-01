# ANYVIDS

A private, ad-free video & music player for Android, rebuilt in **Flutter + Rust** in the spirit of XPlayer (Video Player All Format), excluding cast-to-TV and all ads/monetization by design.

- Language: Flutter (Dart, Material 3) UI + Rust core (AES-256-GCM vault, file scanner, checksums, key derivation) over a hand-written C ABI / dart:ffi bridge.
- Playback: `media_kit` (libmpv backend) for broad-format, hardware-accelerated playback including 4K/HDR.
- Delivery: GitHub Actions builds a signed side-load APK on every push. No Google Play, no accounts, no tracking, no ads.

Read [INSTRUCTIONS.md](INSTRUCTIONS.md) to build it with zero PC work, and [CONTEXT.md](CONTEXT.md) for the full architecture, decisions and roadmap.
