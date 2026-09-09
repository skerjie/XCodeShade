import AppKit
import Foundation
import os

struct XcodePreferencesDiagnostics {
    let lightThemeID: String?
    let darkThemeID: String?
    let activeThemeID: String?
    let ideAppearance: Int?

    var formatted: String {
        [
            "XCFontAndColorCurrentTheme=\(lightThemeID ?? "nil")",
            "XCFontAndColorCurrentDarkTheme=\(darkThemeID ?? "nil")",
            "DVTFontAndColorCurrentTheme=\(activeThemeID ?? "nil")",
            "IDEAppearance=\(ideAppearance.map(String.init) ?? "nil")"
        ].joined(separator: ", ")
    }
}

protocol ThemeServicing {
    func discoverThemes() -> [XcodeTheme]
    func readThemeID(isDark: Bool) -> String?
    func applyTheme(_ theme: XcodeTheme, isDark: Bool)
    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics
}

protocol XcodePreferencesStoring {
    func string(forKey key: String) -> String?
    func integer(forKey key: String) -> Int?
    func setString(_ value: String, forKey key: String)
    func setInteger(_ value: Int, forKey key: String)
    @discardableResult
    func synchronize() -> Bool
}

final class CFPreferencesStore: XcodePreferencesStoring {

    private let domain: String

    init(domain: String) {
        self.domain = domain
    }

    func string(forKey key: String) -> String? {
        guard let value = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else {
            return nil
        }
        return value as? String
    }

    func integer(forKey key: String) -> Int? {
        guard let value = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else {
            return nil
        }

        if let number = value as? NSNumber {
            return number.intValue
        }

        if let string = value as? String, let parsed = Int(string) {
            return parsed
        }

        return nil
    }

    func setString(_ value: String, forKey key: String) {
        CFPreferencesSetAppValue(key as CFString, value as CFPropertyList, domain as CFString)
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

    /// Returns all available themes sorted: built-in first, then user-defined, alphabetically.
    ///
    /// Every installed Xcode ships the same set of built-in theme names, so those are
    /// deduplicated by file name; the active Xcode is scanned first and wins. User themes
    /// are not deduplicated against them: a user copy of a built-in theme keeps the same
    /// file name but is a separate row (see `XcodeTheme.id`).
    func discoverThemes() -> [XcodeTheme] {
        var themes: [XcodeTheme] = []
        var seenBuiltIns: Set<String> = []

        for directory in systemThemeDirectories() {
            for theme in scanDirectory(directory, isBuiltIn: true)
            where seenBuiltIns.insert(theme.fileName).inserted {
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
        preferences.string(forKey: isDark ? Self.darkKey : Self.lightKey)
    }

    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics {
        XcodePreferencesDiagnostics(
            lightThemeID: preferences.string(forKey: Self.lightKey),
            darkThemeID: preferences.string(forKey: Self.darkKey),
            activeThemeID: preferences.string(forKey: Self.activeKey),
            ideAppearance: preferences.integer(forKey: Self.ideAppearanceKey)
        )
    }

    // MARK: - Apply Theme

    /// Writes the theme into the light or dark slot and forces Xcode to reload it live.
    func applyTheme(_ theme: XcodeTheme, isDark: Bool) {
        let key = isDark ? Self.darkKey : Self.lightKey

        logger.debug("Apply theme \(theme.fileName, privacy: .public) to \(isDark ? "dark" : "light", privacy: .public) slot")

        preferences.setString(theme.fileName, forKey: key)
        preferences.setString(theme.fileName, forKey: Self.activeKey)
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
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return contents.compactMap { url in
            guard Self.themeExtensions.contains(url.pathExtension.lowercased()) else { return nil }
            return XcodeTheme(fileURL: url, isBuiltIn: isBuiltIn)
        }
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
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
