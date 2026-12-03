# Conventions: Versioning and Releases

How River versions and ships. The release *mechanics* (secrets, workflow steps, how to cut a release) live in the [release-pipeline runbook](../architecture/release-pipeline.md); this doc is the *protocol* — what to tag, how to number, and what a release means per channel.

## Releases are tag-driven

Every release is a **`vX.Y.Z` git tag pushed to `main`**. Pushing the tag is the entire action — [`.github/workflows/release.yml`](../../.github/workflows/release.yml) handles build, sign, notarize, and publish. No manual building or uploading.

```bash
git tag v0.2.0 && git push origin v0.2.0
```

- **The tag is the single source of truth for the version.** The workflow stamps it into `Info.plist` at build time — never hand-edit a version in source.
- **Tag from `main` only.** `main` is the protected, always-green branch; a release captures one specific commit on it. Don't tag a feature branch.
- **Tags are immutable.** `v*` deletion and force-push are blocked by a ruleset ([git.md](git.md)). To fix a bad release, ship the next version — never move or reuse a tag.

## Semantic Versioning

`MAJOR.MINOR.PATCH`:

| Bump | When | Example |
|---|---|---|
| **PATCH** | bug fixes, no behavior change | `0.1.0 → 0.1.1` |
| **MINOR** | new features, backward-compatible | `0.1.0 → 0.2.0` |
| **MAJOR** | breaking changes, or the deliberate "now stable" line | `0.x → 1.0.0` |

- **`0.x.y`** (where we start) signals "early, anything may change." The first public release is `0.1.0`.
- **`1.0.0`** is a statement of confidence, not a technical trigger — bump to it when *you* decide the app is stable.

## Pre-release / test tags

A suffixed tag — `vX.Y.Z-rc1`, `-beta1` — publishes as a GitHub **pre-release**. The workflow stamps the numeric core (`0.2.0`) into `CFBundleShortVersionString` and marks the release pre-release automatically. This is the **safe way to exercise the pipeline** before a real release (there is no dry-run, and tags can't be deleted).

## Two version fields (macOS)

An `.app` carries two version fields, serving different masters:

- **`CFBundleShortVersionString`** — the human "marketing" version (`0.2.0`), from the tag. What users see.
- **`CFBundleVersion`** — an internal **build number** that must only ever increase. The workflow sets it to the GitHub run number, so it climbs automatically. **Why it matters:** an auto-updater ([Sparkle](../planning/0009_sparkle-auto-update.md)) compares *this* field to decide "is there something newer," so it must stay monotonic — never reset it.

## What a release means per channel

| Channel | How users get the new version |
|---|---|
| **DMG download** | [Sparkle](../planning/0009_sparkle-auto-update.md) offers it in-app: automatically once the user agrees at first launch, or via "Check for Updates…" |
| **Homebrew** | `brew upgrade` (pull-based); the release workflow bumps the tap's cask (`version` + `sha256`) on every release ([0013](../planning/0013_release-automation.md)) |
| **Source build** | `git pull` + `make install` |

See [distribution.md](../architecture/distribution.md) for the full update story.

## Release checklist

The checks a release passes, each with the command or page that answers it, in the order they come (first run end to end on `v0.3.0`, 2026-12-03). `X.Y.Z` is the version. Run each command on its own line: a chained line pasted into a terminal can merge two commands.

Before tagging:

1. The CHANGELOG names the version. Rename `## [Unreleased]` to `## [X.Y.Z] - <date>`, add a one-line summary under it, and update the comparison links at the top; the workflow fails a full release without the section. Check it reads whole: `scripts/extract-changelog X.Y.Z`.
2. `TAP_BUMP_TOKEN` has not expired: its "Expires on" date at github.com/settings/personal-access-tokens. An expired token publishes the release and leaves the cask on the old version ([release-troubleshooting.md](../architecture/release-troubleshooting.md)).
3. A release candidate builds and updates the last release. Tag `vX.Y.Z-rc1` and wait for its pre-release, then update an installed copy of the last release to it ([release-troubleshooting.md](../architecture/release-troubleshooting.md), "Rehearse a Sparkle update").
4. A release build stays installed until after publishing: the candidate from step 3, or the last release's DMG from its release page. Day-to-day `make install` builds never update themselves, because Sparkle runs only in release builds ([../architecture/distribution.md](../architecture/distribution.md)), so the self-update check below needs one. Turn on its automatic updates:
   ```bash
   defaults write com.river.app SUEnableAutomaticChecks -bool true
   defaults write com.river.app SUAutomaticallyUpdate -bool true
   ```

After publishing (tag `vX.Y.Z` from `main`):

1. The release is Latest, with its notes from the CHANGELOG and five files (`River-X.Y.Z.dmg`, `River.dmg`, `River-X.Y.Z.dmg.sha256`, `appcast.xml`, `River-X.Y.Z.dSYM.zip`):
   ```bash
   gh release list --limit 1
   gh release view vX.Y.Z --json assets,body -q '(.assets[].name), (.body | split("\n") | map(select(length > 0)) | .[0])'
   ```
2. The README's Download link answers 200:
   ```bash
   curl -sL -o /dev/null -w '%{http_code}\n' https://github.com/abgregs/river/releases/latest/download/River.dmg
   ```
3. The public update feed lists the version with a build number above the last release's. The feed is the `appcast.xml` attached to each release, and the `latest` address serves the newest full release's; `sparkle:shortVersionString` is the version people see, and `sparkle:version` is the build number Sparkle compares, the release run's number (`v0.2.1` 14, `v0.3.0` 17). For the last release's, put its tag in place of `latest/download`, as in `releases/download/v0.2.1/appcast.xml`:
   ```bash
   curl -sL https://github.com/abgregs/river/releases/latest/download/appcast.xml | grep -E 'sparkle:(version|shortVersionString)'
   ```
4. The Homebrew cask carries the version and the published checksum; the two hashes match:
   ```bash
   gh api repos/abgregs/homebrew-river/contents/Casks/river.rb -q .content | base64 -d | grep -E '^ *(version|sha256)'
   curl -sL https://github.com/abgregs/river/releases/download/vX.Y.Z/River-X.Y.Z.dmg.sha256
   ```
5. An installed copy updates itself through the public feed. Check that no test feed is left (`defaults read com.river.app SUFeedURL` should say the key does not exist), quit River, clear the last check, then reopen River, wait a few minutes, and quit and reopen it:
   ```bash
   defaults delete com.river.app SULastCheckTime
   defaults read /Applications/River.app/Contents/Info.plist CFBundleShortVersionString
   ```
6. A fresh install works. Quit River and move it to the Trash, remove its preferences and permissions, and, for a first download, its models and their compiled copies:
   ```bash
   defaults delete com.river.app
   tccutil reset All com.river.app
   trash ~/Library/Application\ Support/River ~/Library/Caches/com.river.app
   ```
   Then download from the README's button, install, and run setup end to end: permissions, a model, the shortcut, the trial dictation.

Then return to `make install` builds. Their signature differs from the release's, so macOS asks for Microphone and Accessibility again; remove a stale River row under Accessibility first.

## Related

- [../architecture/release-pipeline.md](../architecture/release-pipeline.md) — the pipeline that runs on a tag; secrets and setup
- [../architecture/distribution.md](../architecture/distribution.md) — channels, signing identities, update delivery
- [git.md](git.md) — tag protection and the merge-to-`main` flow
- [../planning/0009_sparkle-auto-update.md](../planning/0009_sparkle-auto-update.md) — in-app auto-update, shipped in v0.1.0
