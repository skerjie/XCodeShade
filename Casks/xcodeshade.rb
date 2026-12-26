# For every release set version, and sha256 to the value scripts/release.sh prints.
cask "xcodeshade" do
  version "1.0.1"
  sha256 "9e4e21763a41be38537f59d56fbd312deafbee78e9ad3d90c330f42fabab333a"

  url "https://github.com/skerjie/XCodeShade/releases/download/v#{version}/XCodeShade.zip"
  name "XCodeShade"
  desc "Menu bar utility that switches Xcode editor themes with the system appearance"
  homepage "https://github.com/skerjie/XCodeShade"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: :sonoma

  app "XCodeShade.app"

  uninstall quit: "dev.andy.XCodeShade"

  zap trash: "~/Library/Preferences/dev.andy.XCodeShade.plist"
end
