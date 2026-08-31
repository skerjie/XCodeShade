import AppKit
import Combine

protocol AppearanceMonitoring: AnyObject {
    var isDarkMode: Bool { get }
    var isDarkModePublisher: AnyPublisher<Bool, Never> { get }
}

/// Monitors macOS system appearance and publishes dark mode state.
/// Uses DistributedNotificationCenter to observe real-time appearance changes.
final class AppearanceMonitor: ObservableObject, AppearanceMonitoring {

    @Published private(set) var isDarkMode: Bool
    var isDarkModePublisher: AnyPublisher<Bool, Never> { $isDarkMode.eraseToAnyPublisher() }

    private var observer: NSObjectProtocol?

    init() {
        self.isDarkMode = Self.currentSystemIsDark()

        observer = DistributedNotificationCenter.default().addObserver(
            forName: .init("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Global defaults can lag behind this notification by a short moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self?.isDarkMode = Self.currentSystemIsDark()
            }
        }
    }

    deinit {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    // MARK: - Detection

    private static func currentSystemIsDark() -> Bool {
        let globalDomain = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)
        return (globalDomain?["AppleInterfaceStyle"] as? String) == "Dark"
    }
}
