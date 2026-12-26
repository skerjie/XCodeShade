import AppKit
import Combine
import Foundation
import ServiceManagement
import os

/// Central coordinator that bridges theme discovery and Xcode preference writes.
///
/// Xcode stores theme slots separately for light and dark appearances. Before Xcode 26
/// a running Xcode does not reliably pick up the other slot on its own, so this
/// coordinator observes system appearance changes and reapplies the active slot. Xcode
/// 26+ switches slots itself (`ThemeServicing.switchesSlotsWithAppearance`), and there
/// the reapply only refreshes the menu's state.
@MainActor
final class ThemeCoordinator: ObservableObject {

    // MARK: - Published State

    @Published private(set) var availableThemes: [XcodeTheme] = []
    /// Preview colors keyed by `XcodeTheme.id`, read on refresh so opening the panel is cheap.
    @Published private(set) var palettes: [String: ThemePalette] = [:]
    @Published private(set) var lightThemeID: String?
    @Published private(set) var darkThemeID: String?
    @Published private(set) var isDarkMode: Bool
    /// Non-nil when the last Launch at Login change failed.
    @Published private(set) var loginItemError: String?
    @Published private(set) var xcodeVersion: String?
    @Published private(set) var xcodeAppearance: XcodeAppearance = .system
    @Published private(set) var hiddenClassicThemeCount = 0
    @Published private(set) var launchesAtLogin: Bool = SMAppService.mainApp.status == .enabled
    /// Non-nil once a newer release is found on GitHub.
    @Published private(set) var availableUpdate: AvailableUpdate?

    private static let updateCheckInterval: TimeInterval = 24 * 60 * 60
    private static let dismissedUpdateKey = "dismissedUpdateVersion"

    private let themeService: ThemeServicing
    private let appearanceMonitor: AppearanceMonitoring
    private let updateChecker: UpdateChecker
    private let pasteboard: NSPasteboard
    private let defaults: UserDefaults
    private let applyDelay: DispatchQueue.SchedulerTimeType.Stride
    private let logger: Logger
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init(
        themeService: ThemeServicing = ThemeService(),
        appearanceMonitor: AppearanceMonitoring = AppearanceMonitor(),
        updateChecker: UpdateChecker = UpdateChecker(),
        pasteboard: NSPasteboard = .general,
        defaults: UserDefaults = .standard,
        applyDelay: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(300),
        logger: Logger = Logger(subsystem: "dev.andy.XCodeShade", category: "ThemeCoordinator")
    ) {
        self.themeService = themeService
        self.appearanceMonitor = appearanceMonitor
        self.updateChecker = updateChecker
        self.pasteboard = pasteboard
        self.defaults = defaults
        self.applyDelay = applyDelay
        self.isDarkMode = appearanceMonitor.isDarkMode
        self.logger = logger
        refreshThemes()
        bindAppearanceChanges()
        scheduleUpdateChecks()
    }

    /// Display name of the theme assigned to the current appearance.
    ///
    /// Falls back to the raw file name when the configured theme is gone from disk, so the
    /// panel names what is missing instead of going blank.
    var activeThemeName: String? {
        guard let preferenceValue = themeID(isDark: isDarkMode) else { return nil }

        return theme(isDark: isDarkMode)?.displayName ?? preferenceValue
    }

    /// The slot Xcode shows right now: its own Appearance setting wins over the system.
    var isDarkSlotInUse: Bool {
        switch xcodeAppearance {
        case .system: isDarkMode
        case .light: false
        case .dark: true
        }
    }

    /// The value stored in the light or dark slot, whether or not that theme still exists.
    func themeID(isDark: Bool) -> String? {
        isDark ? darkThemeID : lightThemeID
    }

    /// The theme in the light or dark slot, or nil when the slot is unset or its theme is gone.
    func theme(isDark: Bool) -> XcodeTheme? {
        guard let themeID = themeID(isDark: isDark) else { return nil }

        return availableThemes.first(where: { $0.preferenceValue == themeID })
    }

    /// The slot points at a theme that is no longer installed.
    func isMissing(isDark: Bool) -> Bool {
        themeID(isDark: isDark) != nil && theme(isDark: isDark) == nil
    }

    // MARK: - Public Actions

    /// Apply a theme to the current system appearance slot (light or dark).
    func selectTheme(_ theme: XcodeTheme) {
        apply(theme, isDark: isDarkMode)
    }

    /// Set the theme used when Xcode is in light mode.
    func setLightTheme(_ theme: XcodeTheme) {
        apply(theme, isDark: false)
    }

    /// Set the theme used when Xcode is in dark mode.
    func setDarkTheme(_ theme: XcodeTheme) {
        apply(theme, isDark: true)
    }

    /// Use one theme for both appearances.
    func setThemeForBothAppearances(_ theme: XcodeTheme) {
        apply(theme, isDark: false)
        apply(theme, isDark: true)
    }

    /// Register or unregister the app as a login item.
    ///
    /// Requires a signed bundle: an unsigned or ad-hoc build throws "Operation not permitted".
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            // Registering succeeds without effect after the user turned the item off there.
            loginItemError = enabled && SMAppService.mainApp.status == .requiresApproval
                ? "Allow XCodeShade in System Settings → General → Login Items."
                : nil
        } catch {
            logger.error("Login item update failed: \(error.localizedDescription, privacy: .public)")
            loginItemError = enabled
                ? "Couldn’t turn on. Move XCodeShade to Applications and try again."
                : "Couldn’t turn off. Remove XCodeShade in System Settings → General → Login Items."
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Re-scan theme directories for new or removed themes.
    func refreshThemes() {
        // Also re-syncs the login item, which the user can change in System Settings.
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        availableThemes = themeService.discoverThemes()
        palettes = Dictionary(uniqueKeysWithValues: availableThemes.compactMap { theme in
            guard let fileURL = theme.fileURL else { return nil }

            return ThemePalette(contentsOf: fileURL).map { (theme.id, $0) }
        })
        xcodeVersion = themeService.xcodeVersion()
        xcodeAppearance = themeService.xcodeAppearance()
        hiddenClassicThemeCount = themeService.hiddenClassicThemeCount()
        lightThemeID = themeService.readThemeID(isDark: false)
        darkThemeID = themeService.readThemeID(isDark: true)
        applyThemeForCurrentAppearanceIfNeeded()
    }

    /// Puts the current Xcode preference values on the pasteboard so they can be pasted
    /// into a bug report. The console copy stays for local debugging.
    func copyDiagnostics() {
        let diagnostics = themeService.diagnosticsSnapshot()
        logger.notice("Diagnostics: \(diagnostics.formatted, privacy: .public)")

        pasteboard.clearContents()
        pasteboard.setString(diagnostics.formatted, forType: .string)
    }

    /// Hides the available update until a newer version is released.
    func dismissUpdate() {
        defaults.set(availableUpdate?.version, forKey: Self.dismissedUpdateKey)
        availableUpdate = nil
    }

    // MARK: - Private

    private func apply(_ theme: XcodeTheme, isDark: Bool) {
        themeService.applyTheme(theme, isDark: isDark)
        if isDark { darkThemeID = theme.preferenceValue } else { lightThemeID = theme.preferenceValue }
    }

    /// The app is a login item that runs for weeks, so a launch-only check would in
    /// practice never run again.
    private func scheduleUpdateChecks() {
        checkForUpdates()

        Timer.publish(every: Self.updateCheckInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.checkForUpdates() }
            .store(in: &cancellables)
    }

    private func checkForUpdates() {
        Task {
            let update = await updateChecker.latestUpdate()
            let isDismissed = update?.version == defaults.string(forKey: Self.dismissedUpdateKey)
            availableUpdate = isDismissed ? nil : update
        }
    }

    private func bindAppearanceChanges() {
        // The menu must name the current appearance immediately; only the write is delayed.
        appearanceChanges()
            .sink { [weak self] isDark in self?.isDarkMode = isDark }
            .store(in: &cancellables)

        // Flipping the system appearance back and forth would otherwise rewrite Xcode's
        // preferences once per flip, and each write nudges IDEAppearance twice.
        appearanceChanges()
            .debounce(for: applyDelay, scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyThemeForCurrentAppearanceIfNeeded() }
            .store(in: &cancellables)
    }

    /// System appearance changes, without the value the publisher replays on subscribe:
    /// `refreshThemes` in `init` already applied that state.
    private func appearanceChanges() -> AnyPublisher<Bool, Never> {
        appearanceMonitor.isDarkModePublisher
            .removeDuplicates()
            .dropFirst()
            .eraseToAnyPublisher()
    }

    private func applyThemeForCurrentAppearanceIfNeeded() {
        guard let themeID = themeID(isDark: isDarkMode) else { return }
        guard let theme = theme(isDark: isDarkMode) else {
            // The panel shows this from `isMissing(isDark:)`; there is nothing to write.
            logger.error("Configured theme \(themeID, privacy: .public) is missing on disk")
            return
        }

        // Rewriting the slot Xcode already shows would be a no-op write on every flip.
        guard !themeService.switchesSlotsWithAppearance else { return }

        themeService.applyTheme(theme, isDark: isDarkMode)
    }
}
