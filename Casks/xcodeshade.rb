# For every release set version, and sha256 to the value scripts/release.sh prints.
cask "xcodeshade" do
  version "1.0.0"
  sha256 "e78f5e7900404f1e84eb58d38b60e3a22cf20de4221d3bd8910d1b2127ae46c5"

  url "https://github.com/skerjie/XCodeShade/releases/download/v#{version}/XCodeShade.zip"
  name "XCodeShade"
  desc "Menu bar utility that switches Xcode editor themes with the system appearance"
  homepage "https://github.com/skerjie/XCodeShade"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "XCodeShade.app"

  uninstall quit: "dev.andy.XCodeShade"

  zap trash: "~/Library/Preferences/dev.andy.XCodeShade.plist"
end
