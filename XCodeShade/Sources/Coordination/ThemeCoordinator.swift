import Combine
import Foundation
import os

/// Central coordinator that bridges theme discovery and Xcode preference writes.
///
/// Xcode stores theme slots separately for light and dark appearances:
///   - XCFontAndColorCurrentTheme      (light mode)
///   - XCFontAndColorCurrentDarkTheme  (dark mode)
///
/// This coordinator observes system appearance changes and reapplies the
/// active slot so running Xcode reflects theme changes immediately.
@MainActor
final class ThemeCoordinator: ObservableObject {

    // MARK: - Published State

    @Published private(set) var availableThemes: [XcodeTheme] = []
    @Published private(set) var lightThemeID: String?
    @Published private(set) var darkThemeID: String?

    let appearanceMonitor: AppearanceMonitoring

    private let themeService: ThemeServicing
    private let logger: Logger
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init(
        themeService: ThemeServicing = ThemeService(),
        appearanceMonitor: AppearanceMonitoring = AppearanceMonitor(),
        logger: Logger = Logger(subsystem: "dev.andy.XCodeShade", category: "ThemeCoordinator")
    ) {
        self.themeService = themeService
        self.appearanceMonitor = appearanceMonitor
        self.logger = logger
        refreshThemes()
        bindAppearanceChanges()
        applyThemeForCurrentAppearanceIfNeeded()
    }

    // MARK: - Public Actions

    /// Apply a theme to the current system appearance slot (light or dark).
    func selectTheme(_ theme: XcodeTheme) {
        let isDark = appearanceMonitor.isDarkMode
        themeService.applyTheme(theme, isDark: isDark)
        if isDark { darkThemeID = theme.id } else { lightThemeID = theme.id }
    }

    /// Set the theme used when Xcode is in light mode.
    func setLightTheme(_ theme: XcodeTheme) {
        themeService.applyTheme(theme, isDark: false)
        lightThemeID = theme.id
    }

    /// Set the theme used when Xcode is in dark mode.
    func setDarkTheme(_ theme: XcodeTheme) {
        themeService.applyTheme(theme, isDark: true)
        darkThemeID = theme.id
    }

    /// Re-scan theme directories for new or removed themes.
    func refreshThemes() {
        availableThemes = themeService.discoverThemes()
        lightThemeID = themeService.readThemeID(isDark: false)
        darkThemeID = themeService.readThemeID(isDark: true)
        applyThemeForCurrentAppearanceIfNeeded()
    }

    func printDiagnostics() {
        let diagnostics = themeService.diagnosticsSnapshot()
        logger.notice("Diagnostics: \(diagnostics.formatted, privacy: .public)")
    }

    // MARK: - Private

    private func bindAppearanceChanges() {
        appearanceMonitor.isDarkModePublisher
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.applyThemeForCurrentAppearanceIfNeeded()
            }
            .store(in: &cancellables)
    }

    private func applyThemeForCurrentAppearanceIfNeeded() {
        let themeID = appearanceMonitor.isDarkMode ? darkThemeID : lightThemeID
        guard
            let themeID,
            let theme = availableThemes.first(where: { $0.id == themeID })
        else {
            return
        }

        themeService.applyTheme(theme, isDark: appearanceMonitor.isDarkMode)
    }
}
