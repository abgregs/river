# Conventions: Doc Maintenance

The maintainer keeps `docs/` current as changes land: before a pull request merges, the maintainer checks the docs it touches against the change and fixes them in the same pull request. Contributors are not asked to update docs; [CONTRIBUTING.md](../../CONTRIBUTING.md) points them at `docs/` as context.

**Why:** this replaces the automated doc-sync routine ([../planning/0015_automated-doc-sync.md](../planning/0015_automated-doc-sync.md)), a scheduled GitHub Actions workflow that opened a pull request with doc fixes twice a month. Each pull request's docs are now reviewed before it merges, so the routine found little left to fix: its last run, #108, only added merged-PR notes (maintainer, 2026-12-02).

The routine was retired on 2026-12-02: its workflow (`.github/workflows/doc-sync.yml`) is deleted, and the maintainer removes its `doc-sync/cursor` branch, `doc-sync` label and `ANTHROPIC_API_KEY` secret once that deletion merges. Its full spec is in this file's history before that date.

## Related

- [../planning/0015_automated-doc-sync.md](../planning/0015_automated-doc-sync.md) — the routine's design and why it existed
- [git.md](git.md) — branch naming, commit format, and the PR skeleton
