import Combine
import Foundation
import Sparkle
import os

// MARK: - AppUpdating
@MainActor
protocol AppUpdating {
    /// The newer version on offer, nil when there is none or the user skipped it.
    var availableVersionPublisher: AnyPublisher<String?, Never> { get }
    /// Looks for a newer version without showing anything.
    func checkSilently()
    /// Opens Sparkle's window, which reports the result and installs the update.
    func checkForUpdates()
}

// MARK: - AppUpdater
/// Sparkle behind the panel's own update row.
///
/// Sparkle's scheduled checks are off in Info.plist: they would open a window on their own,
/// while a menu bar app should wait until the user opens the panel.
@MainActor
final class AppUpdater: NSObject, AppUpdating {

    private let availableVersion = CurrentValueSubject<String?, Never>(nil)
    private let logger = Logger(subsystem: "dev.andy.XCodeShade", category: "AppUpdater")
    /// Set right after `super.init`, because it needs `self` as the delegate.
    private var updater: SPUUpdater?

    var availableVersionPublisher: AnyPublisher<String?, Never> {
        availableVersion.eraseToAnyPublisher()
    }

    override init() {
        super.init()

        let updater = SPUUpdater(
            hostBundle: .main,
            applicationBundle: .main,
            userDriver: SPUStandardUserDriver(hostBundle: .main, delegate: nil),
            delegate: self
        )
        do {
            try updater.start()
            self.updater = updater
        } catch {
            logger.error("Updater did not start: \(error.localizedDescription, privacy: .public)")
        }
    }

    func checkSilently() {
        updater?.checkForUpdateInformation()
    }

    func checkForUpdates() {
        updater?.checkForUpdates()
    }
}

// MARK: - SPUUpdaterDelegate
extension AppUpdater: SPUUpdaterDelegate {

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        availableVersion.send(item.displayVersionString)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        availableVersion.send(nil)
    }

    func updater(
        _ updater: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate updateItem: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if choice == .skip {
            availableVersion.send(nil)
        }
    }

    /// A failed check, such as one without a network, is an ordinary state and keeps the last result.
    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        logger.debug("Update check ended: \(error.localizedDescription, privacy: .public)")
    }
}
