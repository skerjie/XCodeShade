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
    /// Preview images keyed by `XcodeTheme.id`, rebuilt on refresh so opening the menu is cheap.
    @Published private(set) var swatches: [String: NSImage] = [:]
    @Published private(set) var lightThemeID: String?
    @Published private(set) var darkThemeID: String?
    @Published private(set) var isDarkMode: Bool
    /// Non-nil when the last apply could not complete, e.g. the configured theme file is gone.
    @Published private(set) var statusMessage: String?
    @Published private(set) var launchesAtLogin: Bool = SMAppService.mainApp.status == .enabled
    /// Non-nil once a newer release is found on GitHub.
    @Published private(set) var availableUpdate: AvailableUpdate?

    private static let updateCheckInterval: TimeInterval = 24 * 60 * 60

    private let themeService: ThemeServicing
    private let appearanceMonitor: AppearanceMonitoring
    private let updateChecker: UpdateChecker
    private let pasteboard: NSPasteboard
    private let applyDelay: DispatchQueue.SchedulerTimeType.Stride
    private let logger: Logger
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init(
        themeService: ThemeServicing = ThemeService(),
        appearanceMonitor: AppearanceMonitoring = AppearanceMonitor(),
        updateChecker: UpdateChecker = UpdateChecker(),
        pasteboard: NSPasteboard = .general,
        applyDelay: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(300),
        logger: Logger = Logger(subsystem: "dev.andy.XCodeShade", category: "ThemeCoordinator")
    ) {
        self.themeService = themeService
        self.appearanceMonitor = appearanceMonitor
        self.updateChecker = updateChecker
        self.pasteboard = pasteboard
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
    /// menu names what is missing instead of going blank.
    var activeThemeName: String? {
        guard let preferenceValue = isDarkMode ? darkThemeID : lightThemeID else { return nil }
        return availableThemes.first(where: { $0.preferenceValue == preferenceValue })?.displayName ?? preferenceValue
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
            statusMessage = nil
        } catch {
            logger.error("Login item update failed: \(error.localizedDescription, privacy: .public)")
            statusMessage = "Could not update Launch at Login"
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    /// Re-scan theme directories for new or removed themes.
    func refreshThemes() {
        // Also re-syncs the login item, which the user can change in System Settings.
        launchesAtLogin = SMAppService.mainApp.status == .enabled
        availableThemes = themeService.discoverThemes()
        swatches = Dictionary(uniqueKeysWithValues: availableThemes.compactMap { theme in
            guard let fileURL = theme.fileURL else { return nil }

            return ThemePalette(contentsOf: fileURL).map { (theme.id, $0.swatch()) }
        })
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

    // MARK: - Private

    private func apply(_ theme: XcodeTheme, isDark: Bool) {
        themeService.applyTheme(theme, isDark: isDark)
        if isDark { darkThemeID = theme.preferenceValue } else { lightThemeID = theme.preferenceValue }
        statusMessage = nil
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
        Task { availableUpdate = await updateChecker.latestUpdate() }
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
        guard let themeID = isDarkMode ? darkThemeID : lightThemeID else {
            statusMessage = nil
            return
        }

        guard let theme = availableThemes.first(where: { $0.preferenceValue == themeID }) else {
            logger.error("Configured theme \(themeID, privacy: .public) is missing on disk")
            statusMessage = "Theme “\(themeID)” is missing on disk"
            return
        }

        statusMessage = nil
        // Rewriting the slot Xcode already shows would be a no-op write on every flip.
        guard !themeService.switchesSlotsWithAppearance else { return }

        themeService.applyTheme(theme, isDark: isDarkMode)
    }
}
