# ANYVIDS Design System

Production floor for the Flutter app. Tokens live in `lib/app/theme.dart`.
Do not introduce raw hex/RGB outside that file except temporary debug.

## Product surface

Private, ad-free media player (XPlayer-class features, no cast, no ads).
Primary device: Android tablet and phone, side-loaded. Dark is the default
operating mode (cinema room); light is supported.

## Visual world

- **Ink** near-black surfaces (`#0C0D0F` ladder), bone/on-surface text.
- **Accent** user-selectable; default Ember `#E25B2A`. No purple-blue
  gradient chrome, no neon, no emoji-as-icon.
- **Material 3** structure with explicit surface container ladder so dark
  mode is not a flat slab.
- **Type**: Material 2021 scale, slight negative tracking on titles only,
  zero tracking on labels (no all-caps labels).
- **Radius**: 8–12 for controls, 16 for dialogs. Consistent, not playful.
- **Density**: list rows ≥ 48 dp touch target; player chrome readable at
  arm's length on a 10" tablet.

## Interaction

- Every control meets 44–48 dp minimum target.
- Focus / keyboard: Material focus rings remain enabled.
- Haptics on primary media actions (play from list).
- Motion: system transitions only unless a gesture overlay needs feedback;
  respect OS reduced-motion when custom animation is added later.
- Empty / loading / error states are first-class, not afterthoughts.

## Navigation

Bottom `NavigationBar`, four destinations: Videos · Music · Playlists ·
Settings. Vault is reached from Settings (security surface, not a primary
tab). Player is a full-screen route over the shell.

## Out of scope for UI chrome

Cast, ads, IAP paywalls, cloud AI subtitle quotas, account screens.
