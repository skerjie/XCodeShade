# Draft for the first release: set sha256 to the value scripts/release.sh prints.
cask "xcodeshade" do
  version "1.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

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
