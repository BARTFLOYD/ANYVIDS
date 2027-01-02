# Deployment model — non-negotiable

**Audience:** single user (device owner / sideload).

**Rule:** no capability restrictions for policy, store, multi-tenant, or “recommended defaults” that shrink features.

Implications:

- `MANAGE_EXTERNAL_STORAGE` / All-files access is allowed and preferred for library discovery.
- Deep scan defaults **on**.
- MediaStore remains available as an alternate path, not a compliance ceiling.
- Vault, FFI, background playback, and export/import are not feature-gated for store review.
- R8, signing, and CI remain for build quality — not for stripping user power.
- Play Store publication is **out of scope** unless explicitly requested later; sideload is the primary path.

This charter overrides any prior audit language that treated Play All-files policy as a defect.
