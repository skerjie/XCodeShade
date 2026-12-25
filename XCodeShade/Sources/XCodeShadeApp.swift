import SwiftUI

@main
struct XCodeShadeApp: App {

    @StateObject private var coordinator = ThemeCoordinator()

    var body: some Scene {
        MenuBarExtra {
            ThemePanelView(coordinator: coordinator)
        } label: {
            // The label is drawn at launch, before the panel ever opens.
            Image(coordinator.availableUpdate == nil ? "MenuBarIcon" : "MenuBarIconUpdate")
                .accessibilityLabel(coordinator.availableUpdate == nil ? "XCodeShade" : "XCodeShade, update available")
                .onAppear { WelcomeWindow.showIfNeeded(coordinator: coordinator) }
        }
        .menuBarExtraStyle(.window)
    }
}
