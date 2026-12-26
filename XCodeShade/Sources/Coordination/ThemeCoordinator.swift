import AppKit
import Combine
import Foundation
import ServiceManagement
import os

/// Central coordinator that bridges theme discovery and Xcode preference writes.
///
/// Xcode stores theme slots separately for light and dark appearances. Before Xcode 27
/// a running Xcode does not reliably pick up the other slot on its own, so this
/// coordinator observes system appearance changes and reapplies the active slot. Xcode
/// 27+ switches slots itself (`ThemeServicing.switchesSlotsWithAppearance`), and there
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
    @Published private(set) var loginItemError: LocalizedStringResource?
    @Published private(set) var xcodeVersion: String?
    @Published private(set) var xcodeAppearance: XcodeAppearance = .system
    @Published private(set) var hiddenClassicThemeCount = 0
    @Published private(set) var launchesAtLogin: Bool = SMAppService.mainApp.status == .enabled
    /// Non-nil while a newer version is on offer and the user has not hidden it.
    @Published private(set) var availableUpdate: String?

    private static let updateCheckInterval: TimeInterval = 24 * 60 * 60
    private static let dismissedUpdateKey = "dismissedUpdateVersion"

    private let themeService: ThemeServicing
    private let appearanceMonitor: AppearanceMonitoring
    private let appUpdater: AppUpdating
    private let pasteboard: NSPasteboard
    private let defaults: UserDefaults
    private let applyDelay: DispatchQueue.SchedulerTimeType.Stride
    private let logger: Logger
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init(
        themeService: ThemeServicing = ThemeService(),
        appearanceMonitor: AppearanceMonitoring = AppearanceMonitor(),
        appUpdater: AppUpdating = AppUpdater(),
        pasteboard: NSPasteboard = .general,
        defaults: UserDefaults = .standard,
        applyDelay: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(300),
        logger: Logger = Logger(subsystem: "dev.andy.XCodeShade", category: "ThemeCoordinator")
    ) {
        self.themeService = themeService
        self.appearanceMonitor = appearanceMonitor
        self.appUpdater = appUpdater
        self.pasteboard = pasteboard
        self.defaults = defaults
        self.applyDelay = applyDelay
        self.isDarkMode = appearanceMonitor.isDarkMode
        self.logger = logger
        refreshThemes()
        bindAppearanceChanges()
        scheduleUpdateChecks()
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
                ? .loginItemNeedsApproval
                : nil
        } catch {
            logger.error("Login item update failed: \(error.localizedDescription, privacy: .public)")
            loginItemError = enabled ? .loginItemTurnOnFailed : .loginItemTurnOffFailed
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Re-scan theme directories for new or removed themes.
    func refreshThemes() {
        // Also re-syncs the login item, which the user can change in System Settings.
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        availableThemes = themeService.discoverThemes()
        palettes = availableThemes.reduce(into: [:]) { palettes, theme in
            palettes[theme.id] = theme.fileURL.flatMap { ThemePalette(contentsOf: $0) }
        }
        xcodeVersion = themeService.xcodeVersion()
        hiddenClassicThemeCount = themeService.hiddenClassicThemeCount()
        readXcodeSettings()
        applyThemeInUse()
    }

    /// Picks up what was changed in Xcode itself since the last read. Cheap enough for every
    /// opening of the panel: theme files are read again only for a theme not seen before.
    func syncWithXcode() {
        readXcodeSettings()
        if isMissing(isDark: false) || isMissing(isDark: true) {
            refreshThemes()
        }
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
        defaults.set(availableUpdate, forKey: Self.dismissedUpdateKey)
        availableUpdate = nil
    }

    /// Shows the result of a check and installs the update if the user agrees.
    func checkForUpdates() {
        appUpdater.checkForUpdates()
    }

    // MARK: - Private

    private func readXcodeSettings() {
        xcodeAppearance = themeService.xcodeAppearance()
        lightThemeID = themeService.readThemeID(isDark: false)
        darkThemeID = themeService.readThemeID(isDark: true)
    }

    private func apply(_ theme: XcodeTheme, isDark: Bool) {
        themeService.applyTheme(theme, isDark: isDark, isInUse: isDark == isDarkSlotInUse)
        if isDark { darkThemeID = theme.preferenceValue } else { lightThemeID = theme.preferenceValue }
    }

    /// The app is a login item that runs for weeks, so a launch-only check would in
    /// practice never run again.
    private func scheduleUpdateChecks() {
        appUpdater.availableVersionPublisher
            .sink { [weak self] version in self?.offerUpdate(version) }
            .store(in: &cancellables)
        appUpdater.checkSilently()

        Timer.publish(every: Self.updateCheckInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.appUpdater.checkSilently() }
            .store(in: &cancellables)
    }

    private func offerUpdate(_ version: String?) {
        let isDismissed = version == defaults.string(forKey: Self.dismissedUpdateKey)
        availableUpdate = isDismissed ? nil : version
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
            .sink { [weak self] _ in self?.applyThemeInUse() }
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

    private func applyThemeInUse() {
        let isDark = isDarkSlotInUse
        guard let themeID = themeID(isDark: isDark) else { return }
        guard let theme = theme(isDark: isDark) else {
            // The panel shows this from `isMissing(isDark:)`; there is nothing to write.
            logger.error("Configured theme \(themeID, privacy: .public) is missing on disk")
            return
        }

        // Rewriting the slot Xcode already shows would be a no-op write on every flip.
        guard !themeService.switchesSlotsWithAppearance else { return }

        themeService.applyTheme(theme, isDark: isDark, isInUse: true)
    }
}
