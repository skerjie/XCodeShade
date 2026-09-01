# XCodeShade

XCodeShade is a lightweight macOS menu bar app for switching Xcode editor themes.

It supports separate Light and Dark theme assignments and automatically reapplies the correct theme when system appearance changes.

## Features

- Lists built-in and custom Xcode themes with a colour preview per row
- One-click apply for current appearance slot
- Explicit assignment for Light and Dark slots
- Auto-reapply on `AppleInterfaceThemeChangedNotification`
- Menu header naming the active theme and appearance
- Copies the current Xcode preference keys for bug reports
- Reveal custom themes directory in Finder
- Launch at Login toggle (`SMAppService`)
- Tells you when a newer release is out
- Agent app (`LSUIElement = YES`), no Dock icon
- Warns in the menu when a configured theme file is missing

## Requirements

- macOS 14+
- Xcode installed
- Sandbox disabled (required for Xcode preference domain access)

## Build

```bash
tuist generate
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' build
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' -derivedDataPath Derived/Test test
```

## Update Check

On launch and once a day the app asks the GitHub Releases API whether a newer version
exists, and shows a menu entry linking to it if so. No other data leaves the machine, and
any failure is silent. There is no auto-install — `brew upgrade` is the intended path.

## Release

`./scripts/release.sh` builds Release, signs with Developer ID, notarizes, staples and
zips the app. It needs a notarytool keychain profile — see the script header.

## Theme Keys Used

Xcode preferences domain: `com.apple.dt.Xcode`

- `XCFontAndColorCurrentTheme`
- `XCFontAndColorCurrentDarkTheme`
- `DVTFontAndColorCurrentTheme`
- `IDEAppearance`

## Project Structure

```
XCodeShade/Sources/
├── XCodeShadeApp.swift
├── Models/XcodeTheme.swift
├── Services/
│   ├── ThemeService.swift
│   └── AppearanceMonitor.swift
├── Coordination/ThemeCoordinator.swift
└── Views/ThemeMenuView.swift
```

## License

MIT — see [LICENSE](LICENSE).
