# Contributing to River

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

## Where to start

Start at [docs/_index.md](docs/_index.md): conventions, architecture, and the roadmap all live there.
