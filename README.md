# River

**Dictation that follows you wherever you go.**

Hold (or tap) a key, speak, and your words appear at the cursor — in any app you can type into, transcribed entirely on your Mac with [WhisperKit](https://github.com/argmaxinc/WhisperKit) or [FluidAudio](https://github.com/FluidInference/FluidAudio).

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue?style=for-the-badge)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-lightgrey?style=for-the-badge)
[![MIT License](https://img.shields.io/badge/License-MIT-green.svg?style=for-the-badge)](LICENSE)

**[Download River](https://github.com/abgregs/river/releases/latest/download/River.dmg)** · free · macOS 14+ on Apple Silicon · [all releases](https://github.com/abgregs/river/releases)

- Works everywhere you type — Slack, browser, terminal, IDE.
- Hold, Tap or Double-tap, on a shortcut you choose.
- Text is typed straight in, so your clipboard stays as it was.

Setup asks which model to use and downloads only that one into `~/Library/Application Support/River` (Whisper Small, the suggested one, is ~490 MB). Dictation doesn't need the network after that, unless a model's files are damaged and River downloads them again; the only other network use is checking for updates, which asks first.

## River's promises

These describe River as it comes: download it, finish setup, and dictate.

- **Free, always.** The River you download is free and stays free: no price, no subscription, no account. Anything extra is yours to choose, and dictation never needs it.
- **Quick to start.** Setup takes you straight to dictating: grant the permissions macOS asks for, pick a model, and press your key.
- **Light.** The model you pick is River's only large download. The smallest, Whisper Base, is 147 MB.
- **Local.** Your voice is transcribed on your Mac, and your audio and text stay on it, even text you copy with Copy last. River goes online only to download the model you pick and, if you agree, to check for updates.
- **Private.** No telemetry, no analytics, no saved recordings. River keeps your last dictation in memory for Paste last, and quitting River forgets it.
- **Out of your way.** No nags, no upsells, no notifications you didn't ask for. River speaks up only when something needs you, such as a permission to grant or text it couldn't paste. Every River shortcut can be moved to keys you don't use.
- **Simple, always available.** Press a key, speak, and your words are typed at your cursor, with a few plain settings.
- **Extras are opt-in.** Anything River adds later stays off until you turn it on. Extras never change River as it comes, and they stay out of the way if you don't want them.

## Install

```bash
brew install --cask abgregs/river/river
```

Or [download the signed, notarized `.dmg`](https://github.com/abgregs/river/releases/latest/download/River.dmg) and drag River to Applications. Requires macOS 14+ on Apple Silicon.

## Uninstall

Moving River to the Trash, or `brew uninstall --cask river`, removes the app only. These stay on your Mac:

- `~/Library/Application Support/River/models`: every model you downloaded, 150 MB to 1.6 GB each. Settings → Model names this folder and the space it takes, with Show in Finder.
- `~/Library/Preferences/com.river.app.plist`: your settings.
- `~/Library/Caches/com.river.app`: the copies of the models that macOS compiled for this Mac.

To remove them, quit River and move `~/Library/Application Support/River` and the other two to the Trash. With Homebrew, one command removes the app and all three:

```bash
brew uninstall --zap --cask river
```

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
3. Follow River's setup window: grant Microphone and Accessibility (and Input Monitoring, if your macOS still asks for it), then pick a model. Granting these to a self-built binary is a high-trust action — see [what you're trusting](docs/architecture/distribution.md). While River is open and able to dictate it keeps the microphone ready: the last half second of audio is held in memory and discarded continuously, and nothing is saved, transcribed, or typed until you press the key. Turning off "Keep the microphone ready" in Settings stops this.

Contributors: start at [docs/_index.md](docs/_index.md) — conventions, architecture, and the roadmap all live there.

## Acknowledgments

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) (Argmax, MIT) — the on-device transcription engine
- [Whisper](https://github.com/openai/whisper) (OpenAI, MIT) — the speech models; code and weights are both MIT
- [FluidAudio](https://github.com/FluidInference/FluidAudio) (FluidInference, Apache-2.0) — the second on-device engine, for Parakeet and Phonon, with [text-processing-rs](https://github.com/FluidInference/text-processing-rs) (Apache-2.0) and [fastcluster](https://danifold.net) (BSD 2-Clause) built in
- [Parakeet TDT v2](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2) (NVIDIA) and [Phonon-2](https://huggingface.co/FermionResearch/Phonon-2) (Fermion Research, based on NVIDIA [Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3)) — speech models under CC BY 4.0, converted to Core ML by FluidInference
- [swift-transformers](https://github.com/huggingface/swift-transformers) and [swift-jinja](https://github.com/huggingface/swift-jinja) (Hugging Face, Apache-2.0) — tokenizer and model-hub plumbing
- Apple's [swift-argument-parser](https://github.com/apple/swift-argument-parser), [swift-collections](https://github.com/apple/swift-collections), [swift-crypto](https://github.com/apple/swift-crypto), and [swift-asn1](https://github.com/apple/swift-asn1) (Apache-2.0), plus [yyjson](https://github.com/ibireme/yyjson) (MIT) — transitive via WhisperKit

Models are downloaded at runtime from [argmaxinc/whisperkit-coreml](https://huggingface.co/argmaxinc/whisperkit-coreml) and FluidInference's Hugging Face repositories; this repository redistributes no model weights.

## License

[MIT](LICENSE) — every dependency is MIT or Apache-2.0.
