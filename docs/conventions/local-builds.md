# Conventions: Local Builds and On-Device Smoke

How to get a trustworthy dev build onto this machine and verify a PR against it. Written after two review cycles lost time to the same avoidable problems: smoking a stale branch, and mistaking a normal model load for a hang.

## The sequence

Run these in order. Each step exists because skipping it has produced a wrong result at least once.

```bash
# 0. Quit the app if it is running (see below — never rm -rf a live bundle)

# 1. Work from the worktree root, not with `git -C <path>`
cd ~/Developer/river-stack/<worktree>

# 2. Refresh the branch with main FIRST (maintainer-run — merges are not automated)
git merge origin/main

# 3. Remove the released cask so it can't shadow the dev build
brew uninstall --cask river

# 4. Build, bundle, sign, install
make install
```

**Run these from the worktree root.** The `git -C <absolute path> …` form has failed to take effect here in practice; `cd` first, then run the bare command.

### Refresh before you build — not after

A stacked branch is based on its parent, not on `main`. Smoking it un-refreshed tests a base that no longer exists.

This has bitten twice. A `feat/0002-0018-0020` build once pasted `[BLANK_AUDIO]` because it predated the non-speech annotation filter that had already merged. Later, PR #30's on-device smoke ran 17 commits behind `main`, missing both the annotation filter and two commits that changed how load-state is emitted through `AppState` — the exact seam the feature under test observed. The smoke passed and told us nothing about the code that would actually land.

**Verify before building:**

```bash
git rev-list --left-right --count origin/main...<branch>
```

The left number is how many commits `main` has that the branch doesn't. It must be `0` before an on-device smoke means anything. The right number — commits the branch has that `main` doesn't — is just the branch's own work and is expected to be non-zero.

**Verify the branch you will actually build from**, which is not necessarily the one you reviewed in. In a stacked review it is normal to read a *combined* diff from the upper worktree (so the lower PR's commits appear on a current base) while the lower PR's own branch sits far behind. Refreshing one worktree does nothing for its sibling. This bit us on #31: the review happened in a clean g10 while g09 — the branch that would actually be built and merged — was 18 commits behind.

### Quit the app before installing

`make install` does `rm -rf` on `/Applications/River.app`. Doing that to a running app deletes the bundle out from under a live process, and since TCC keys grants off bundle identity and signature, that is a good way to manufacture a confusing false negative that looks like a permissions regression.

### Clean slate before install

If the Homebrew cask is installed, `/Applications/River.app` belongs to it. Removing it first eliminates any ambiguity about which binary is running and which bundle holds the TCC grants. Cheap step; do it first rather than debugging a shadowed build later.

### A rebuild should not need a permission round-trip

Each `make install` re-signs with the self-signed "River Dev" identity. The Accessibility row survives a same-identity rebuild, and the app should launch reading `.granted`. The Grant → Refresh round-trip that earlier builds needed on every launch came from the app's own delivery probe racing an asynchronous event post, not from TCC; the probe is removed (planning 0012 section 6). If a rebuild launches reading not granted now, treat it as a real finding and check the logs before granting again (the setup wizard and Settings recheck by themselves; there is no Refresh button since planning 0040).

### A dev build does not update itself

A `make install` build is compiled without `RIVER_RELEASE`, so it never starts the Sparkle updater: no scheduled checks, no feed requests, and no "Check for Updates…" menu item. Before this gate, Sparkle saw the public release as newer than the dev build's `CFBundleVersion` 1 and replaced `/Applications/River.app` with it within minutes of launch. The `defaults write com.river.app SUEnableAutomaticChecks -bool false` workaround is no longer needed; a value already written is harmless to a dev build, but it does carry over to a release build installed on the same machine. To undo it, run `defaults delete com.river.app SUEnableAutomaticChecks`.

### Switching between a dev build and a release build costs the Accessibility grant

A `make install` build is signed with the self-signed "River Dev" identity; a build installed from the release DMG is signed with Developer ID. Same bundle identifier, different code signature — and TCC keys each grant to the identifier **plus** the signature's designated requirement, so it treats them as two different apps.

What that looks like in practice (measured while smoking `v0.1.0-rc1`, 2026-09-18):

- **Microphone** re-prompts on the first recording and re-grants in one click.
- **Input Monitoring** carried over. The log line `CGEventTap started` was the proof on 2026-09-18. Since planning 0040 it is not: River makes the tap only once Input Monitoring reads granted, and on macOS 27 an Accessibility grant alone lets the tap hear every app, so read the Input Monitoring status (the fresh-process check) instead.
- **Accessibility** did not. The old row has to be removed with **−** and `/Applications/River.app` re-added with **+**; the toggle alone does not rebind it.

So: **unmount the DMG before touching System Settings** (`hdiutil detach /Volumes/River`). While it is mounted there are two `River.app` bundles on disk, and a grant added for the disk image's copy will never apply to the installed one.

Quit River before editing the rows — a running app holds its TCC row, and edits often do not take effect until relaunch. Reach for `tccutil reset` only as a last resort: it clears the grant globally for the bundle ID, and the app has no in-app path to re-request Accessibility (it opens System Settings instead), so the recovery is longer than the problem.

Preferences and the model cache both survive the swap, which is convenient and misleading: a `selectedModel` left on `base.en` from dev testing follows you into the release build, where a new user picks a model in setup, with `small.en` suggested. Reset it before judging transcription quality or load time.

## Model preparation

What "Getting the model ready…" is doing on device, how to tell it from a hang, and which model to smoke with: [model-preparation.md](model-preparation.md).

## Related

- [model-preparation.md](model-preparation.md) — a model's first preparation on device, and the model to smoke with
- [../architecture/distribution.md](../architecture/distribution.md) — bundle ID, signing identities, where the model cache lives and why
- [anti-patterns.md](anti-patterns.md) — #3 (bundle integrity: `Info.plist` and `--entitlements` are mandatory at sign time)
- [git.md](git.md) — stacked-branch targeting and what touches `main`
- [../planning/0012_onboarding-permissions-polish.md](../planning/0012_onboarding-permissions-polish.md) — the permission round-trip this doc treats as expected
- [../planning/0022_transcription-eval-harness.md](../planning/0022_transcription-eval-harness.md) — the right instrument for model comparison
