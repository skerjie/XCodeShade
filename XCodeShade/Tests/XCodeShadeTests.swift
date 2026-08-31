import Combine
import Foundation
import Testing
@testable import XCodeShade

@MainActor
struct ThemeCoordinatorTests {

    @Test func selectTheme_appliesToCurrentAppearanceSlot() {
        let service = MockThemeService()
        let appearance = MockAppearanceMonitor(isDarkMode: true)
        let coordinator = ThemeCoordinator(themeService: service, appearanceMonitor: appearance)
        service.appliedThemes.removeAll()

        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)
        coordinator.selectTheme(theme)

        #expect(service.appliedThemes.count == 1)
        #expect(service.appliedThemes[0].themeID == theme.id)
        #expect(service.appliedThemes[0].isDark == true)
    }

    @Test func appearanceChange_reappliesConfiguredSlotTheme() async {
        let light = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Light.xccolortheme"), isBuiltIn: false)
        let dark = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Dark.xccolortheme"), isBuiltIn: false)

        let service = MockThemeService(
            availableThemes: [light, dark],
            lightThemeID: light.id,
            darkThemeID: dark.id
        )
        let appearance = MockAppearanceMonitor(isDarkMode: false)
        let coordinator = ThemeCoordinator(themeService: service, appearanceMonitor: appearance)
        service.appliedThemes.removeAll()

        appearance.setDarkMode(true)
        await Task.yield()

        #expect(service.appliedThemes.count == 1)
        if let first = service.appliedThemes.first {
            #expect(first.themeID == dark.id)
            #expect(first.isDark == true)
        }
        _ = coordinator
    }
}

struct ThemeServiceTests {

    @Test func readThemeID_fallsBackToActiveTheme() {
        let store = MockPreferencesStore(values: [
            "DVTFontAndColorCurrentTheme": "Fallback.xccolortheme"
        ])
        let service = ThemeService(preferences: store, isXcodeRunning: { false })

        let lightID = service.readThemeID(isDark: false)
        let darkID = service.readThemeID(isDark: true)

        #expect(lightID == "Fallback.xccolortheme")
        #expect(darkID == "Fallback.xccolortheme")
    }

    @Test func applyTheme_writesSlotActiveAndReloadKeys() {
        let store = MockPreferencesStore(values: ["IDEAppearance": 0])
        let service = ThemeService(preferences: store, isXcodeRunning: { true })
        let theme = XcodeTheme(fileURL: URL(fileURLWithPath: "/tmp/Solarized.xccolortheme"), isBuiltIn: false)

        service.applyTheme(theme, isDark: true)

        #expect(store.string(forKey: "XCFontAndColorCurrentDarkTheme") == theme.id)
        #expect(store.string(forKey: "DVTFontAndColorCurrentTheme") == theme.id)
        #expect(store.integer(forKey: "IDEAppearance") == 0)
        #expect(store.integerWriteHistory.contains(1))
        #expect(store.integerWriteHistory.contains(0))
        #expect(store.synchronizeCallCount >= 2)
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
        let themeID: String
        let isDark: Bool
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

    func applyTheme(_ theme: XcodeTheme, isDark: Bool) {
        appliedThemes.append(AppliedTheme(themeID: theme.id, isDark: isDark))
    }

    func diagnosticsSnapshot() -> XcodePreferencesDiagnostics {
        diagnostics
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

    func setString(_ value: String, forKey key: String) {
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
