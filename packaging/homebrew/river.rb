# Source-of-truth template for the Homebrew cask. The live copy lives in the
# separate tap repo (abgregs/homebrew-river) at Casks/river.rb and is a
# GENERATED artifact: on each release tag, release.yml substitutes `version`
# and `sha256` (from the published River-x.y.z.dmg.sha256) into this
# template and pushes the result to the tap (planning 0013). Edit the cask's
# shape here — never by hand in the tap. See packaging/homebrew/README.md.
cask "river" do
  version "0.1.0"
  sha256 "8addae1306d18974608792ce476b935f4fcbf7a4014484b4022ea9e80360eab0" # from the published .dmg.sha256

  url "https://github.com/abgregs/river/releases/download/v#{version}/River-#{version}.dmg"
  name "River"
  desc "Menu bar dictation app with on-device transcription"
  homepage "https://github.com/abgregs/river"

  depends_on macos: :sonoma # macOS 14+
  depends_on arch: :arm64   # Apple Silicon only

  # The app self-updates via Sparkle (planning 0009); tell Homebrew so
  # `brew upgrade` defers to Sparkle instead of fighting it. Users still get new
  # versions on `brew upgrade --greedy` or a cask bump.
  auto_updates true

  app "River.app"

  caveats <<~EOS
    River needs Microphone and Accessibility permissions, and Input
    Monitoring where your macOS still asks for it. On first launch,
    River's setup window guides you through granting them.

    River downloads each speech model you use (150 MB to 1.6 GB). Once a
    model is downloaded, dictation with it is fully on-device.
  EOS

  # `zap` also removes every downloaded model (150 MB to 1.6 GB each) and
  # Core ML's compiled copies of them in the caches folder; a plain uninstall
  # leaves both in place so a reinstall need not download or compile again.
  zap trash: [
    "~/Library/Preferences/com.river.app.plist",
    "~/Library/Application Support/River",
    "~/Library/Caches/com.river.app",
  ]
end
