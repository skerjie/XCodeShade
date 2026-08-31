import SwiftUI

@main
struct XCodeShadeApp: App {

    @StateObject private var coordinator = ThemeCoordinator()

    var body: some Scene {
        MenuBarExtra("XCodeShade", systemImage: "paintbrush.pointed.fill") {
            ThemeMenuView(coordinator: coordinator)
        }
        .menuBarExtraStyle(.menu)
    }
}
