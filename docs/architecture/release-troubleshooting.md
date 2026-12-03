# Architecture: Release Test Runs and Troubleshooting

How to exercise the [release pipeline](release-pipeline.md) without shipping, and what to do when one of its steps fails. Split from release-pipeline.md (2026-11-30).

## Test runs

There is no dry-run mode and tags can't be deleted (tag protection), so the
safe way to exercise the pipeline end-to-end is a **suffixed pre-release tag**:

```bash
git tag v0.0.1-rc1 && git push origin v0.0.1-rc1
```

A suffixed tag is published as a GitHub **pre-release** (its numeric core,
`0.0.1`, goes into `CFBundleShortVersionString`). Verify the produced DMG is
genuinely notarized before trusting the real release:

```bash
spctl -a -vvv -t install River-0.0.1-rc1.dmg   # should report "accepted / Notarized Developer ID"
stapler validate River-0.0.1-rc1.dmg
```

### Rehearse a Sparkle update

Sparkle never offers a pre-release: an installed River reads `releases/latest/download/appcast.xml`, and GitHub's "latest" skips pre-releases. To check that an installed release updates to a candidate, point one Mac's copy at the candidate's feed with the `SUFeedURL` preference, which Sparkle reads in place of the one in `Info.plist` (`SPUUpdater.h`). First run 2026-12-03, `v0.2.1` → `v0.3.0-rc2`: passed on the automatic path.

Run each command on its own line: a chained line pasted into a terminal can merge two commands and put a stray `;` into the feed address, which Sparkle then fails to download with error 2001.

1. Make the Mac a user of the last release. Quit River and move it to the Trash, then reset its preferences and permissions:
   ```bash
   defaults delete com.river.app
   tccutil reset All com.river.app
   ```
   Install the last release's DMG, grant permissions in its onboarding, dictate once, and quit. Models on disk stay.
2. Point it at the candidate's feed:
   ```bash
   defaults write com.river.app SUFeedURL https://github.com/abgregs/river/releases/download/<tag>/appcast.xml
   ```
3. Take one path:
   - **Manual:** open River and choose Check for Updates….
   - **Automatic**, the path most users take: turn on both automatic settings and clear the last check, then open River and wait a few minutes; the update downloads with no window and installs when River quits.
     ```bash
     defaults write com.river.app SUEnableAutomaticChecks -bool true
     defaults write com.river.app SUAutomaticallyUpdate -bool true
     defaults delete com.river.app SULastCheckTime
     ```
4. Reopen River and confirm the new version (`defaults read /Applications/River.app/Contents/Info.plist CFBundleShortVersionString`), no setup window, permissions kept, the model loading, the shortcut carried over, and a dictation typing.
5. Remove the override, so the copy follows public releases again:
   ```bash
   defaults delete com.river.app SUFeedURL
   ```

Sparkle compares build numbers: the appcast's `sparkle:version` is the release run's number, so a later tag is always newer. When a check fails, `/usr/bin/log show --last 30m --info --predicate 'process == "River"'` shows Sparkle's error under `org.sparkle-project.Sparkle`.

## Troubleshooting

### `notarytool` fails with HTTP 403 "a required agreement is missing or has expired"

The message names agreements, and it means one of two things. **A key that has notarized before:** Apple has most likely updated its Program License Agreement; the Account Holder signs in at developer.apple.com and accepts it, then re-runs the failed run. That was the cause on `v0.3.0-rc2` (2026-12-03), two months after the last release. **A new or untested key:** it is also what a **stale or wrong-team App Store Connect API key** produces. Seen on `v0.1.0-rc1` (2026-09-18): accepting the current Apple Developer Program License Agreement did **not** clear it; **rotating the API key did**, and the same tag then passed on a re-run.

For a new or untested key, rotate first and investigate Apple's console second, the cheaper half:

1. App Store Connect → Users and Access → Integrations → App Store Connect API → **Team Keys** (a Team key has an Issuer ID; an Individual key does not, and the workflow needs one that does). Generate a key with the **Developer** role and download the `.p8` — one download only.
2. Update all three secrets: `base64 -i AuthKey_<id>.p8 | gh secret set NOTARY_API_KEY_BASE64`, then `NOTARY_API_KEY_ID` and `NOTARY_API_ISSUER_ID` (pipe them in with `echo -n` — a trailing newline inside either value fails authentication in a way that reads as unrelated).
3. Keep the old key active until a run succeeds, then revoke it.
4. Re-run the failed run (`gh run rerun <id> --failed`). The tag is the workflow's only input, and notarization happens before anything is published, so a failure leaves no partial release to clean up.

If a fresh key still 403s, it is genuinely account-side: the **Account Holder** (not an Admin) must accept the license agreement at developer.apple.com, membership must be unexpired, and acceptance can take time to propagate. `xcrun notarytool history --key … --key-id … --issuer …` answers the same question locally in seconds instead of a two-minute CI run.

**Why this is worth recording:** the error text names agreements whatever the cause: a stale key on `v0.1.0-rc1`, an updated agreement on `v0.3.0-rc2`. Whether the key has notarized before decides which to check first.

### The tap bump fails after a release has published

`TAP_BUMP_TOKEN` is a fine-grained personal access token, and those expire. The bump is the last step, so an expired token leaves the release live and the cask on the old version. Check its expiry at github.com/settings/tokens before tagging a release; after a failure, generate a new token with the same scope (contents: write on `abgregs/homebrew-river` only), update the secret and re-run the failed run.

### A pre-release tag does not bump the tap

By design (planning 0013) — the tap-bump step runs on releases only, and `SUFeedURL` resolves to the latest non-pre-release, so Sparkle never sees an rc either. To test `brew install` you need a real release tag, or the manual cask copy in [../../packaging/homebrew/README.md](../../packaging/homebrew/README.md).

## Related

- [release-pipeline.md](release-pipeline.md) — what the workflow does, its secrets and one-time setup, and cutting a release
- [../conventions/versioning-and-releases.md](../conventions/versioning-and-releases.md) — pre-release tags and what each channel sees
