cask "bloodshelf" do
  version "@VERSION@"
  sha256 "@SHA256@"

  url "@URL@"
  name "Bloodshelf"
  desc "Media server and player for films, shows, music, photos and live TV"
  homepage "https://github.com/seriouslyseriousllc/bloodshelf"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Bloodshelf.app"

  uninstall launchctl: "com.seriouslyseriousllc.bloodshelf.server",
            quit:      "com.seriouslyseriousllc.bloodshelf.mac"

  # The media of the person is in a different directory and stays.
  zap trash: [
    "~/Library/Application Support/Bloodshelf",
    "~/Library/Caches/com.seriouslyseriousllc.bloodshelf.mac",
    "~/Library/HTTPStorages/com.seriouslyseriousllc.bloodshelf.mac",
    "~/Library/Preferences/com.seriouslyseriousllc.bloodshelf.mac.plist",
    "~/Library/Saved Application State/com.seriouslyseriousllc.bloodshelf.mac.savedState",
  ]
end
