import AppKit
import Combine

@MainActor
protocol AppearanceMonitoring: AnyObject {
    var isDarkMode: Bool { get }
    var isDarkModePublisher: AnyPublisher<Bool, Never> { get }
}

/// Monitors macOS system appearance and publishes dark mode state.
/// Uses DistributedNotificationCenter to observe real-time appearance changes.
@MainActor
final class AppearanceMonitor: ObservableObject, AppearanceMonitoring {

    /// `AppleInterfaceStyle` can still hold the old value when the notification arrives,
    /// so the new state is polled for instead of guessed at with a fixed delay.
    private static let pollInterval: TimeInterval = 0.05
    private static let maxPollAttempts = 20

    @Published private(set) var isDarkMode: Bool
    var isDarkModePublisher: AnyPublisher<Bool, Never> { $isDarkMode.eraseToAnyPublisher() }

    private let readSystemIsDark: () -> Bool
    /// `nonisolated(unsafe)` so `deinit`, which is not main-actor isolated, can unregister
    /// it. Written once in `init` and read once in `deinit`, never concurrently.
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    init(readSystemIsDark: @escaping () -> Bool = AppearanceMonitor.systemIsDark) {
        self.readSystemIsDark = readSystemIsDark
        self.isDarkMode = readSystemIsDark()

        observer = DistributedNotificationCenter.default().addObserver(
            forName: .init("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // The observer was registered on the main queue, so this really is the main actor.
            MainActor.assumeIsolated { self?.syncAppearance() }
        }
    }

    deinit {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    // MARK: - Detection

    /// Publishes the system appearance as soon as the global defaults agree that it changed.
    ///
    /// Driven by the appearance notification; exposed so tests can run the poll directly.
    func syncAppearance() {
        poll(attemptsLeft: Self.maxPollAttempts)
    }

    private func poll(attemptsLeft: Int) {
        let current = readSystemIsDark()

        // Publish on the first reading that differs, or give up and trust the last one.
        guard current == isDarkMode, attemptsLeft > 0 else {
            isDarkMode = current
            return
        }

        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.pollInterval))
            self?.poll(attemptsLeft: attemptsLeft - 1)
        }
    }

    /// Reads the global domain directly, bypassing any value NSUserDefaults already cached.
    ///
    /// `nonisolated` because it touches no state of this class, only the global defaults.
    nonisolated static func systemIsDark() -> Bool {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let style = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication)
        return (style as? String) == "Dark"
    }
}
