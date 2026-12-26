import AppKit
import Foundation
import os

struct XcodePreferencesDiagnostics {
    let lightThemeID: String?
    let darkThemeID: String?
    let activeThemeID: String?
    let ideAppearance: Int?
    var xcodeVersion: String?
    var workspaceThemeSettings: String?

    var formatted: String {
        [
            "Xcode=\(xcodeVersion ?? "nil")",
            "XCFontAndColorCurrentTheme=\(lightThemeID ?? "nil")",
            "XCFontAndColorCurrentDarkTheme=\(darkThemeID ?? "nil")",
            "DVTFontAndColorCurrentTheme=\(activeThemeID ?? "nil")",
            "IDEAppearance=\(ideAppearance.map(String.init) ?? "nil")",
            "DVTWorkspaceThemeSettings=\(workspaceThemeSettings ?? "nil")"
        ].joined(separator: ", ")
    }
}

/// Xcode's own Appearance setting (`IDEAppearance`).
enum XcodeAppearance {
    case system
    case light
    case dark
}

protocol ThemeServicing {
    /// True when Xcode itself switches between the light and dark slot on a system
    /// appearance change, so nothing has to be rewritten then.
    var switchesSlotsWithAppearance: Bool { get }
    func discoverThemes() -> [XcodeTheme]
    func readThemeID(isDark: Bool) -> String?
    /// Puts the theme into a slot. `isInUse` says whether Xcode shows that slot right now.
    func applyTheme(_ theme: XcodeTheme, isDark: Bool, isInUse: Bool)
    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics
    /// Version of the Xcode whose theme system is in use, e.g. "27.3".
    func xcodeVersion() -> String?
    /// Light or Dark when the user pinned Xcode, which then ignores the system appearance.
    func xcodeAppearance() -> XcodeAppearance
    /// Classic theme files an Xcode 27+ does not list until they are imported; 0 before 27.
    func hiddenClassicThemeCount() -> Int
}

protocol XcodePreferencesStoring {
    func string(forKey key: String) -> String?
    func integer(forKey key: String) -> Int?
    func data(forKey key: String) -> Data?
    func setString(_ value: String, forKey key: String)
    func setInteger(_ value: Int, forKey key: String)
    func setData(_ value: Data, forKey key: String)
    @discardableResult
    func synchronize() -> Bool
}

final class CFPreferencesStore: XcodePreferencesStoring {

    private let domain: String

    init(domain: String) {
        self.domain = domain
    }

    func string(forKey key: String) -> String? {
        value(forKey: key) as? String
    }

    func integer(forKey key: String) -> Int? {
        let value = value(forKey: key)

        if let number = value as? NSNumber {
            return number.intValue
        }

        if let string = value as? String, let parsed = Int(string) {
            return parsed
        }

        return nil
    }

    func data(forKey key: String) -> Data? {
        value(forKey: key) as? Data
    }

    /// Xcode writes this domain too, and a cached value would be written back over its
    /// change, so every read asks for the current one.
    private func value(forKey key: String) -> CFPropertyList? {
        CFPreferencesAppSynchronize(domain as CFString)

        return CFPreferencesCopyAppValue(key as CFString, domain as CFString)
    }

    func setString(_ value: String, forKey key: String) {
        CFPreferencesSetAppValue(key as CFString, value as CFPropertyList, domain as CFString)
    }

    func setData(_ value: Data, forKey key: String) {
        CFPreferencesSetAppValue(key as CFString, value as CFData, domain as CFString)
    }

    func setInteger(_ value: Int, forKey key: String) {
        CFPreferencesSetAppValue(key as CFString, NSNumber(value: value), domain as CFString)
    }

    @discardableResult
    func synchronize() -> Bool {
        CFPreferencesAppSynchronize(domain as CFString)
    }
}

/// Discovers Xcode theme files on disk, reads active themes,
/// and writes theme selections into Xcode's preferences domain.
final class ThemeService: ThemeServicing {

    // MARK: - Constants

    private static let xcodeDomain = "com.apple.dt.Xcode"
    /// Key used by Xcode 14+ for the light-mode theme.
    private static let lightKey = "XCFontAndColorCurrentTheme"
    /// Key used by Xcode 14+ for the dark-mode theme.
    private static let darkKey = "XCFontAndColorCurrentDarkTheme"
    /// Key used by Xcode to track the currently-applied editor theme.
    private static let activeKey = "DVTFontAndColorCurrentTheme"
    private static let ideAppearanceKey = "IDEAppearance"
    private static let themeExtensions: Set<String> = ["xccolortheme", "dvtcolortheme"]

    // MARK: - Dependencies

    private let preferences: XcodePreferencesStoring
    private let isXcodeRunning: () -> Bool
    private let readDeveloperDirectory: () -> String?
    private let developerDirectoryTTL: TimeInterval
    private let installedXcodes: () -> [URL]
    private let userThemeDirectory: URL
    private let logger: Logger

    /// Last `xcode-select -p` result and when it was read. `nil` values are cached too:
    /// a failing lookup should not be retried once per directory scan either.
    private var cachedDeveloperDirectory: (value: String?, readAt: Date)?

    init(
        preferences: XcodePreferencesStoring = CFPreferencesStore(domain: ThemeService.xcodeDomain),
        isXcodeRunning: @escaping () -> Bool = ThemeService.defaultIsXcodeRunning,
        readDeveloperDirectory: @escaping () -> String? = ThemeService.defaultDeveloperDirectory,
        developerDirectoryTTL: TimeInterval = 60,
        installedXcodes: @escaping () -> [URL] = ThemeService.defaultInstalledXcodes,
        userThemeDirectory: URL = ThemeService.defaultUserThemeDirectory,
        logger: Logger = Logger(subsystem: "dev.andy.XCodeShade", category: "ThemeService")
    ) {
        self.preferences = preferences
        self.isXcodeRunning = isXcodeRunning
        self.readDeveloperDirectory = readDeveloperDirectory
        self.developerDirectoryTTL = developerDirectoryTTL
        self.installedXcodes = installedXcodes
        self.userThemeDirectory = userThemeDirectory
        self.logger = logger
    }

    // MARK: - Theme Discovery

    /// Themes of the system the active Xcode uses: Xcode 27+ themes or classic ones.
    func discoverThemes() -> [XcodeTheme] {
        usesWorkspaceThemes() ? discoverWorkspaceThemes() : discoverClassicThemes()
    }

    /// Returns all available themes sorted: built-in first, then user-defined, alphabetically.
    ///
    /// Every installed Xcode ships the same set of built-in theme names, so those are
    /// deduplicated by file name; the active Xcode is scanned first and wins. User themes
    /// are not deduplicated against them: a user copy of a built-in theme keeps the same
    /// file name but is a separate row (see `XcodeTheme.id`).
    private func discoverClassicThemes() -> [XcodeTheme] {
        var themes: [XcodeTheme] = []
        var seenBuiltIns: Set<String> = []

        for directory in systemThemeDirectories() {
            for theme in scanDirectory(directory, isBuiltIn: true)
            where seenBuiltIns.insert(theme.preferenceValue).inserted {
                themes.append(theme)
            }
        }
        themes.append(contentsOf: scanDirectory(userThemeDirectory, isBuiltIn: false))

        themes.sort { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn { return lhs.isBuiltIn }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
        return themes
    }

    // MARK: - Read Active Themes

    /// Returns the theme configured for the requested slot, or nil if it was never set.
    ///
    /// Deliberately does not fall back to `activeKey`: callers write this value back into
    /// the slot, so a fallback would copy the light theme into the dark slot and vice versa.
    func readThemeID(isDark: Bool) -> String? {
        if usesWorkspaceThemes() {
            return readWorkspaceSelection(isDark: isDark)?.preferenceValue
        }

        return preferences.string(forKey: isDark ? Self.darkKey : Self.lightKey)
    }

    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics {
        XcodePreferencesDiagnostics(
            lightThemeID: preferences.string(forKey: Self.lightKey),
            darkThemeID: preferences.string(forKey: Self.darkKey),
            activeThemeID: preferences.string(forKey: Self.activeKey),
            ideAppearance: preferences.integer(forKey: Self.ideAppearanceKey),
            xcodeVersion: xcodeVersion(),
            workspaceThemeSettings: preferences.data(forKey: Self.workspaceThemeSettingsKey)
                .map { String(decoding: $0, as: UTF8.self) }
        )
    }

    func xcodeAppearance() -> XcodeAppearance {
        switch preferences.integer(forKey: Self.ideAppearanceKey) {
        case 1:
            .light
        case 2:
            .dark
        default:
            .system
        }
    }

    // MARK: - Apply Theme

    /// Writes the theme into the light or dark slot of the system the active Xcode uses.
    func applyTheme(_ theme: XcodeTheme, isDark: Bool, isInUse: Bool) {
        if usesWorkspaceThemes() {
            applyWorkspaceTheme(theme, isDark: isDark)
        } else {
            applyClassicTheme(theme, isDark: isDark, isInUse: isInUse)
        }
    }

    /// Writes the theme into the classic light or dark slot and forces Xcode to reload it live.
    ///
    /// The active theme changes only with the slot in use; otherwise choosing a light theme
    /// in dark mode would turn the editor light at once.
    private func applyClassicTheme(_ theme: XcodeTheme, isDark: Bool, isInUse: Bool) {
        let key = isDark ? Self.darkKey : Self.lightKey

        logger.debug("Apply theme \(theme.preferenceValue, privacy: .public) to \(isDark ? "dark" : "light", privacy: .public) slot")

        preferences.setString(theme.preferenceValue, forKey: key)
        if isInUse {
            preferences.setString(theme.preferenceValue, forKey: Self.activeKey)
        }
        _ = preferences.synchronize()

        reloadXcodeTheme()
    }

    // MARK: - Live Reload

    /// Forces Xcode to re-read its theme by briefly changing IDEAppearance.
    ///
    /// Xcode observes IDEAppearance and reloads the theme for the current macOS
    /// appearance whenever it changes. The original value is restored immediately, so a
    /// user who pinned Xcode to Light (1) or Dark (2) keeps that choice.
    private func reloadXcodeTheme() {
        guard isXcodeRunning() else {
            logger.debug("Skip live reload because Xcode is not running")
            return
        }

        // Absent key means Xcode's default, Follow System.
        let original = preferences.integer(forKey: Self.ideAppearanceKey) ?? 0
        let nudge = original == 0 ? 1 : 0

        preferences.setInteger(nudge, forKey: Self.ideAppearanceKey)
        _ = preferences.synchronize()

        preferences.setInteger(original, forKey: Self.ideAppearanceKey)
        _ = preferences.synchronize()

        DistributedNotificationCenter.default().postNotificationName(
            .init("com.apple.dt.Xcode.PreferencesDidChange"),
            object: Self.xcodeDomain,
            userInfo: nil,
            deliverImmediately: true
        )

        logger.notice("Reloaded Xcode theme. \(self.diagnosticsSnapshot().formatted, privacy: .public)")
    }

    // MARK: - Path Helpers

    /// Theme directories of every Xcode on the machine, active one first.
    ///
    /// Xcodes.app keeps several versions side by side and not necessarily under
    /// `/Applications`, so the list comes from LaunchServices rather than fixed paths.
    private func systemThemeDirectories() -> [URL] {
        var directories: [URL] = []

        if let developerDir = developerDirectory() {
            // `xcode-select -p` points at Xcode.app/Contents/Developer.
            directories.append(
                Self.themeDirectory(inXcodeContents: URL(fileURLWithPath: developerDir).deletingLastPathComponent())
            )
        }

        for app in installedXcodes() {
            let directory = Self.themeDirectory(inXcodeContents: app.appendingPathComponent("Contents"))
            if !directories.contains(directory) { directories.append(directory) }
        }
        return directories
    }

    private static func themeDirectory(inXcodeContents contents: URL) -> URL {
        contents
            .appendingPathComponent("SharedFrameworks/DVTUserInterfaceKit.framework")
            .appendingPathComponent("Versions/A/Resources/FontAndColorThemes")
    }

    /// `xcode-select -p` costs a process spawn, and the answer only changes when someone
    /// runs `xcode-select -s`. Cached briefly: long enough that a scan is free, short
    /// enough that switching the active Xcode is picked up without restarting the app.
    private func developerDirectory() -> String? {
        if let cached = cachedDeveloperDirectory,
           Date().timeIntervalSince(cached.readAt) < developerDirectoryTTL {
            return cached.value
        }

        let value = readDeveloperDirectory()
        cachedDeveloperDirectory = (value, Date())
        return value
    }

    private func scanDirectory(_ directory: URL, isBuiltIn: Bool) -> [XcodeTheme] {
        Self.themeFiles(in: directory, extensions: Self.themeExtensions).map { url in
            XcodeTheme(fileURL: url, isBuiltIn: isBuiltIn)
        }
    }

    private static func themeFiles(in directory: URL, extensions: Set<String>) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return contents.filter { extensions.contains($0.pathExtension.lowercased()) }
    }

    // MARK: - Defaults

    static var defaultUserThemeDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Developer/Xcode/UserData/FontAndColorThemes")
    }

    /// Every registered Xcode, wherever it lives. Betas share the release bundle id.
    private static func defaultInstalledXcodes() -> [URL] {
        NSWorkspace.shared.urlsForApplications(withBundleIdentifier: xcodeDomain)
    }

    private static func defaultDeveloperDirectory() -> String? {
        runShell("/usr/bin/xcode-select", arguments: ["-p"])
    }

    private static func defaultIsXcodeRunning() -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dt.Xcode").first?.isTerminated == false
    }

    // MARK: - Shell Helper

    @discardableResult
    static func runShell(_ path: String, arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        guard (try? process.run()) != nil else { return nil }
        // Read before waiting: output larger than the pipe buffer would block the child on
        // write, and waitUntilExit would then never return.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Xcode 27+ themes
/// Xcode 27 replaced the classic theme keys with `DVTWorkspaceThemeSettings`: JSON with a
/// `light` and a `dark` slot. It neither reads nor maintains the classic keys, and
/// applies a change to this one live, without the IDEAppearance nudge.
extension ThemeService {
    private static let workspaceThemeSettingsKey = "DVTWorkspaceThemeSettings"
    private static let workspaceThemeExtensions: Set<String> = ["xcworkspacecolortheme"]
    /// The first major version that uses `DVTWorkspaceThemeSettings`.
    private static let firstWorkspaceThemesVersion = 27

    /// The Presets section of Xcode 27.3's theme picker, in its order. Xcode keeps these
    /// names only inside its code, so they cannot be read from disk; a name missing here
    /// still round-trips through `readWorkspaceSelection(isDark:)`.
    static let workspacePresets = [
        "Standard", "Sakura", "Ember", "Sunrise", "Midnight", "Neon Noir", "Cobalt", "Coral Reef", "Emerald"
    ]

    /// Presets in Xcode's order, then custom themes alphabetically.
    ///
    /// A preset a slot points at but the hardcoded list lacks (one a newer Xcode added) is
    /// appended, so it shows up and is not reported as missing.
    func discoverWorkspaceThemes() -> [XcodeTheme] {
        var presetNames = Self.workspacePresets
        for isDark in [false, true] {
            if case .preset(let name) = readWorkspaceSelection(isDark: isDark), !presetNames.contains(name) {
                presetNames.append(name)
            }
        }
        let presets = presetNames.map { name in
            XcodeTheme(displayName: name, selection: .preset(name), fileURL: nil)
        }
        let custom = Self.themeFiles(in: userThemeDirectory, extensions: Self.workspaceThemeExtensions)
            .map { url in
                let name = url.deletingPathExtension().lastPathComponent
                return XcodeTheme(
                    displayName: name,
                    selection: .savedRecipe(WorkspaceThemeSelection.recipeID(forThemeNamed: name)),
                    fileURL: url
                )
            }
            .sorted(by: { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending })

        return presets + custom
    }

    func hiddenClassicThemeCount() -> Int {
        guard usesWorkspaceThemes() else { return 0 }

        return Self.themeFiles(in: userThemeDirectory, extensions: Self.themeExtensions).count
    }

    /// The theme in one slot, or nil when the slot is unset or holds a case this app does
    /// not know, such as a classic theme.
    func readWorkspaceSelection(isDark: Bool) -> WorkspaceThemeSelection? {
        WorkspaceThemeSelection(slot: workspaceThemeSettings()?[Self.workspaceSlotKey(isDark: isDark)])
    }

    /// Points one slot at the theme. The other slot and any keys Xcode adds later are kept.
    /// Settings in a format this app cannot read are left alone rather than replaced.
    func applyWorkspaceTheme(_ theme: XcodeTheme, isDark: Bool) {
        guard var settings = workspaceThemeSettings() else {
            logger.error("Workspace theme settings have an unknown format, nothing was written")
            return
        }

        let selection = WorkspaceThemeSelection(preferenceValue: theme.preferenceValue)
        settings[Self.workspaceSlotKey(isDark: isDark)] = selection.slot

        guard let data = try? JSONSerialization.data(withJSONObject: settings) else {
            logger.error("Could not encode workspace theme settings")
            return
        }
        preferences.setData(data, forKey: Self.workspaceThemeSettingsKey)
        _ = preferences.synchronize()
    }

    /// Xcode 27+ keeps both slots in `DVTWorkspaceThemeSettings` and picks one by the
    /// current appearance on its own.
    var switchesSlotsWithAppearance: Bool { usesWorkspaceThemes() }

    /// Whether the active Xcode reads `DVTWorkspaceThemeSettings` instead of the classic keys.
    func usesWorkspaceThemes() -> Bool {
        guard let major = xcodeVersion()?.split(separator: ".").first.flatMap({ Int($0) }) else {
            return false
        }

        return major >= Self.firstWorkspaceThemesVersion
    }

    /// Version of the Xcode `xcode-select` points at. When it points at the Command Line
    /// Tools instead, the newest installed Xcode stands in, since that is the one in use.
    func xcodeVersion() -> String? {
        if let developerDirectory = developerDirectory(),
           let version = Self.xcodeVersion(atDeveloperDirectory: URL(fileURLWithPath: developerDirectory)) {
            return version
        }

        return installedXcodes()
            .compactMap { Self.bundleVersion(ofApp: $0) }
            .max(by: { $0.compare($1, options: .numeric) == .orderedAscending })
    }

    /// `xcode-select -p` gives Xcode.app/Contents/Developer.
    private static func xcodeVersion(atDeveloperDirectory directory: URL) -> String? {
        bundleVersion(ofApp: directory.deletingLastPathComponent().deletingLastPathComponent())
    }

    /// Read from Info.plist directly: `Bundle(url:)` caches per path, and an Xcode updated
    /// in place keeps its path.
    private static func bundleVersion(ofApp app: URL) -> String? {
        let infoPlist = app.appendingPathComponent("Contents/Info.plist")

        return NSDictionary(contentsOf: infoPlist)?["CFBundleShortVersionString"] as? String
    }

    private static func workspaceSlotKey(isDark: Bool) -> String {
        isDark ? "dark" : "light"
    }

    /// The decoded settings: empty when Xcode has not written any, nil when they are unreadable.
    private func workspaceThemeSettings() -> [String: Any]? {
        guard let data = preferences.data(forKey: Self.workspaceThemeSettingsKey) else {
            return [:]
        }

        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
