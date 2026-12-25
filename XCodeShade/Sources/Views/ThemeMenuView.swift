import SwiftUI

/// Main menu rendered inside the MenuBarExtra.
/// Uses `.menu` style so all items appear as native NSMenu entries.
struct ThemeMenuView: View {

    @ObservedObject var coordinator: ThemeCoordinator

    var body: some View {
        if let update = coordinator.availableUpdate {
            Button("Update available — \(update.version)") { NSWorkspace.shared.open(update.url) }
            Divider()
        }
        currentStateSection
        Divider()
        themePickerSection
        Divider()
        appearanceAssignSection
        Divider()
        actionsSection
    }

    // MARK: - Current State

    /// Names what is active right now, so the menu answers that without opening a submenu.
    @ViewBuilder
    private var currentStateSection: some View {
        let appearance = coordinator.isDarkMode ? "Dark Mode" : "Light Mode"
        Text("\(coordinator.activeThemeName ?? "No theme") · \(appearance)")
            .foregroundStyle(.secondary)

        if let statusMessage = coordinator.statusMessage {
            Text(statusMessage).foregroundStyle(.secondary)
        }
    }

    // MARK: - Theme Picker (apply to current appearance slot)

    @ViewBuilder
    private var themePickerSection: some View {
        let builtIn = coordinator.availableThemes.filter(\.isBuiltIn)
        let custom = coordinator.availableThemes.filter { !$0.isBuiltIn }

        if builtIn.isEmpty && custom.isEmpty {
            Text("No themes found").foregroundStyle(.secondary)
        } else {
            if !builtIn.isEmpty {
                themeSubmenu(title: "Built-in", themes: builtIn) { theme in
                    coordinator.selectTheme(theme)
                } isChecked: { theme in
                    activeThemeID == theme.preferenceValue
                }
            }
            if !custom.isEmpty {
                themeSubmenu(title: "Custom", themes: custom) { theme in
                    coordinator.selectTheme(theme)
                } isChecked: { theme in
                    activeThemeID == theme.preferenceValue
                }
            }
        }
    }

    // MARK: - Appearance Assignment

    private var appearanceAssignSection: some View {
        Menu("Assign to Appearance") {
            themeSubmenu(title: "Light", themes: coordinator.availableThemes) { theme in
                coordinator.setLightTheme(theme)
            } isChecked: { theme in
                coordinator.lightThemeID == theme.preferenceValue
            }

            themeSubmenu(title: "Dark", themes: coordinator.availableThemes) { theme in
                coordinator.setDarkTheme(theme)
            } isChecked: { theme in
                coordinator.darkThemeID == theme.preferenceValue
            }
        }
    }

    // MARK: - Actions

    private var actionsSection: some View {
        Group {
            Button("Refresh Themes") { coordinator.refreshThemes() }
            Button("Copy Diagnostics") { coordinator.copyDiagnostics() }
            Button("Reveal User Themes in Finder") { revealUserThemesFolder() }
            Toggle(
                "Launch at Login",
                isOn: Binding(
                    get: { coordinator.launchesAtLogin },
                    set: { coordinator.setLaunchAtLogin($0) }
                )
            )
            Divider()
            Button("Quit XCodeShade") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    // MARK: - Helpers

    /// The theme configured for the current system appearance.
    private var activeThemeID: String? {
        coordinator.isDarkMode ? coordinator.darkThemeID : coordinator.lightThemeID
    }

    private func themeSubmenu(
        title: String,
        themes: [XcodeTheme],
        action: @escaping (XcodeTheme) -> Void,
        isChecked: @escaping (XcodeTheme) -> Bool
    ) -> some View {
        Menu(title) {
            ForEach(themes) { theme in
                Toggle(isOn: Binding(get: { isChecked(theme) }, set: { _ in action(theme) })) {
                    if let swatch = coordinator.swatches[theme.id] {
                        Label { Text(theme.displayName) } icon: { Image(nsImage: swatch) }
                    } else {
                        Text(theme.displayName)
                    }
                }
            }
        }
    }

    private func revealUserThemesFolder() {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Developer/Xcode/UserData/FontAndColorThemes")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
