import AppKit
import Combine
import Foundation
import Testing
@testable import XCodeShade

/// Waits for something that should happen, polling instead of sleeping a fixed time:
/// a fixed sleep fails on a slow or loaded machine, the deadline only bounds a real failure.
@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(2)
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
struct ThemeCoordinatorTests {

    /// The real checker would hit GitHub; every coordinator test builds an offline one.
    private func makeCoordinator(
        _ service: ThemeServicing,
        _ appearance: AppearanceMonitoring,
        updateChecker: UpdateChecker = UpdateChecker(
            currentVersion: "1.0.0",
            fetch: { throw URLError(.notConnectedToInternet) }
        ),
        pasteboard: NSPasteboard = .general,
        defaults: UserDefaults = .standard,
        applyDelay: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(1)
    ) -> ThemeCoordinator {
        ThemeCoordinator(
            themeService: service,
            appearanceMonitor: appearance,
            updateChecker: updateChecker,
            pasteboard: pasteboard,
            defaults: defaults,
            applyDelay: applyDelay
        )
    }

    /// Gives a debounced apply time to run, for tests that expect no write. A test that
    /// expects one waits for it with `waitUntil` instead.
    private func waitForDebounce() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }

    @Test func setDarkTheme_writesTheDarkSlot() {
        let service = MockThemeService()
        let appearance = MockAppearanceMonitor(isDarkMode: true)
        let coordinator = makeCoordinator(service, appearance)
        service.appliedThemes.removeAll()

        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)
        coordinator.setDarkTheme(theme)

        #expect(service.appliedThemes.count == 1)
        #expect(service.appliedThemes[0].preferenceValue == theme.preferenceValue)
        #expect(service.appliedThemes[0].isDark == true)
    }

    @Test func appearanceChange_reappliesConfiguredSlotTheme() async throws {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let dark = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)

        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.preferenceValue,
            darkThemeID: dark.preferenceValue
        )
        let appearance = MockAppearanceMonitor(isDarkMode: false)
        let coordinator = makeCoordinator(service, appearance)
        service.appliedThemes.removeAll()

        appearance.setDarkMode(true)
        try await waitUntil { !service.appliedThemes.isEmpty }

        #expect(service.appliedThemes.count == 1)
        #expect(service.appliedThemes.first?.preferenceValue == dark.preferenceValue)
        #expect(service.appliedThemes.first?.isDark == true)
        #expect(coordinator.isDarkMode == true)
    }

    @Test func appearanceChange_onXcode27OnlyUpdatesTheMenu() async throws {
        let light = XcodeTheme(displayName: "Sunrise", selection: .preset("Sunrise"), fileURL: nil)
        let dark = XcodeTheme(displayName: "Midnight", selection: .preset("Midnight"), fileURL: nil)
        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.preferenceValue,
            darkThemeID: dark.preferenceValue
        )
        service.switchesSlotsWithAppearance = true
        let appearance = MockAppearanceMonitor(isDarkMode: false)
        let coordinator = makeCoordinator(service, appearance)

        appearance.setDarkMode(true)
        try await waitForDebounce()

        // Neither launch nor the flip writes: Xcode 27+ switches slots itself.
        #expect(service.appliedThemes.isEmpty)
        #expect(coordinator.isDarkSlotInUse)
    }

    @Test func setDarkTheme_onXcode27StillWrites() {
        let theme = XcodeTheme(displayName: "Ember", selection: .preset("Ember"), fileURL: nil)
        let service = MockThemeService(availableThemes: [theme])
        service.switchesSlotsWithAppearance = true
        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: true))

        coordinator.setDarkTheme(theme)

        #expect(service.appliedThemes.count == 1)
        #expect(service.appliedThemes.first?.preferenceValue == "Ember")
        #expect(coordinator.darkThemeID == "Ember")
    }

    @Test func launch_appliesConfiguredThemeExactlyOnce() {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(availableThemes: [light], lightThemeID: light.preferenceValue)

        _ = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: false))

        #expect(service.appliedThemes.count == 1)
    }

    @Test func emptySlot_isNeverFilledFromTheOtherSlot() {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        // Light configured, dark never set, system is in dark mode.
        let service = MockThemeService(availableThemes: [light], lightThemeID: light.preferenceValue)

        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: true))

        #expect(service.appliedThemes.isEmpty)
        #expect(coordinator.darkThemeID == nil)
    }

    @Test func rapidAppearanceFlips_produceASingleWrite() async throws {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let dark = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.preferenceValue,
            darkThemeID: dark.preferenceValue
        )
        let appearance = MockAppearanceMonitor(isDarkMode: false)
        // Long enough that the whole burst below lands inside one debounce window.
        let coordinator = makeCoordinator(service, appearance, applyDelay: .milliseconds(50))
        service.appliedThemes.removeAll()

        appearance.setDarkMode(true)
        appearance.setDarkMode(false)
        appearance.setDarkMode(true)
        try await waitUntil { !service.appliedThemes.isEmpty }
        // Longer than the 50 ms window, so a second, late write would show up too.
        try await waitForDebounce()

        #expect(service.appliedThemes.count == 1)
        #expect(service.appliedThemes.first?.isDark == true)
        #expect(coordinator.isDarkMode == true)
    }

    @Test func appearanceChange_updatesTheMenuBeforeItWrites() {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let dark = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dusk.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.preferenceValue,
            darkThemeID: dark.preferenceValue
        )
        let appearance = MockAppearanceMonitor(isDarkMode: false)
        let coordinator = makeCoordinator(service, appearance, applyDelay: .milliseconds(50))
        service.appliedThemes.removeAll()

        appearance.setDarkMode(true)

        #expect(coordinator.isDarkMode == true)
        #expect(coordinator.isDarkSlotInUse)
        #expect(service.appliedThemes.isEmpty)
    }

    @Test func copyDiagnostics_putsThePreferenceValuesOnThePasteboard() throws {
        let service = MockThemeService()
        service.diagnostics = XcodePreferencesDiagnostics(
            lightThemeID: "Light.xccolortheme",
            darkThemeID: "Dusk.xccolortheme",
            activeThemeID: "Dusk.xccolortheme",
            ideAppearance: 0
        )
        // A private pasteboard, so the test never touches the user's clipboard.
        let pasteboard = NSPasteboard(name: .init("XCodeShadeTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("stale", forType: .string)

        let coordinator = makeCoordinator(
            service,
            MockAppearanceMonitor(isDarkMode: false),
            pasteboard: pasteboard
        )
        coordinator.copyDiagnostics()

        #expect(pasteboard.string(forType: .string) == service.diagnostics.formatted)
    }

    @Test func missingThemeFile_isReportedInsteadOfSilence() {
        let service = MockThemeService(availableThemes: [], lightThemeID: "Deleted.xccolortheme")

        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: false))

        #expect(service.appliedThemes.isEmpty)
        #expect(coordinator.isMissing(isDark: false))
        #expect(!coordinator.isMissing(isDark: true))
        // The panel still names what is gone.
    }

    @Test func refresh_publishesWhatThePanelShows() {
        let theme = XcodeTheme(displayName: "Ember", selection: .preset("Ember"), fileURL: nil)
        let service = MockThemeService(availableThemes: [theme], darkThemeID: "Ember")
        service.version = "27.3"
        service.appearance = .dark
        service.hiddenClassicThemes = 3

        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: true))

        #expect(coordinator.xcodeVersion == "27.3")
        #expect(coordinator.xcodeAppearance == .dark)
        #expect(coordinator.hiddenClassicThemeCount == 3)
        #expect(coordinator.theme(isDark: true)?.displayName == "Ember")
        #expect(coordinator.theme(isDark: false) == nil)
        #expect(!coordinator.isMissing(isDark: false))
    }

    @Test func setThemeForBothAppearances_writesBothSlots() {
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dusk.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(availableThemes: [theme])
        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: false))

        coordinator.setThemeForBothAppearances(theme)

        #expect(service.appliedThemes.map(\.isDark) == [false, true])
        #expect(coordinator.lightThemeID == theme.preferenceValue)
        #expect(coordinator.darkThemeID == theme.preferenceValue)
    }

    @Test(arguments: [
        (XcodeAppearance.system, true),
        (.light, false),
        (.dark, true)
    ])
    func pinnedXcode_decidesWhichSlotIsInUse(appearance: XcodeAppearance, isDarkInUse: Bool) {
        let service = MockThemeService()
        service.appearance = appearance

        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: true))

        #expect(coordinator.isDarkSlotInUse == isDarkInUse)
    }

    @Test func pinnedXcode_getsTheThemeOfItsOwnSlot() {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let dark = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.preferenceValue,
            darkThemeID: dark.preferenceValue
        )
        service.appearance = .dark

        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: false))
        coordinator.setLightTheme(light)

        #expect(service.appliedThemes.map(\.isDark) == [true, false])
        #expect(service.appliedThemes.map(\.isInUse) == [true, false])
    }

    @Test func syncWithXcode_picksUpAThemeChosenInXcode() {
        let old = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Old.xccolortheme"), isBuiltIn: false)
        let new = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/New.xccolortheme"), isBuiltIn: false)
        let service = MockThemeService(availableThemes: [old], lightThemeID: old.preferenceValue)
        let coordinator = makeCoordinator(service, MockAppearanceMonitor(isDarkMode: true))

        // Added and chosen in Xcode while the app was running.
        service.availableThemes = [old, new]
        service.lightThemeID = new.preferenceValue
        service.appearance = .dark
        coordinator.syncWithXcode()

        #expect(coordinator.theme(isDark: false) == new)
        #expect(coordinator.xcodeAppearance == .dark)
        #expect(service.appliedThemes.isEmpty)
    }

    @Test func dismissedUpdate_staysHiddenUntilANewerVersion() async throws {
        let suiteName = "XCodeShadeTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        func coordinator(offering version: String) -> ThemeCoordinator {
            let json = #"{"tag_name":"v\#(version)","html_url":"https://github.com/skerjie/XCodeShade/releases"}"#
            let checker = UpdateChecker(currentVersion: "1.0.0", fetch: { Data(json.utf8) })

            return makeCoordinator(
                MockThemeService(),
                MockAppearanceMonitor(isDarkMode: false),
                updateChecker: checker,
                defaults: defaults
            )
        }

        let first = coordinator(offering: "1.1.0")
        try await waitUntil { first.availableUpdate != nil }
        first.dismissUpdate()
        #expect(first.availableUpdate == nil)

        // The next launch: the same version stays hidden, a newer one does not.
        let same = coordinator(offering: "1.1.0")
        try await Task.sleep(for: .milliseconds(100))
        #expect(same.availableUpdate == nil)

        let newer = coordinator(offering: "1.2.0")
        try await waitUntil { newer.availableUpdate != nil }
        #expect(newer.availableUpdate?.version == "1.2.0")
    }
}

struct UpdateCheckerTests {

    private func releaseJSON(tag: String) -> Data {
        Data(#"{"tag_name":"\#(tag)","html_url":"https://github.com/skerjie/XCodeShade/releases/tag/\#(tag)"}"#.utf8)
    }

    @Test func comparesVersionsNumericallyNotAsText() {
        #expect(UpdateChecker.isNewer("v1.10.0", than: "1.9.0"))
        #expect(UpdateChecker.isNewer("2.0", than: "1.9.9"))
        #expect(UpdateChecker.isNewer("1.0.1", than: "1.0"))
        #expect(UpdateChecker.isNewer("1.2.0-beta", than: "1.1.0"))
        #expect(UpdateChecker.isNewer("1.0.0", than: "1.0.0") == false)
        #expect(UpdateChecker.isNewer("v1.0", than: "1.0.0") == false)
        // A pre-release of the version already installed is not an upgrade.
        #expect(UpdateChecker.isNewer("1.0.0-beta", than: "1.0.0") == false)
        #expect(UpdateChecker.isNewer("0.9", than: "1.0") == false)
    }

    @Test func reportsNewerRelease() async {
        let checker = UpdateChecker(currentVersion: "1.0.0", fetch: { self.releaseJSON(tag: "v1.1.0") })

        let update = await checker.latestUpdate()

        #expect(update?.version == "1.1.0")
        #expect(update?.url.absoluteString == "https://github.com/skerjie/XCodeShade/releases/tag/v1.1.0")
    }

    @Test func staysSilentWhenAlreadyOnTheLatestVersion() async {
        let checker = UpdateChecker(currentVersion: "1.1.0", fetch: { self.releaseJSON(tag: "v1.1.0") })

        #expect(await checker.latestUpdate() == nil)
    }

    @Test func staysSilentWhenTheRequestFails() async {
        // A private repository answers 404, which must look exactly like "no update".
        let checker = UpdateChecker(currentVersion: "1.0.0", fetch: { throw URLError(.badServerResponse) })

        #expect(await checker.latestUpdate() == nil)
    }

    @Test(arguments: ["https://example.com/malicious", "ssh://github.com/skerjie/XCodeShade"])
    func rejectsAReleaseUrlThatIsNotAGitHubPage(url: String) async {
        let payload = Data(#"{"tag_name":"v9.9.9","html_url":"\#(url)"}"#.utf8)
        let checker = UpdateChecker(currentVersion: "1.0.0", fetch: { payload })

        #expect(await checker.latestUpdate() == nil)
    }

    @Test func staysSilentOnUnexpectedPayload() async {
        let checker = UpdateChecker(currentVersion: "1.0.0", fetch: { Data("not json".utf8) })

        #expect(await checker.latestUpdate() == nil)
    }
}

@MainActor
struct AppearanceMonitorTests {

    @Test func waitsForGlobalDefaultsToCatchUpWithTheNotification() async throws {
        // The system flipped to dark, but the global domain still reports light twice.
        var readings = 0
        let monitor = AppearanceMonitor(readSystemIsDark: {
            readings += 1
            return readings >= 3
        })

        #expect(monitor.isDarkMode == false)

        monitor.syncAppearance()
        try await waitUntil { monitor.isDarkMode }

        #expect(monitor.isDarkMode == true)
    }

    @Test func stopsPollingWhenTheAppearanceDidNotChange() async throws {
        var readings = 0
        let monitor = AppearanceMonitor(readSystemIsDark: {
            readings += 1
            return false
        })

        monitor.syncAppearance()
        try await Task.sleep(for: .milliseconds(1600))
        let settled = readings

        try await Task.sleep(for: .milliseconds(300))

        #expect(monitor.isDarkMode == false)
        #expect(readings == settled)
    }
}

struct XcodeThemeTests {

    @Test func userCopyOfBuiltInThemeKeepsDistinctIdentity() {
        let builtIn = XcodeTheme(
            fileURL: URL(fileURLWithPath: "/Applications/Xcode.app/Default (Dark).xccolortheme"),
            isBuiltIn: true
        )
        let userCopy = XcodeTheme(
            fileURL: URL(fileURLWithPath: "/Users/me/Default (Dark).xccolortheme"),
            isBuiltIn: false
        )

        #expect(builtIn.preferenceValue == userCopy.preferenceValue)
        #expect(builtIn.id != userCopy.id)
    }
}

struct ThemePaletteTests {

    private func writeTheme(_ plist: [String: Any]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("XCodeShadeTest-\(UUID().uuidString).xccolortheme")
        try PropertyListSerialization
            .data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: url)
        return url
    }

    @Test func readsBackgroundAndSyntaxColors() throws {
        let url = try writeTheme([
            "DVTSourceTextBackground": "0.1 0.2 0.3 1",
            "DVTSourceTextSyntaxColors": [
                "xcode.syntax.keyword": "1 0 0 1",
                "xcode.syntax.identifier.type": "0 1 0 1",
                "xcode.syntax.string": "0 0 1 1",
                "xcode.syntax.comment": "0.5 0.5 0.5 1",
                "xcode.syntax.plain": "0.9 0.9 0.9 1"
            ]
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let palette = try #require(ThemePalette(contentsOf: url))

        #expect(abs(palette.background.redComponent - 0.1) < 0.001)
        #expect(abs(palette.background.blueComponent - 0.3) < 0.001)
        let keyword = try #require(palette.keyword)
        let type = try #require(palette.type)
        let string = try #require(palette.string)
        let plainText = try #require(palette.plainText)
        #expect(abs(keyword.redComponent - 1) < 0.001)
        #expect(abs(type.greenComponent - 1) < 0.001)
        #expect(abs(string.blueComponent - 1) < 0.001)
        #expect(abs(plainText.redComponent - 0.9) < 0.001)
        #expect(palette.comment != nil)
    }

    @Test func keepsMissingRolesAsNil() throws {
        let url = try writeTheme([
            "DVTSourceTextBackground": "0 0 0 1",
            "DVTSourceTextSyntaxColors": ["xcode.syntax.keyword": "1 1 1 1"]
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let palette = try #require(ThemePalette(contentsOf: url))

        #expect(palette.keyword != nil)
        #expect(palette.type == nil)
        #expect(palette.plainText == nil)
    }

    @Test func rejectsFileWithoutUsableColors() throws {
        let url = try writeTheme(["DVTFontAndColorVersion": 1])
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(ThemePalette(contentsOf: url) == nil)
    }

    @Test func rejectsMissingFile() {
        let url = URL(fileURLWithPath: "/tmp/does-not-exist-\(UUID().uuidString).xccolortheme")

        #expect(ThemePalette(contentsOf: url) == nil)
    }

    private func writeWorkspaceTheme(_ recipe: [String: Any]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("XCodeShadeTest-\(UUID().uuidString).xcworkspacecolortheme")
        try JSONSerialization
            .data(withJSONObject: ["fileVersion": 1, "recipe": recipe])
            .write(to: url)

        return url
    }

    private func oklch(_ lightness: Double, _ chroma: Double, _ hue: Double) -> [String: Any] {
        [
            "lightness": ["exact": lightness],
            "chroma": ["exact": chroma],
            "hue": ["radians": hue],
            "gamut": "P3",
            "opacity": 1
        ]
    }

    @Test func readsAnXcode26ThemeFromOKLCH() throws {
        // Reference OKLCH values of sRGB white, red and green.
        let url = try writeWorkspaceTheme([
            "background": ["customColor": oklch(1.0, 0.0, 0.0)],
            "palette": [
                "colorOverrides": [
                    "comment": ["color": oklch(0.866_44, 0.294_83, 2.487_00)],
                    "keyword": ["color": oklch(0.627_96, 0.257_68, 0.510_22)],
                    "plainText": ["color": oklch(0.5, 0.0, 0.0)]
                ]
            ]
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let palette = try #require(ThemePalette(contentsOf: url))
        let background = try #require(palette.background.usingColorSpace(.extendedSRGB))
        let keyword = try #require(palette.keyword?.usingColorSpace(.extendedSRGB))
        let comment = try #require(palette.comment?.usingColorSpace(.extendedSRGB))

        #expect(abs(background.redComponent - 1) < 0.001)
        #expect(abs(background.blueComponent - 1) < 0.001)
        // Only roles the file overrides are read; the rest stay nil.
        #expect(palette.type == nil)
        #expect(palette.string == nil)
        #expect(abs(keyword.redComponent - 1) < 0.001)
        #expect(abs(keyword.greenComponent) < 0.001)
        #expect(abs(comment.greenComponent - 1) < 0.001)
        #expect(abs(comment.redComponent) < 0.001)
    }

    @Test func rejectsAnXcode26ThemeWithoutCustomBackgroundOrOverrides() throws {
        let noBackground = try writeWorkspaceTheme([
            "palette": ["colorOverrides": ["keyword": ["color": oklch(0.6, 0.2, 0.5)]]]
        ])
        let noOverrides = try writeWorkspaceTheme(["background": ["customColor": oklch(0.2, 0.0, 0.0)]])
        defer {
            try? FileManager.default.removeItem(at: noBackground)
            try? FileManager.default.removeItem(at: noOverrides)
        }

        #expect(ThemePalette(contentsOf: noBackground) == nil)
        #expect(ThemePalette(contentsOf: noOverrides) == nil)
    }
}

struct XcodePreferencesDiagnosticsTests {

    @Test func formatsEveryKeyIncludingMissingOnes() {
        let diagnostics = XcodePreferencesDiagnostics(
            lightThemeID: "Light.xccolortheme",
            darkThemeID: nil,
            activeThemeID: "Light.xccolortheme",
            ideAppearance: 2
        )

        #expect(diagnostics.formatted == "Xcode=nil, "
            + "XCFontAndColorCurrentTheme=Light.xccolortheme, "
            + "XCFontAndColorCurrentDarkTheme=nil, "
            + "DVTFontAndColorCurrentTheme=Light.xccolortheme, "
            + "IDEAppearance=2, "
            + "DVTWorkspaceThemeSettings=nil")
    }
}

struct ThemeServiceTests {

    /// A service that sees only what the test puts on disk: no `xcode-select`, no real
    /// Xcode, and no themes from the developer running the suite.
    private func makeDiscoveryService(root: URL, xcodes: [String], userThemes: String = "UserThemes") -> ThemeService {
        ThemeService(
            preferences: MockPreferencesStore(),
            isXcodeRunning: { false },
            readDeveloperDirectory: { nil },
            installedXcodes: { xcodes.map { root.appendingPathComponent($0) } },
            userThemeDirectory: root.appendingPathComponent(userThemes)
        )
    }

    private func makeThemeFiles(in directory: URL, named names: [String]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in names {
            try Data().write(to: directory.appendingPathComponent(name))
        }
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("XCodeShadeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A fake Xcode without a version has no Info.plist, which keeps the service classic.
    private func makeFakeXcode(at app: URL, themes: [String], version: String? = nil) throws {
        try makeThemeFiles(
            in: app
                .appendingPathComponent("Contents/SharedFrameworks/DVTUserInterfaceKit.framework")
                .appendingPathComponent("Versions/A/Resources/FontAndColorThemes"),
            named: themes
        )
        guard let version else { return }

        let infoPlist = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": version],
            format: .xml,
            options: 0
        )
        try infoPlist.write(to: app.appendingPathComponent("Contents/Info.plist"))
    }

    /// A service whose `xcode-select` points at a fake Xcode of the given version.
    private func makeService(
        activeXcodeVersion version: String,
        root: URL,
        store: MockPreferencesStore = MockPreferencesStore()
    ) throws -> ThemeService {
        let app = root.appendingPathComponent("Xcode.app")
        try makeFakeXcode(at: app, themes: ["Nord.xccolortheme"], version: version)

        return ThemeService(
            preferences: store,
            isXcodeRunning: { true },
            readDeveloperDirectory: { app.appendingPathComponent("Contents/Developer").path },
            installedXcodes: { [] },
            userThemeDirectory: root.appendingPathComponent("UserThemes")
        )
    }

    /// No Xcode version can be found, so the service uses the classic keys.
    private func makeClassicService(_ store: MockPreferencesStore, isXcodeRunning: Bool) -> ThemeService {
        ThemeService(
            preferences: store,
            isXcodeRunning: { isXcodeRunning },
            readDeveloperDirectory: { nil },
            installedXcodes: { [] },
            userThemeDirectory: URL(fileURLWithPath: "/nonexistent-XCodeShadeTests")
        )
    }

    @Test func readThemeID_returnsNilForUnsetSlot() {
        let store = MockPreferencesStore(values: [
            "DVTFontAndColorCurrentTheme": "Active.xccolortheme",
            "XCFontAndColorCurrentTheme": "Light.xccolortheme"
        ])
        let service = makeClassicService(store, isXcodeRunning: false)

        #expect(service.readThemeID(isDark: false) == "Light.xccolortheme")
        #expect(service.readThemeID(isDark: true) == nil)
    }

    @Test func applyTheme_writesSlotAndActiveKeys() {
        let store = MockPreferencesStore(values: ["IDEAppearance": 0])
        let service = makeClassicService(store, isXcodeRunning: true)
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Solarized.xccolortheme"), isBuiltIn: false)

        service.applyTheme(theme, isDark: true, isInUse: true)

        #expect(store.string(forKey: "XCFontAndColorCurrentDarkTheme") == theme.preferenceValue)
        #expect(store.string(forKey: "DVTFontAndColorCurrentTheme") == theme.preferenceValue)
        #expect(store.integerWriteHistory == [1, 0])
        #expect(store.synchronizeCallCount >= 2)
    }

    @Test func applyTheme_toTheOtherSlotKeepsTheActiveTheme() {
        let store = MockPreferencesStore(values: ["DVTFontAndColorCurrentTheme": "Dusk.xccolortheme"])
        let service = makeClassicService(store, isXcodeRunning: false)
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Fresh.xccolortheme"), isBuiltIn: false)

        service.applyTheme(theme, isDark: false, isInUse: false)

        #expect(store.string(forKey: "XCFontAndColorCurrentTheme") == "Fresh.xccolortheme")
        #expect(store.string(forKey: "DVTFontAndColorCurrentTheme") == "Dusk.xccolortheme")
    }

    @Test func applyTheme_restoresPinnedIDEAppearance() {
        // 2 == Xcode pinned to Dark by the user; the reload nudge must not erase it.
        let store = MockPreferencesStore(values: ["IDEAppearance": 2])
        let service = makeClassicService(store, isXcodeRunning: true)
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Solarized.xccolortheme"), isBuiltIn: false)

        service.applyTheme(theme, isDark: true, isInUse: true)

        #expect(store.integer(forKey: "IDEAppearance") == 2)
        #expect(store.integerWriteHistory == [0, 2])
    }

    @Test func applyTheme_skipsReloadWhenXcodeIsNotRunning() {
        let store = MockPreferencesStore(values: ["IDEAppearance": 0])
        let service = makeClassicService(store, isXcodeRunning: false)
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Solarized.xccolortheme"), isBuiltIn: false)

        service.applyTheme(theme, isDark: false, isInUse: true)

        #expect(store.string(forKey: "XCFontAndColorCurrentTheme") == theme.preferenceValue)
        #expect(store.integerWriteHistory.isEmpty)
    }

    @Test func discoverThemes_looksUpTheDeveloperDirectoryOnceWithinTheTTL() {
        var lookups = 0
        let service = ThemeService(
            preferences: MockPreferencesStore(),
            isXcodeRunning: { false },
            readDeveloperDirectory: {
                lookups += 1
                return "/Nowhere/Xcode.app/Contents/Developer"
            },
            installedXcodes: { [] }
        )

        _ = service.discoverThemes()
        _ = service.discoverThemes()

        #expect(lookups == 1)
    }

    @Test func discoverThemes_looksUpAgainOnceTheCacheHasExpired() {
        var lookups = 0
        // A zero TTL expires immediately, standing in for `xcode-select -s` between scans.
        let service = ThemeService(
            preferences: MockPreferencesStore(),
            isXcodeRunning: { false },
            readDeveloperDirectory: {
                lookups += 1
                return "/Nowhere/Xcode.app/Contents/Developer"
            },
            developerDirectoryTTL: 0,
            installedXcodes: { [] }
        )

        _ = service.discoverThemes()
        let lookupsAfterFirstScan = lookups
        _ = service.discoverThemes()

        #expect(lookups > lookupsAfterFirstScan)
    }

    @Test func discoverThemes_findsAnXcodeOutsideApplications() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeFakeXcode(at: root.appendingPathComponent("Xcodes/Xcode-16.app"), themes: ["Nord.xccolortheme"])

        let service = makeDiscoveryService(root: root, xcodes: ["Xcodes/Xcode-16.app"])

        #expect(service.discoverThemes().contains { $0.isBuiltIn && $0.displayName == "Nord" })
    }

    @Test func discoverThemes_keepsOneRowPerBuiltInThemeNameAcrossXcodes() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        // Both versions ship "Default (Dark)"; only the newer one ships "Nord".
        try makeFakeXcode(at: root.appendingPathComponent("Xcode.app"), themes: ["Default (Dark).xccolortheme"])
        try makeFakeXcode(
            at: root.appendingPathComponent("Xcode-beta.app"),
            themes: ["Default (Dark).xccolortheme", "Nord.xccolortheme"]
        )

        let service = makeDiscoveryService(root: root, xcodes: ["Xcode.app", "Xcode-beta.app"])
        let builtIns = service.discoverThemes().filter(\.isBuiltIn)

        #expect(builtIns.filter { $0.displayName == "Default (Dark)" }.count == 1)
        #expect(builtIns.filter { $0.displayName == "Nord" }.count == 1)
        // Duplicate ids would collide in the menu's ForEach.
        #expect(Set(builtIns.map(\.id)).count == builtIns.count)
    }

    @Test func discoverThemes_sortsBuiltInsFirstThenByNameIgnoringCase() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeFakeXcode(
            at: root.appendingPathComponent("Xcode.app"),
            themes: ["zebra.xccolortheme", "Basic.xccolortheme"]
        )
        try makeThemeFiles(
            in: root.appendingPathComponent("UserThemes"),
            named: ["Nord.xccolortheme", "aurora.xccolortheme"]
        )

        let names = makeDiscoveryService(root: root, xcodes: ["Xcode.app"])
            .discoverThemes()
            .map(\.displayName)

        #expect(names == ["Basic", "zebra", "aurora", "Nord"])
    }

    @Test func discoverThemes_keepsAUserCopyOfABuiltInThemeAsItsOwnRow() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        // The usual way to customise a theme: duplicate it, keeping the file name.
        try makeFakeXcode(at: root.appendingPathComponent("Xcode.app"), themes: ["Dusk.xccolortheme"])
        try makeThemeFiles(in: root.appendingPathComponent("UserThemes"), named: ["Dusk.xccolortheme"])

        let themes = makeDiscoveryService(root: root, xcodes: ["Xcode.app"]).discoverThemes()

        #expect(themes.count == 2)
        #expect(themes.filter(\.isBuiltIn).count == 1)
        #expect(Set(themes.map(\.id)).count == 2)
    }

    @Test func discoverThemes_ignoresFilesThatAreNotThemes() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeFakeXcode(
            at: root.appendingPathComponent("Xcode.app"),
            themes: [
                "Basic.xccolortheme",
                "Legacy.DVTCOLORTHEME",   // older extension, and case must not matter
                "README.md",
                ".hidden.xccolortheme"
            ]
        )

        let names = makeDiscoveryService(root: root, xcodes: ["Xcode.app"])
            .discoverThemes()
            .map(\.displayName)

        #expect(names == ["Basic", "Legacy"])
    }

    @Test func discoverThemes_returnsNothingWhenTheDirectoriesAreMissing() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let service = makeDiscoveryService(root: root, xcodes: ["Nowhere.app"])

        #expect(service.discoverThemes().isEmpty)
    }

    @Test func discoverWorkspaceThemes_listsPresetsThenCustomThemes() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeThemeFiles(
            in: root.appendingPathComponent("UserThemes"),
            named: ["skrj Light.xcworkspacecolortheme", "aurora.xcworkspacecolortheme", "Classic.xccolortheme"]
        )

        let themes = makeDiscoveryService(root: root, xcodes: []).discoverWorkspaceThemes()

        #expect(themes.map(\.displayName) == ThemeService.workspacePresets + ["aurora", "skrj Light"])
        let custom = try #require(themes.last)
        #expect(custom.preferenceValue == WorkspaceThemeSelection.recipeID(forThemeNamed: "skrj Light").uuidString)
        #expect(!custom.isBuiltIn)
        #expect(custom.fileURL?.lastPathComponent == "skrj Light.xcworkspacecolortheme")
    }

    @Test func discoverThemes_cachesAFailedLookupToo() {
        var lookups = 0
        let service = ThemeService(
            preferences: MockPreferencesStore(),
            isXcodeRunning: { false },
            readDeveloperDirectory: {
                lookups += 1
                return nil
            },
            installedXcodes: { [] }
        )

        _ = service.discoverThemes()
        _ = service.discoverThemes()

        #expect(lookups == 1)
    }

    @Test func discoverThemes_listsXcode27ThemesWhenTheActiveXcodeUsesThem() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeThemeFiles(
            in: root.appendingPathComponent("UserThemes"),
            named: ["skrj Light.xcworkspacecolortheme", "Classic.xccolortheme"]
        )

        let names = try makeService(activeXcodeVersion: "27.3", root: root).discoverThemes().map(\.displayName)

        #expect(names == ThemeService.workspacePresets + ["skrj Light"])
    }

    @Test(arguments: ["16.4", "26.0", "26.4"])
    func discoverThemes_staysClassicBeforeXcode27(version: String) throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try makeThemeFiles(
            in: root.appendingPathComponent("UserThemes"),
            named: ["skrj Light.xcworkspacecolortheme", "Classic.xccolortheme"]
        )

        let names = try makeService(activeXcodeVersion: version, root: root).discoverThemes().map(\.displayName)

        #expect(names == ["Nord", "Classic"])
    }

    @Test func usesWorkspaceThemes_fallsBackToTheNewestInstalledXcode() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("Xcode-16.app")
        let new = root.appendingPathComponent("Xcode-27.app")
        try makeFakeXcode(at: old, themes: [], version: "16.4")
        try makeFakeXcode(at: new, themes: [], version: "27.3")
        // `xcode-select` pointing at the Command Line Tools has no Xcode version to read.
        func service(installed: [URL]) -> ThemeService {
            ThemeService(
                preferences: MockPreferencesStore(),
                isXcodeRunning: { false },
                readDeveloperDirectory: { "/Library/Developer/CommandLineTools" },
                installedXcodes: { installed }
            )
        }

        #expect(service(installed: [old, new]).usesWorkspaceThemes())
        #expect(!service(installed: [old]).usesWorkspaceThemes())
        #expect(!service(installed: []).usesWorkspaceThemes())
    }

    @Test func applyTheme_onXcode27WritesOnlyTheWorkspaceSettings() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = MockPreferencesStore(values: ["IDEAppearance": 0])
        let service = try makeService(activeXcodeVersion: "27.3", root: root, store: store)
        let theme = XcodeTheme(displayName: "Ember", selection: .preset("Ember"), fileURL: nil)

        service.applyTheme(theme, isDark: true, isInUse: true)

        #expect(service.readThemeID(isDark: true) == "Ember")
        #expect(service.readThemeID(isDark: false) == nil)
        #expect(store.string(forKey: "XCFontAndColorCurrentDarkTheme") == nil)
        #expect(store.string(forKey: "DVTFontAndColorCurrentTheme") == nil)
        #expect(store.integerWriteHistory.isEmpty)
    }

    @Test func discoverWorkspaceThemes_addsAPresetASlotUsesButTheListLacks() throws {
        let settings = try JSONSerialization.data(withJSONObject: ["dark": ["preset": ["_0": "Aurora"]]])
        let store = MockPreferencesStore(values: ["DVTWorkspaceThemeSettings": settings])

        let themes = makeClassicService(store, isXcodeRunning: false).discoverWorkspaceThemes()

        #expect(themes.map(\.displayName) == ThemeService.workspacePresets + ["Aurora"])
        #expect(themes.filter(\.isBuiltIn).count == themes.count)
    }

    @Test func diagnosticsSnapshot_reportsTheXcodeVersionAndWorkspaceSettings() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = #"{"dark":{"preset":{"_0":"Ember"}}}"#
        let store = MockPreferencesStore(values: ["DVTWorkspaceThemeSettings": Data(settings.utf8)])

        let formatted = try makeService(activeXcodeVersion: "27.3", root: root, store: store)
            .diagnosticsSnapshot()
            .formatted

        #expect(formatted.contains("Xcode=27.3"))
        #expect(formatted.contains("DVTWorkspaceThemeSettings=\(settings)"))
    }
}

// MARK: - LocalizationTests
struct LocalizationTests {

    /// A wrong table, bundle or placeholder shows up as the key or as a raw format.
    @Test func catalogStrings_resolveWithTheirArguments() {
        let english = Locale(identifier: "en")
        func text(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = english

            return String(localized: resource)
        }

        #expect(text(.refresh) == "Refresh")
        #expect(text(.missingTitle(name: "Dusk")) == "“Dusk” is missing")
        #expect(text(.importTitle(count: 1)) == "1 theme needs importing")
        #expect(text(.importTitle(count: 12)) == "12 themes need importing")
        #expect(text(.themeCountFromXcode(count: 1, version: "27.3")) == "1 theme from Xcode 27.3")
        #expect(text(.themeCountFromXcode(count: 41, version: "16.4")) == "41 themes from Xcode 16.4")
    }
}

// MARK: - WorkspaceThemeTests
struct WorkspaceThemeTests {

    private static let settingsKey = "DVTWorkspaceThemeSettings"

    /// Ids Xcode 27.3 wrote for custom themes on a real machine.
    @Test(arguments: [
        ("skrj Light", "B0B05CDA-B79F-5FD4-9478-95DF3DDD01D9"),
        ("skrj Dark", "CDAD726B-CABF-52F3-84B4-240CD5089D34")
    ])
    func recipeIDMatchesTheOneXcodeWrites(name: String, expected: String) {
        let id = WorkspaceThemeSelection.recipeID(forThemeNamed: name)

        #expect(id.uuidString == expected)
    }

    @Test func readWorkspaceSelectionDecodesPresetsAndSavedRecipes() throws {
        let store = MockPreferencesStore(values: [
            Self.settingsKey: try settingsData([
                "light": ["savedRecipe": ["_0": "B0B05CDA-B79F-5FD4-9478-95DF3DDD01D9"]],
                "dark": ["preset": ["_0": "Sunrise"]]
            ])
        ])
        let service = ThemeService(preferences: store, isXcodeRunning: { false })

        let light = service.readWorkspaceSelection(isDark: false)
        let dark = service.readWorkspaceSelection(isDark: true)

        let expectedID = try #require(UUID(uuidString: "B0B05CDA-B79F-5FD4-9478-95DF3DDD01D9"))
        #expect(light == .savedRecipe(expectedID))
        #expect(dark == .preset("Sunrise"))
    }

    @Test func readWorkspaceSelectionIsNilForUnknownCasesAndMissingSettings() throws {
        let store = MockPreferencesStore(values: [
            Self.settingsKey: try settingsData(["dark": ["classicTheme": ["_0": "Dusk.xccolortheme"]]])
        ])
        let service = ThemeService(preferences: store, isXcodeRunning: { false })
        let empty = ThemeService(preferences: MockPreferencesStore(), isXcodeRunning: { false })

        #expect(service.readWorkspaceSelection(isDark: true) == nil)
        #expect(service.readWorkspaceSelection(isDark: false) == nil)
        #expect(empty.readWorkspaceSelection(isDark: true) == nil)
    }

    @Test func applyWorkspaceThemeKeepsTheOtherSlotAndUnknownKeys() throws {
        let store = MockPreferencesStore(values: [
            Self.settingsKey: try settingsData([
                "light": ["classicTheme": ["_0": "Dusk.xccolortheme"]],
                "dark": ["preset": ["_0": "Ember"]],
                "futureKey": true
            ])
        ])
        let service = ThemeService(preferences: store, isXcodeRunning: { true })
        let theme = XcodeTheme(displayName: "Sunrise", selection: .preset("Sunrise"), fileURL: nil)

        service.applyWorkspaceTheme(theme, isDark: true)

        let settings = try decodedSettings(store)
        #expect(service.readWorkspaceSelection(isDark: true) == .preset("Sunrise"))
        #expect((settings["light"] as? [String: Any])?["classicTheme"] != nil)
        #expect(settings["futureKey"] as? Bool == true)
    }

    @Test func applyWorkspaceThemeLeavesUnreadableSettingsAlone() {
        let unreadable = Data("not json".utf8)
        let store = MockPreferencesStore(values: [Self.settingsKey: unreadable])
        let service = ThemeService(preferences: store, isXcodeRunning: { true })
        let theme = XcodeTheme(displayName: "Sunrise", selection: .preset("Sunrise"), fileURL: nil)

        service.applyWorkspaceTheme(theme, isDark: true)

        #expect(store.data(forKey: Self.settingsKey) == unreadable)
    }

    @Test func applyWorkspaceThemeCreatesTheSettingsAndLeavesClassicKeysAlone() throws {
        let store = MockPreferencesStore(values: ["IDEAppearance": 0])
        let service = ThemeService(preferences: store, isXcodeRunning: { true })
        let id = WorkspaceThemeSelection.recipeID(forThemeNamed: "skrj Light")
        let theme = XcodeTheme(displayName: "skrj Light", selection: .savedRecipe(id), fileURL: nil)

        service.applyWorkspaceTheme(theme, isDark: false)

        #expect(service.readWorkspaceSelection(isDark: false) == .savedRecipe(id))
        #expect(store.string(forKey: "XCFontAndColorCurrentTheme") == nil)
        #expect(store.string(forKey: "DVTFontAndColorCurrentTheme") == nil)
        // Xcode 27+ applies the key live; the classic reload nudge must not run.
        #expect(store.integerWriteHistory.isEmpty)
        #expect(store.synchronizeCallCount == 1)
    }

    private func settingsData(_ settings: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: settings)
    }

    private func decodedSettings(_ store: MockPreferencesStore) throws -> [String: Any] {
        let data = try #require(store.data(forKey: Self.settingsKey))

        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}

private final class MockAppearanceMonitor: AppearanceMonitoring {

    private let subject: CurrentValueSubject<Bool, Never>

    init(isDarkMode: Bool) {
        self.subject = CurrentValueSubject(isDarkMode)
    }

    var isDarkMode: Bool { subject.value }

    var isDarkModePublisher: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    func setDarkMode(_ value: Bool) {
        subject.send(value)
    }
}

private final class MockThemeService: ThemeServicing {

    var switchesSlotsWithAppearance = false
    var availableThemes: [XcodeTheme]
    var lightThemeID: String?
    var darkThemeID: String?
    var diagnostics = XcodePreferencesDiagnostics(
        lightThemeID: nil,
        darkThemeID: nil,
        activeThemeID: nil,
        ideAppearance: nil
    )

    struct AppliedTheme {
        let preferenceValue: String
        let isDark: Bool
        let isInUse: Bool
    }

    var appliedThemes: [AppliedTheme] = []

    init(
        availableThemes: [XcodeTheme] = [],
        lightThemeID: String? = nil,
        darkThemeID: String? = nil
    ) {
        self.availableThemes = availableThemes
        self.lightThemeID = lightThemeID
        self.darkThemeID = darkThemeID
    }

    func discoverThemes() -> [XcodeTheme] {
        availableThemes
    }

    func readThemeID(isDark: Bool) -> String? {
        isDark ? darkThemeID : lightThemeID
    }

    func applyTheme(_ theme: XcodeTheme, isDark: Bool, isInUse: Bool) {
        appliedThemes.append(AppliedTheme(preferenceValue: theme.preferenceValue, isDark: isDark, isInUse: isInUse))
    }

    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics {
        diagnostics
    }

    var version: String?
    var appearance = XcodeAppearance.system
    var hiddenClassicThemes = 0

    func xcodeVersion() -> String? {
        version
    }

    func xcodeAppearance() -> XcodeAppearance {
        appearance
    }

    func hiddenClassicThemeCount() -> Int {
        hiddenClassicThemes
    }
}

private final class MockPreferencesStore: XcodePreferencesStoring {

    private var values: [String: Any]
    private(set) var synchronizeCallCount = 0
    private(set) var integerWriteHistory: [Int] = []

    init(values: [String: Any] = [:]) {
        self.values = values
    }

    func string(forKey key: String) -> String? {
        values[key] as? String
    }

    func integer(forKey key: String) -> Int? {
        if let value = values[key] as? Int {
            return value
        }

        if let number = values[key] as? NSNumber {
            return number.intValue
        }

        if let string = values[key] as? String {
            return Int(string)
        }

        return nil
    }

    func data(forKey key: String) -> Data? {
        values[key] as? Data
    }

    func setString(_ value: String, forKey key: String) {
        values[key] = value
    }

    func setData(_ value: Data, forKey key: String) {
        values[key] = value
    }

    func setInteger(_ value: Int, forKey key: String) {
        values[key] = value
        integerWriteHistory.append(value)
    }

    @discardableResult
    func synchronize() -> Bool {
        synchronizeCallCount += 1
        return true
    }
}
