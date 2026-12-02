# Contributing to River

## Report a bug or ask for something

The easiest way to help is to [open an issue](https://github.com/abgregs/river/issues/new): a bug, something that didn't work the way you expected, or something you'd like River to do.

For a bug, include:

- what you did, what you expected, and what happened instead
- your macOS version, your Mac, and River's version (shown in Settings)
- for a dictation problem, the model and the Start by mode
- River's log from when it happened, if you can (next section)

Security problems go through private reporting instead: see [SECURITY.md](SECURITY.md).

## Get River's log

River writes to macOS's log under `com.river.app`. Watch it while you reproduce the problem:

```bash
/usr/bin/log stream --info --predicate 'subsystem == "com.river.app"'
```

Or show the last ten minutes, right after it happens, since macOS keeps the detailed lines only briefly:

```bash
/usr/bin/log show --last 10m --info --predicate 'subsystem == "com.river.app"'
```

The log holds River's states, timings, counts and model names, and error messages with your user name removed from file paths. It never holds what you said, neither audio nor text ([docs/conventions/logging.md](docs/conventions/logging.md)). Still, read it before you paste it into an issue.

## Pull requests

Pull requests are welcome. For anything bigger than a small fix, open an issue first so we can agree on the approach.

Before a pull request is reviewed:

- `swift test` passes on your Mac, and CI passes on the pull request. A known flaky test may need one rerun.
- You tried the change in the app (`make install`) and say what you checked. For anything visible, add a screenshot or a short screen recording.

How River is built, and why, is in [docs/_index.md](docs/_index.md), with the architecture rules in [AGENTS.md](AGENTS.md). Use them as context for your change.

## Build from source

`swift build` and `swift test` need only the Xcode Command Line Tools (`xcode-select --install`). `make install` also needs Xcode, selected with `sudo xcode-select -s /Applications/Xcode.app`, because it compiles the recording indicator's shader with Xcode's Metal compiler. You never open Xcode itself.

1. One-time: create a self-signed certificate named "River Dev" (Keychain Access → Certificate Assistant → Create a Certificate → Self Signed Root → Code Signing). Details in [docs/architecture/distribution.md](docs/architecture/distribution.md).
2. Build and install:
   ```bash
   git clone https://github.com/abgregs/river.git
   cd river
   swift build              # debug build
   swift test               # test suite
   make install             # release + sign + install to /Applications
   ```
3. Follow River's setup window: grant Microphone and Accessibility (and Input Monitoring, if your macOS still asks for it), then pick a model. Granting these to a self-built binary is a high-trust action — see [what you're trusting](docs/architecture/distribution.md).

A `make install` build never updates itself: Sparkle runs only in release builds, so the public release can't replace your build ([docs/architecture/distribution.md](docs/architecture/distribution.md)).
