# Architecture: Release Pipeline Setup

The secrets the release workflow reads, and the one-time steps that create them. What the
workflow does with them, and how to cut a release, is in [release-pipeline.md](release-pipeline.md).

## Required GitHub secrets

| Secret | What it is |
|---|---|
| `DEVELOPER_ID_P12_BASE64` | Base64 of the exported Developer ID Application cert + key (`.p12`) |
| `DEVELOPER_ID_P12_PASSWORD` | Password protecting that `.p12` |
| `SIGNING_IDENTITY` | Full identity string, e.g. `Developer ID Application: Your Name (TEAMID)` |
| `NOTARY_API_KEY_BASE64` | Base64 of the App Store Connect API key (`.p8`) |
| `NOTARY_API_KEY_ID` | The API key's Key ID |
| `NOTARY_API_ISSUER_ID` | The API key's Issuer ID |
| `SPARKLE_PRIVATE_KEY` | EdDSA private key exactly as exported by `generate_keys -x` (already base64 text) that signs the Sparkle appcast (planning 0009) |
| `TAP_BUMP_TOKEN` | Fine-grained PAT, `contents: write` on `abgregs/homebrew-river` **only** — pushes the rendered cask on each release (planning 0013) |

App Store Connect API key is used over an Apple ID + app-specific password — it
is revocable, has no 2FA interactivity, and scopes to notarization.

The Sparkle EdDSA key is independent of Apple's Developer ID signing — it is
Sparkle's own integrity check on the downloaded update. The workflow pipes it to
`sign_update` over **stdin** (never a file or a command argument), and
`sign_update` ships inside the Sparkle SwiftPM artifact, integrity-verified by
SPM against the checksum pinned in `Package.resolved` — so the appcast step adds
no unpinned action or extra download (0005 workflow hardening).

## One-time setup

1. Enroll in the Apple Developer Program; create a **Developer ID Application**
   certificate; export it from Keychain Access as a `.p12`.
2. In App Store Connect, create an API key with the **Developer** role; download
   the `.p8` (one-time download) and note the Key ID + Issuer ID.
3. `base64 -i cert.p12 | pbcopy` (and the `.p8`) into the secrets above.
4. Confirm tag protection is active (it is — see [../conventions/git.md](../conventions/git.md)).
5. **Sparkle keypair (one-time, planning 0009):** generate the EdDSA keypair with
   the `generate_keys` tool that ships in the Sparkle SwiftPM artifact (after a
   `swift build`, it lives under
   `.build/artifacts/sparkle/Sparkle/bin/generate_keys`). Running it prints the
   **public** key and stores the **private** key in your login Keychain. Then:
   - Paste the printed public key into `SUPublicEDKey` in
     [`Info.plist`](../../Sources/River/Resources/Info.plist), replacing the
     `REPLACE_WITH_SPARKLE_ED_PUBLIC_KEY` placeholder.
   - Export the private key (`generate_keys -x private-key.txt`) and store the
     file's contents **as-is** as the `SPARKLE_PRIVATE_KEY` secret
     (`gh secret set SPARKLE_PRIVATE_KEY < private-key.txt`). The export is
     already base64 text and the workflow pipes the secret straight into
     `sign_update --ed-key-file -`, so encoding it again breaks every signature.
     Back the key up in a password manager, then delete the file: a lost key
     means existing installs can never receive another update. **Never commit
     the private key.**

   Until both are in place, builds still ship, but Sparkle updates fail signature
   verification (safe-by-default) and the appcast step fails loudly on the
   missing secret.
6. **Tap-bump token (one-time, planning 0013):** create a **fine-grained PAT**
   restricted to the `abgregs/homebrew-river` repository with the
   `Contents: Read and write` permission and nothing else; store it as the
   `TAP_BUMP_TOKEN` secret. Least-privilege and revocable — it cannot touch
   this repo. The tap-bump step fails loudly if it's unset.

## Related

- [release-pipeline.md](release-pipeline.md) — what the workflow does, cutting a release, troubleshooting
- [../planning/0005_release-pipeline-security.md](../planning/0005_release-pipeline-security.md) — the security checklist behind the secret handling
- [../planning/0009_sparkle-auto-update.md](../planning/0009_sparkle-auto-update.md) — the Sparkle keypair
- [../planning/0013_release-automation.md](../planning/0013_release-automation.md) — the tap-bump token
