# Architecture: Distribution

Three channels, two signing identities, one stable bundle ID.

## Channels

1. **Source build** (devs) — clone, run `swift build`, install via the Makefile target. Local-signed.
2. **Homebrew cask** (power users) — `brew install --cask abgregs/river/river` (from the `abgregs/homebrew-river` tap) pulls the latest signed `.dmg`.
3. **GitHub Releases `.dmg`** (general users) — signed and notarized, drag-to-`/Applications`.

The App Store is intentionally not a channel. **Why:** the sandbox forbids global event taps, which would require redesigning the activation hotkey around a much weaker mechanism. See [overview.md](overview.md).

## Two signing identities

| Identity | Used by | Source | Lifetime |
|---|---|---|---|
| **River Dev** | Local installs via Makefile | Self-signed certificate in user's login keychain | Persistent across rebuilds on a developer machine |
| **Developer ID Application** | DMG releases and Homebrew cask | Apple Developer Program ($99/yr) | Tied to the Apple developer account |

Local builds always use River Dev. **Why:** ad-hoc signing produces a new code-directory hash on every build, which invalidates TCC entries (Accessibility / Input Monitoring), forcing the user to re-grant permissions every rebuild. A persistent local identity keeps grants stable across rebuilds, rows added in System Settings included: the "denied at launch" once blamed on pane-added rows was River's own probe, since removed (field correction below).

## Permissions across installs and rebuilds (field-corrected 2026-08-18)

The previous revision of this doc claimed TCC grants stick across rebuilds under the persistent identity. On-device experience during the 0004/0021/0002 smoke falsified that for Accessibility. The corrected model:

- **Rows created by tccd via a request API survive rebuilds.** Microphone (granted through the native `AVCaptureDevice.requestAccess` prompt) carried across a `make install` rebuild untouched. tccd records these against the signing identity, which the persistent cert keeps stable.
- **Pane-added Accessibility rows survive same-identity rebuilds too — but the app *reads* denied at launch.** Repeated rebuilds (2026-08-19) showed the lighter recovery works every time: Grant (Settings shows the row already on) → back → Refresh → granted. No reset, no re-add. So the row persists. **Corrected 2026-09-15:** the launch-time "not granted" was never `AXIsProcessTrusted()`, which logged granted on every launch. It was the app's own delivery probe racing an asynchronous event post, on every launch and not only after rebuilds; the probe is removed ([0012](../planning/0012_onboarding-permissions-polish.md) section 6).
- **Genuinely stale rows are the heavy case.** A row created against a *different* identity (the Homebrew-era build, or any identity churn) shows enabled in Settings while tccd refuses the running binary, and no recheck helps. Recovery: quit → `tccutil reset Accessibility com.river.app` → re-add fresh via **+** → relaunch. Toggling the stale row is a no-op.
- **River calls no request API for Accessibility or Input Monitoring.** [0012](../planning/0012_onboarding-permissions-polish.md) proposed calling them so tccd owns those rows as it does Microphone's; the setup wizard instead opens each list, where the user switches River on or drags it in from the wizard's panel, so the rows stay pane-added ([0040](../planning/0040_onboarding-permissions-step.md)). **Why:** Accessibility's request "can't be closed by the app, and stays behind on the Space the user started from while they grant on System Settings'" ([permissions.md](permissions.md)).
- **Release-channel users are on the durable path.** Developer ID + notarized builds keep one stable identity across upgrades (cask reinstall, Sparkle updates), so end users don't ride this edge. The one hard rule: never install a differently-signed build *over* a cask-owned app — uninstall the cask first (the 2026-08-14 lesson), or grants break with the same Settings-says-granted confusion.

Release builds use Developer ID. **Why:** macOS Gatekeeper warns sharply on Developer ID-unsigned downloads; for an app that asks for Accessibility this kills trust. Developer ID + notarization makes the app a first-class macOS citizen.

## What a source-build contributor is trusting

Two facts to understand before running `make install` and granting permissions:

- **The self-signed certificate is not scoped to River.** Once "River Dev" exists in the login keychain, any process running as your user can sign with it. It confers no system trust — Gatekeeper still treats the result as unidentified. Its only job is keeping the designated requirement (and therefore TCC grants) stable across rebuilds; the code-directory hash still changes on every build ([../conventions/local-builds.md](../conventions/local-builds.md)).
- **Granting Microphone + Input Monitoring + Accessibility to a self-built, non-notarized binary is the highest-trust permission set macOS has.** Nothing vouches for the binary except the source you built it from. The architecture keeps that reading tractable: each gated OS call has exactly one call site, in the corresponding [capability](capabilities.md).

## Bundle ID is load-bearing

The bundle ID is `com.river.app`. It must:

1. Be present in `Info.plist` as `CFBundleIdentifier`.
2. Match what's inside the `.app/Contents/MacOS/River` binary's code signature.
3. Stay stable across versions.

**Why:** TCC keys all permission grants by bundle ID + code signature. Changes to either look like a different app. Users see ghost entries in System Settings → Privacy & Security → Accessibility and have to re-grant. Most users will give up. See [permissions.md](permissions.md).

A bundle without `Info.plist` (or with a different `CFBundleIdentifier` than the binary) is *worse* than no signature at all: macOS may accept it for Input Monitoring but refuse synthetic key event posting (silently). This is exactly the failure mode that bricks the paste pipeline.

## The build script must produce a valid bundle

This is non-negotiable and documented in [../conventions/anti-patterns.md](../conventions/anti-patterns.md). Specifically:

- `.app/Contents/Info.plist` must exist and contain `CFBundleIdentifier`, `CFBundleName`, `CFBundleVersion`, `CFBundleShortVersionString`, `LSUIElement`, `NSMicrophoneUsageDescription`.
- `.app/Contents/Resources/` must contain `River.icns` (the app icon), the four menu bar glyph PNGs (`MenuBarReady`, `MenuBarWithDot`, each at 1x and 2x), `KawaGlass.metallib` (the Glass recording indicator's shader, [../design/kawa-identity.md](../design/kawa-identity.md)), and `ThirdPartyNotices.txt` (the full licence texts for the packages River ships and the credits for the models it downloads, [../planning/0036_settings-and-shortcuts.md](../planning/0036_settings-and-shortcuts.md); `CreditsTests` fails when a resolved package has no credit), all copied by `make bundle`. `make verify` fails if any is missing or if `Info.plist` has no `CFBundleIconFile`. The shader is compiled by the Makefile from `Sources/River/Shaders/KawaGlass.metal` (`xcrun metal`, then `xcrun metallib`), which `Package.swift` excludes: SwiftPM 5.10 has no Metal build step for an executable target. The Metal compiler ships with Xcode, not the Command Line Tools, so `make build` and every target after it (`make install` included) need Xcode selected; `swift build` and `swift test` do not. If the library fails to load at runtime, River logs once at `.error` and Glass draws the muted strokes, so a missing shader shows as a style that never moves rather than as an error. **Why:** SwiftPM has no asset pipeline for a hand-rolled bundle, so nothing but the Makefile puts these files in place — and a bundle missing them shows a blank Finder icon and an empty menu bar slot, with no runtime error (the same build-time-or-never posture as the bundle identifier).
- `codesign` must be invoked with `--entitlements path/to/River.entitlements --sign "River Dev"` (or Developer ID for releases).
- The app binary ships stripped, and `Sparkle.framework` ships arm64-only without its headers and module map; `make verify` fails if either regresses. A stripped binary keeps two symbols, `__mh_execute_header` and, on Xcode 26, the compiler runtime's weak `___isPlatformVersionAtLeast`, so the check allows those two by name and fails on any other (the `v0.3.0-rc1` release failed on the second, 2026-12-03). **Why:** SwiftPM has no Xcode archive step to do this, and the symbol table and Sparkle's Intel code were half of the app's 9.2 MB while nothing at runtime reads them. The dSYM keeps crash reports symbolicable; each release publishes it ([release-pipeline.md](release-pipeline.md)).

Local and release builds both go through the Makefile, `swift build` plus its bundle assembly, and `make verify` checks the result, the bundle ID by `codesign -dv` first ([../conventions/anti-patterns.md](../conventions/anti-patterns.md) #3, which records why not `xcodebuild`).

## Model cache

The setup wizard downloads the model the user picks, nothing before the pick, with `Constants.defaultModel` (currently `openai_whisper-small.en`, ~490 MB) marked as the suggested one ([0040](../planning/0040_onboarding-model-step.md)). It goes to `~/Library/Application Support/River/models/argmaxinc/whisperkit-coreml/<model>` (set via WhisperKit's `downloadBase`). The FluidAudio models go in the same models folder, at `models/FluidInference/<model>`: `FluidAudioLoader` hands FluidAudio that folder instead of its own default under Application Support, so the Model section's folder total, Show in Finder and Delete cover every model ([0037](../planning/0037_fluidaudio-engine.md), [0038](../planning/0038_model-storage.md)). Subsequent launches reuse the cached copy — only the first run sees the download cost. **Application Support, not WhisperKit's `~/Documents/huggingface` default:** Documents is TCC-protected, so downloading there triggers an "access your Documents folder" prompt and clutters the user's Documents — see [../planning/0010_relocate-model-cache.md](../planning/0010_relocate-model-cache.md).

The sandbox is intentionally off (see [permissions.md](permissions.md)), so the cache lives outside the app container and survives reinstalls. Model downloads and Sparkle's update check (below) are the app's only network behaviour, and neither carries user data ([../requirements/core-feature.md](../requirements/core-feature.md) item 6). A model already on disk loads with no network at all, unless its files won't load: then the engine downloads them again ([../planning/0004_model-loading-indicator.md](../planning/0004_model-loading-indicator.md), [../planning/0037_fluidaudio-engine.md](../planning/0037_fluidaudio-engine.md)). Core ML keeps each model's compiled copy for the Neural Engine in `~/Library/Caches/com.river.app`: a new build of River reuses it, and only new model files or an emptied cache (as a cache cleaner leaves it) cost the first preparation again, about 20 s for Parakeet TDT v2 and minutes for the large Whisper models ([../planning/0037_fluidaudio-engine.md](../planning/0037_fluidaudio-engine.md)).

FluidAudio adds about 14 MB to the app binary, mostly the text-processing library it links in (`text-processing-rs`, a static library, so nothing new is embedded or signed), and a clean release build takes several minutes longer. It also builds a resource bundle of text-to-speech pronunciation data, derived from GPL-3.0-or-later and CC-BY-SA-4.0 sources. River has no text-to-speech and `make bundle` copies only the files it names, so the data never ships; `make verify` fails if it is ever in the bundle.

## Releases

- Tag a release: `git tag vX.Y.Z && git push origin vX.Y.Z`. `v*` tags are protected — deletion and force-push are blocked (see [../conventions/git.md](../conventions/git.md)).
- [`.github/workflows/release.yml`](../../.github/workflows/release.yml) builds the tagged commit, signs with Developer ID (reusing `make` so the bundle-integrity check from [anti-pattern #3](../conventions/anti-patterns.md) runs on the release build too), notarizes the app and the DMG via `xcrun notarytool`, staples both, and publishes the `.dmg`, its SHA-256 checksum, the same DMG as `River.dmg` for the README's download link, the Sparkle appcast, and the zipped dSYM to the GitHub Release. Required secrets, one-time setup, and how to cut a release are in the [release-pipeline runbook](release-pipeline.md). First run: `v0.1.0` (2026-06-22).
- The Homebrew cask ([`../../packaging/homebrew/river.rb`](../../packaging/homebrew/river.rb)) points at the release `.dmg` and pins its published `sha256`.

Versioning rules and the tag-driven protocol are in [../conventions/versioning-and-releases.md](../conventions/versioning-and-releases.md).

## Updates

How an installed copy learns about a newer version differs by channel:

- **GitHub Releases `.dmg`** — [Sparkle](../planning/0009_sparkle-auto-update.md) provides in-app auto-update. The app embeds a `SPUStandardUpdaterController` (owned by `UpdaterManager`, wired from `AppDelegate`) that reads the `SUFeedURL` appcast the release workflow publishes on each tag; a "Check for Updates…" menu item triggers a manual check. **First launch:** Sparkle shows its built-in "check for updates automatically?" consent prompt before any network request, keeping the app's *second* network behaviour (after the model download) opt-in and transparent — consistent with [../requirements/core-feature.md](../requirements/core-feature.md) item 6. Updates are EdDSA-signed and verified against the embedded `SUPublicEDKey`, independent of Apple notarization.
- **Homebrew cask** — pull-based: `brew upgrade` (or `brew upgrade --cask river`) picks up new versions on the user's own schedule; Homebrew never notifies proactively. A release only becomes visible to Homebrew once the cask's `version` + `sha256` are bumped in the tap ([packaging/homebrew](../../packaging/homebrew/README.md)).
- **Source build** — `git pull` + `make install`. A `make install` build is compiled without `RIVER_RELEASE`, so `UpdaterManager` never starts Sparkle and the menu hides "Check for Updates…". **Why:** a dev build has `CFBundleVersion` 1, so a running updater sees the public release as newer and replaces the dev build in `/Applications` with it. Sparkle stays linked and embedded in both builds; only its start is gated, so `make verify` checks the same bundle.

The Homebrew cask is marked `auto_updates true` so `brew upgrade` defers to Sparkle instead of fighting it (planning 0009).

## Related

- [permissions.md](permissions.md) — bundle-ID stability and the TCC story
- [overview.md](overview.md) — why MAS is intentionally not a channel
- [release-pipeline.md](release-pipeline.md) — the tag-triggered build/sign/notarize/publish workflow
- [../conventions/versioning-and-releases.md](../conventions/versioning-and-releases.md) — versioning protocol and per-channel update behavior
