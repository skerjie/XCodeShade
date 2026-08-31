# XCodeShade

XCodeShade is a lightweight macOS menu bar app for switching Xcode editor themes.

It supports separate Light and Dark theme assignments and automatically reapplies the correct theme when system appearance changes.

## Features

- Lists built-in and custom Xcode themes
- One-click apply for current appearance slot
- Explicit assignment for Light and Dark slots
- Auto-reapply on `AppleInterfaceThemeChangedNotification`
- Diagnostics menu item for current Xcode preference keys
- Reveal custom themes directory in Finder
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
