# For every release set version, and sha256 to the value scripts/release.sh prints.
cask "xcodeshade" do
  version "1.1.0"
  sha256 "0e2f4370b9b114939ede223251e29b0acd089ac4a687ad6c0e2cc67b20bac824"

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
