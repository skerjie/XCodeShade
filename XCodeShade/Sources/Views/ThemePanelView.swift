import SwiftUI

// MARK: - ThemePanelView
/// The panel under the menu bar icon: the theme page, and Settings as a second page.
struct ThemePanelView: View {

    @ObservedObject var coordinator: ThemeCoordinator

    @State private var page = Page.themes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Page {
        case themes
        case settings
    }

    private enum Constants {
        static let width = 360.0
    }

    var body: some View {
        ZStack {
            switch page {
            case .themes:
                ThemesPage(coordinator: coordinator, openSettings: { show(.settings) })
                    .transition(transition(from: .leading))
            case .settings:
                SettingsPage(coordinator: coordinator, close: { show(.themes) })
                    .transition(transition(from: .trailing))
            }
        }
        .frame(width: Constants.width)
        // Each opening starts on the theme page.
        .onAppear { page = .themes }
    }

    private func show(_ newPage: Page) {
        withAnimation(.easeInOut(duration: 0.25)) { page = newPage }
    }

    private func transition(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .push(from: edge)
    }
}

// MARK: - ThemesPage
/// Both slots on top, then every theme. A click on a theme puts it into the chosen slot,
/// which starts as the slot of the current appearance, so a theme change is two clicks.
private struct ThemesPage: View {

    @ObservedObject var coordinator: ThemeCoordinator
    let openSettings: () -> Void

    /// Which slot the list writes to. Follows the system appearance until a card is clicked.
    @State private var choosesDark = false
    @State private var query = ""
    @State private var highlightedID: String?
    /// Height of the unfiltered list. Kept while searching, so typing does not resize the panel.
    @State private var listHeight = Constants.maxListHeight
    @FocusState private var isSearchFocused: Bool

    private enum Constants {
        static let maxListHeight = 320.0
        static let listTopID = "top"
        static let presetColumns = 3
        static let footerHeight = 38.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0.0) {
            slotCards
                .padding([.horizontal, .top], 12.0)
            if hasNotice {
                notice
                    .padding(.horizontal, 12.0)
                    .padding(.top, 10.0)
            } else {
                chosenSlotHint
                    .padding(.horizontal, 15.0)
                    .padding(.top, 9.0)
            }
            if coordinator.availableThemes.isEmpty {
                emptyState
            } else {
                searchField
                    .padding(EdgeInsets(top: 8.0, leading: 12.0, bottom: 6.0, trailing: 12.0))
                themeList
            }
            updateRow
            if query.isEmpty {
                footer
            } else {
                keyboardHints
            }
        }
        .onAppear {
            coordinator.syncWithXcode()
            choosesDark = coordinator.isDarkSlotInUse
            query = ""
            highlightedID = nil
            isSearchFocused = true
        }
        .onChange(of: coordinator.isDarkSlotInUse) { _, isDark in choosesDark = isDark }
        .onChange(of: query) { _, _ in highlightedID = filteredThemes.first?.id }
        .background(shortcuts)
    }

    // MARK: Slots

    private var slotCards: some View {
        HStack(spacing: 8.0) {
            slotCard(isDark: false)
            slotCard(isDark: true)
        }
    }

    private func slotCard(isDark: Bool) -> some View {
        let theme = coordinator.theme(isDark: isDark)
        let isMissing = coordinator.isMissing(isDark: isDark)
        let preview: ThemePreview.Content = if let theme {
            coordinator.previewContent(for: theme)
        } else if isMissing {
            .missing
        } else {
            .placeholder(label: nil)
        }

        return SlotCard(
            isDark: isDark,
            themeName: theme?.displayName ?? coordinator.themeID(isDark: isDark).map(Self.displayName(forMissing:)),
            preview: preview,
            isInUse: coordinator.isDarkSlotInUse == isDark,
            isChosen: choosesDark == isDark,
            action: { withAnimation(.easeOut(duration: 0.15)) { choosesDark = isDark } }
        )
    }

    private var chosenSlotHint: some View {
        let effect: LocalizedStringResource = if choosesDark == coordinator.isDarkSlotInUse {
            .appliesNow
        } else {
            choosesDark ? .appliesWhenDark : .appliesWhenLight
        }
        let slot = Text(choosesDark ? .choosingForDark : .choosingForLight)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)

        return (slot + Text(verbatim: " ") + Text(effect))
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    /// Invisible, so the shortcuts work whatever the footer shows.
    private var shortcuts: some View {
        ZStack {
            Button(.light) { choosesDark = false }.keyboardShortcut("1")
            Button(.dark) { choosesDark = true }.keyboardShortcut("2")
            Button(.settings, action: openSettings).keyboardShortcut(",")
            Button(.quit) { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
        .opacity(0.0)
        .accessibilityHidden(true)
    }

    // MARK: Notices

    private var hasNotice: Bool {
        coordinator.isMissing(isDark: false) || coordinator.isMissing(isDark: true) || coordinator.xcodeAppearance != .system
    }

    /// At most one, most urgent first: a slot that points at nothing beats a pinned Xcode.
    @ViewBuilder
    private var notice: some View {
        if let missingIsDark = [choosesDark, !choosesDark].first(where: { coordinator.isMissing(isDark: $0) }),
           let themeID = coordinator.themeID(isDark: missingIsDark) {
            NoticeView(
                systemImage: "exclamationmark.triangle",
                tint: .orange,
                title: .missingTitle(name: Self.displayName(forMissing: themeID)),
                message: .missingMessage
            ) {
                Button(.refresh) { coordinator.refreshThemes() }
            }
        } else if coordinator.xcodeAppearance != .system {
            let pinnedDark = coordinator.xcodeAppearance == .dark
            NoticeView(
                systemImage: "pin",
                tint: .orange,
                title: pinnedDark ? .pinnedDarkTitle : .pinnedLightTitle,
                message: pinnedDark ? .pinnedDarkMessage : .pinnedLightMessage
            ) {
                EmptyView()
            }
        }
    }

    // MARK: Search and list

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: 7.0, style: .continuous)

        return HStack(spacing: 6.0) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(text: $query, prompt: Text(.search)) { Text(.search) }
                .textFieldStyle(.plain)
                .focused($isSearchFocused)
                .onKeyPress(.downArrow) { moveHighlight(by: 1) }
                .onKeyPress(.upArrow) { moveHighlight(by: -1) }
                .onKeyPress(.return) { applyHighlighted() }
                .onKeyPress(.escape) { clearOrClose() }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel(Text(.clearSearch))
            }
        }
        .padding(.horizontal, 8.0)
        .frame(height: 28.0)
        .background(.background.opacity(0.8), in: shape)
        .overlay(shape.strokeBorder(isSearchFocused ? Color.accentColor : .primary.opacity(0.2), lineWidth: isSearchFocused ? 1.0 : 0.5))
        // The system focus ring follows the plain text field, not the drawn field around it.
        .background(shape.inset(by: -1.5).stroke(Color.accentColor.opacity(isSearchFocused ? 0.5 : 0.0), lineWidth: 3.0))
    }

    private var themeList: some View {
        let custom = filteredThemes.filter { !$0.isBuiltIn }
        let builtIn = filteredThemes.filter(\.isBuiltIn)
        let presetsOnly = !builtIn.isEmpty && builtIn.allSatisfy { $0.fileURL == nil }

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0.0) {
                    if !custom.isEmpty || (query.isEmpty && (coordinator.hiddenClassicThemeCount > 0 || !missingThemeIDs.isEmpty)) {
                        sectionHeader(.sectionCustom)
                        importNotice
                        missingRows
                        ForEach(custom) { theme in row(theme) }
                    }
                    if !builtIn.isEmpty {
                        sectionHeader(presetsOnly ? .sectionPresets : .sectionBuiltIn)
                        if presetsOnly {
                            presetGrid(builtIn)
                        } else {
                            ForEach(builtIn) { theme in row(theme) }
                        }
                    }
                    if filteredThemes.isEmpty {
                        Text(.noMatches(query: query))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40.0)
                    }
                }
                .padding(.horizontal, 6.0)
                .padding(.bottom, 8.0)
                .id(Constants.listTopID)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    if query.isEmpty { listHeight = min(height, Constants.maxListHeight) }
                }
            }
            .frame(height: listHeight)
            .onAppear {
                if let id = coordinator.theme(isDark: choosesDark)?.id {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            .onChange(of: highlightedID) { _, id in
                // The first row brings its section header into view too.
                if id == filteredThemes.first?.id {
                    proxy.scrollTo(Constants.listTopID, anchor: .top)
                } else if let id {
                    proxy.scrollTo(id)
                }
            }
        }
    }

    private func sectionHeader(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(EdgeInsets(top: 8.0, leading: 9.0, bottom: 4.0, trailing: 9.0))
    }

    private func row(_ theme: XcodeTheme) -> some View {
        ThemeRow(
            name: theme.displayName,
            query: query,
            preview: coordinator.previewContent(for: theme),
            isLight: coordinator.lightThemeID == theme.preferenceValue,
            isDark: coordinator.darkThemeID == theme.preferenceValue,
            isChecked: coordinator.themeID(isDark: choosesDark) == theme.preferenceValue,
            isHighlighted: highlightedID == theme.id,
            action: { assign(theme) }
        )
        .id(theme.id)
        .contextMenu { assignMenu(theme) }
    }

    /// Values of the slots whose theme is gone; one entry when both slots share it.
    private var missingThemeIDs: [String] {
        let ids = [false, true].filter { coordinator.isMissing(isDark: $0) }.compactMap { coordinator.themeID(isDark: $0) }

        return ids.first == ids.last ? Array(ids.prefix(1)) : ids
    }

    @ViewBuilder
    private var missingRows: some View {
        if query.isEmpty {
            ForEach(missingThemeIDs, id: \.self) { themeID in
                MissingThemeRow(
                    name: Self.displayName(forMissing: themeID),
                    isLight: coordinator.lightThemeID == themeID,
                    isDark: coordinator.darkThemeID == themeID,
                    isChecked: coordinator.themeID(isDark: choosesDark) == themeID
                )
            }
        }
    }

    private func presetGrid(_ presets: [XcodeTheme]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6.0), count: Constants.presetColumns)

        return LazyVGrid(columns: columns, spacing: 6.0) {
            ForEach(presets) { theme in
                PresetTile(
                    name: theme.displayName,
                    query: query,
                    isLight: coordinator.lightThemeID == theme.preferenceValue,
                    isDark: coordinator.darkThemeID == theme.preferenceValue,
                    isChecked: coordinator.themeID(isDark: choosesDark) == theme.preferenceValue,
                    isHighlighted: highlightedID == theme.id,
                    action: { assign(theme) }
                )
                .id(theme.id)
                .contextMenu { assignMenu(theme) }
            }
        }
        .padding(.horizontal, 3.0)
    }

    @ViewBuilder
    private func assignMenu(_ theme: XcodeTheme) -> some View {
        Button(.useForLight) { coordinator.setLightTheme(theme) }
        Button(.useForDark) { coordinator.setDarkTheme(theme) }
        Button(.useForBoth) { coordinator.setThemeForBothAppearances(theme) }
    }

    @ViewBuilder
    private var importNotice: some View {
        let count = coordinator.hiddenClassicThemeCount
        if count > 0 && query.isEmpty {
            NoticeView(
                systemImage: "info.circle",
                tint: .secondary,
                title: .importTitle(count: count),
                message: .importMessage(version: coordinator.xcodeVersion ?? "26+")
            ) {
                Button(.showInFinder) { UserThemesFolder.reveal() }
                Button(.refresh) { coordinator.refreshThemes() }
            }
            .padding(.horizontal, 3.0)
            .padding(.bottom, 6.0)
        }
    }

    private var keyboardHints: some View {
        HStack(spacing: 0.0) {
            hint("↑ ↓", .hintMove)
            Spacer()
            hint("↩", .hintApply)
            Spacer()
            hint("⌘1 ⌘2", .hintSlot)
            Spacer()
            hint("esc", .hintClear)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 15.0)
        .frame(height: Constants.footerHeight)
        .overlay(alignment: .top) { Divider() }
    }

    private func hint(_ keys: String, _ action: LocalizedStringResource) -> some View {
        HStack(spacing: 5.0) {
            Text(keys)
                .foregroundStyle(.primary)
                .padding(.horizontal, 4.0)
                .background(.primary.opacity(PanelFill.hovered), in: RoundedRectangle(cornerRadius: 4.0, style: .continuous))
            Text(action)
        }
    }

    // MARK: Empty state, update, footer

    private var emptyState: some View {
        VStack(spacing: 8.0) {
            Image(systemName: coordinator.xcodeVersion == nil ? "questionmark.app.dashed" : "tray")
                .font(.system(size: 30.0))
                .foregroundStyle(.secondary)
            Text(coordinator.xcodeVersion == nil ? .xcodeNotFoundTitle : .noThemesTitle)
                .font(.title3.weight(.semibold))
            Text(coordinator.xcodeVersion == nil
                 ? .xcodeNotFoundMessage
                 : .noThemesMessage)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button(.showFolder) { UserThemesFolder.reveal() }
                    .actionButtonStyle()
                Button(.checkAgain) { coordinator.refreshThemes() }
                    .actionButtonStyle(isProminent: true)
            }
            .padding(.top, 4.0)
        }
        .padding(.horizontal, 26.0)
        .padding(.vertical, 34.0)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var updateRow: some View {
        if let update = coordinator.availableUpdate {
            HStack {
                Image(systemName: "arrow.down.circle").foregroundStyle(.tint)
                Text(.updateAvailable(version: update.version)).font(.callout)
                Spacer()
                Button(.download) { NSWorkspace.shared.open(update.url) }
                    .actionButtonStyle()
                Button(action: coordinator.dismissUpdate) { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help(Text(.hideUpdate))
                    .accessibilityLabel(Text(.hideUpdate))
            }
            .padding(.horizontal, 15.0)
            .frame(height: 40.0)
            .overlay(alignment: .top) { Divider() }
        }
    }

    private var footer: some View {
        HStack {
            Button(action: openSettings) { Label(.settings, systemImage: "slider.horizontal.3") }
            Spacer()
            if let version = coordinator.xcodeVersion {
                Text(.xcodeVersion(version: version)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button(.quit) { NSApp.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        .font(.callout)
        .padding(.horizontal, 14.0)
        .frame(height: Constants.footerHeight)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: Actions

    /// Themes matching the search, in list order: custom first, then built-in.
    private var filteredThemes: [XcodeTheme] {
        let matching = query.isEmpty
            ? coordinator.availableThemes
            : coordinator.availableThemes.filter { $0.displayName.localizedStandardContains(query) }

        return matching.filter { !$0.isBuiltIn } + matching.filter(\.isBuiltIn)
    }

    private func assign(_ theme: XcodeTheme) {
        if choosesDark {
            coordinator.setDarkTheme(theme)
        } else {
            coordinator.setLightTheme(theme)
        }
    }

    private func moveHighlight(by offset: Int) -> KeyPress.Result {
        let themes = filteredThemes
        guard !themes.isEmpty else { return .handled }

        let current = themes.firstIndex(where: { $0.id == highlightedID })
        let next = current.map { min(max($0 + offset, 0), themes.count - 1) } ?? 0
        highlightedID = themes[next].id

        return .handled
    }

    private func applyHighlighted() -> KeyPress.Result {
        guard let theme = filteredThemes.first(where: { $0.id == highlightedID }) else { return .ignored }

        assign(theme)

        return .handled
    }

    /// Esc clears the search first; with an empty search it closes the panel.
    private func clearOrClose() -> KeyPress.Result {
        if query.isEmpty {
            NSApp.keyWindow?.close()
        } else {
            query = ""
        }

        return .handled
    }

    /// The file name without extension for a classic theme; a saved recipe id has nothing
    /// better to show once its file is gone.
    private static func displayName(forMissing themeID: String) -> String {
        (themeID as NSString).deletingPathExtension
    }
}

// MARK: - UserThemesFolder
enum UserThemesFolder {

    /// Opens the user themes folder in Finder, creating it first so the click never fails.
    @MainActor
    static func reveal() {
        let url = ThemeService.defaultUserThemeDirectory
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
