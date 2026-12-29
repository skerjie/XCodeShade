<div align="center">

<img src="docs/icon.png" width="128" alt="XCodeShade icon">

# XCodeShade

**Switch Xcode editor themes from the menu bar.<br>One theme for Light, one for Dark, both two clicks away.**

[![Release](https://img.shields.io/github/v/release/skerjie/XCodeShade)](https://github.com/skerjie/XCodeShade/releases/latest)
[![CI](https://github.com/skerjie/XCodeShade/actions/workflows/ci.yml/badge.svg)](https://github.com/skerjie/XCodeShade/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
[![MIT License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**English** · [Русский](README.ru.md)

[Install](#install) · [How to use](#how-to-use) · [How it works](#how-it-works) · [Build](#build)

<img src="docs/panel-light.png" width="340" alt="The panel in light mode: Light and Dark slots with code previews, search and the theme list">
&nbsp;
<img src="docs/panel-dark.png" width="340" alt="The same panel in dark mode, with the Dark slot in use">

</div>

## Why

Xcode can already keep one theme for light mode and another for dark. What it cannot do is
let you get at them quickly: changing a theme means opening Settings, finding the themes,
and leaving the code you are looking at.

XCodeShade keeps both themes in the menu bar and shows what your themes look like before
you pick one.

## Features

- **Both slots at a glance.** Light and Dark each show their theme on a piece of code, and
  the one Xcode uses right now is marked.
- **Colour previews in the list.** Every theme file shows its background and syntax colours.
- **Changes apply at once.** No Xcode restart, and the panel stays open so you can try
  themes one after another.
- **Follows the system.** When macOS switches between Light and Dark, so does the theme,
  unless Xcode itself is set to always be Light or Dark.
- **Keyboard friendly.** Search as soon as the panel opens, then move and apply without
  the mouse.
- **Stays out of the way.** No Dock icon, no analytics, optional Launch at Login.

### Works with old and new Xcode

<img src="docs/xcode-27.png" align="right" width="300" alt="The panel with Xcode 27.3: two custom themes and a grid of presets">

Xcode 27 replaced the theme system. XCodeShade supports both and picks the right one for
the Xcode you have selected.

| | Xcode 26 and older | Xcode 27 and newer |
| --- | --- | --- |
| Built-in | `.xccolortheme` files | presets such as Sunrise |
| Custom | `.xccolortheme` | `.xcworkspacecolortheme` |

Presets have no colour preview: their colours exist only inside Xcode.

<br clear="right">

### Tells you what is wrong

<img src="docs/notice.png" align="right" width="300" alt="A notice in the panel: Xcode is always Dark, so the Light theme will not show">

When a theme cannot show up, the panel says why and what to do about it:

- Xcode is set to always be Light or Dark
- the file of a chosen theme was deleted or renamed
- classic themes have to be imported into Xcode 27 or newer first
- Xcode was not found

<br clear="right">

## Install

You need **macOS 14 or later** and **Xcode**. The app runs on Apple Silicon and Intel.

### Download

1. Download **XCodeShade.zip** from the
   [latest release](https://github.com/skerjie/XCodeShade/releases/latest) and unzip it.
2. Move **XCodeShade.app** to your **Applications** folder.
3. Open it. The first time, a window shows where the app lives: in the menu bar, with no
   Dock icon.

The app is signed with a Developer ID and notarized by Apple, so macOS only asks the
usual question about an app downloaded from the internet.

### Homebrew

This repository is its own tap:

```bash
brew tap skerjie/xcodeshade https://github.com/skerjie/XCodeShade
brew install --cask skerjie/xcodeshade/xcodeshade
```

### Update

When a new version is out, the panel shows an **Update** button. Press it, and the app
downloads the new version, checks its signature, replaces itself and starts again. To look for
one yourself, open **Settings → Updates → Check Now**.

Versions 1.0.0 and 1.0.1 cannot update themselves: replace the app in Applications by hand once,
or run `brew upgrade --cask xcodeshade` if you used Homebrew.

### Uninstall

Turn off **Launch at Login** in the app's Settings, quit the app and move it to the Trash,
or run `brew uninstall --cask xcodeshade`. Xcode keeps the themes you chose.

## How to use

1. Click the icon in the menu bar. The slot Xcode uses right now is already selected.
2. Click a theme. Xcode changes at once.
3. To set the theme for the other appearance, click the other card first, then a theme. It
   shows up when macOS switches.

Or right-click a theme and choose **Use for Light**, **Use for Dark** or **Use for Both**.

| Key | Action |
| --- | --- |
| Any text | Search themes |
| <kbd>↑</kbd> <kbd>↓</kbd> | Move through the list |
| <kbd>↩</kbd> | Apply the highlighted theme |
| <kbd>⌘1</kbd> / <kbd>⌘2</kbd> | Choose for Light / Dark |
| <kbd>⌘,</kbd> | Settings |
| <kbd>Esc</kbd> | Clear the search, then close the panel |

### Add your own themes

In XCodeShade, open **Settings → Custom themes → Show in Finder**, put the theme files there
and press **Refresh** next to **Theme list**. If Xcode does not pick up a new file, restart it.

Xcode 27 and newer need `.xcworkspacecolortheme` files. Import classic `.xccolortheme` files
in Xcode first: **Settings → Appearance → Choose → Import…**, then press **Refresh**.

### Something is off?

In XCodeShade, press **Settings → Diagnostics → Copy** and paste the result into a
[new issue](https://github.com/skerjie/XCodeShade/issues/new). It holds your Xcode version
and theme preferences.

## How it works

XCodeShade writes Xcode's own preferences in the `com.apple.dt.Xcode` domain. Which keys
depends on the Xcode that `xcode-select` points at, or on the newest installed one when it
points at the Command Line Tools.

Xcode 27 and later keep both slots in one JSON value, `DVTWorkspaceThemeSettings`, and
apply a change to it immediately. The panel lists the built-in presets and your
`.xcworkspacecolortheme` files. Classic `.xccolortheme` themes have to be imported in
Xcode first (Settings → Appearance → Choose → Import…).

Older Xcode versions use these keys:

| Key | Meaning |
| --- | --- |
| `XCFontAndColorCurrentTheme` | theme for light appearance |
| `XCFontAndColorCurrentDarkTheme` | theme for dark appearance |
| `DVTFontAndColorCurrentTheme` | theme in use right now |
| `IDEAppearance` | nudged and restored to make a running Xcode reload the theme |

Built-in themes of older Xcode versions are read from inside Xcode, custom themes from
`~/Library/Developer/Xcode/UserData/FontAndColorThemes`.

Reaching another app's preference domain is not possible from inside the App Sandbox, so
the sandbox is off and the app cannot ship on the Mac App Store.

If you have pinned Xcode's appearance to Light or Dark in its own settings, Xcode stops
following the system and slot switching has no visible effect. XCodeShade preserves that
choice rather than resetting it.

## Privacy

On launch and once a day the app reads a [list of versions](appcast.xml) from GitHub, and shows
an Update button in the panel if there is a newer one. You can hide it until the next version.
Nothing is installed until you agree. Apart from these requests to GitHub, nothing leaves your
machine, and there is no analytics. Updates are handled by [Sparkle](https://sparkle-project.org).

## Build

You need Xcode 27 and [Tuist](https://tuist.dev) 4.218 or later.

```bash
tuist install
tuist generate
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' build
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' test
```

The project is set up for the author's signing team. To build without it, add
`CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=` to the `xcodebuild` commands,
as [CI](.github/workflows/ci.yml) does. Launch at Login does not work in such a build.

`.xcodeproj` and `.xcworkspace` are generated by Tuist from `Project.swift`; regenerate after
adding files or changing project settings.

`./scripts/release.sh` produces a signed, notarized and stapled build and needs a
Developer ID certificate. See the script header for the one-time notarytool setup.

## License

MIT — see [LICENSE](LICENSE).
