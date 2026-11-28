# conventions/

How code is written in River. Read what's relevant before changing code in that area.

- [swift-style.md](swift-style.md) — naming, access control, file layout, when to extract types
- [logging.md](logging.md) — `os.Logger` usage; user content protected by omission, error strings path-redacted via `LogRedaction`
- [persistence.md](persistence.md) — `UserDefaults` keys, defaults, observation
- [tests.md](tests.md) — `swift-testing` framework, test patterns, what's exercised and what isn't
- [test-seams.md](test-seams.md) — the inventory of `internal` seams tests use (skip flags, `publishForTest`, injected clocks, stores and loaders) and how to mark one
- [test-harnesses.md](test-harnesses.md) — suites that render the shipped glyphs and app icon from `Constants` (and fail on drift), the env-gated snapshot harnesses (the indicator, the status ring and its row, Settings), plus the env-gated dictionary and transcription eval harnesses
- [git.md](git.md) — branches, conventional commits, stacked PRs, what touches `main`
- [doc-maintenance.md](doc-maintenance.md) — the automated doc-sync routine's spec: how `docs/` stays synced with the code, the confidence rubric, and the PR lifecycle
- [versioning-and-releases.md](versioning-and-releases.md) — tag-driven release protocol, SemVer rules, the two macOS version fields, per-channel update behavior
- [local-builds.md](local-builds.md) — getting a trustworthy dev build installed and smoke-tested; what switching between a dev and a release build costs
- [slow-model-loads.md](slow-model-loads.md) — why "Getting the model ready…" is a compile, not a download; what to check before calling a load stuck
- [anti-patterns.md](anti-patterns.md) — explicit "do not do this," with the why
