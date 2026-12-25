import SwiftUI

// MARK: - WelcomeView
/// Shown once on first launch: an agent app has no window or Dock icon, so without this
/// nothing tells a new user where the app went.
struct WelcomeView: View {

    @ObservedObject var coordinator: ThemeCoordinator
    let done: () -> Void

    var body: some View {
        VStack(spacing: 14.0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72.0, height: 72.0)
                .accessibilityHidden(true)
            Text("XCodeShade Is in Your Menu Bar")
                .font(.title3.weight(.semibold))
            Text("Click its icon to change Xcode themes. Light and Dark each keep their own theme.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Launch at Login", isOn: Binding(
                get: { coordinator.launchesAtLogin },
                set: { coordinator.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.switch)
            if let error = coordinator.loginItemError {
                Text(error).font(.subheadline).foregroundStyle(.red)
            }
            Button("Done", action: done)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
        .padding(28.0)
        .frame(width: 380.0)
    }
}

// MARK: - WelcomeWindow
@MainActor
enum WelcomeWindow {

    private static let didShowKey = "didShowWelcome"
    /// Kept alive while open; AppKit does not retain a window it did not create.
    private static var window: NSWindow?

    /// Opens the welcome window the first time the app runs.
    static func showIfNeeded(coordinator: ThemeCoordinator) {
        guard !UserDefaults.standard.bool(forKey: didShowKey), window == nil else { return }

        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        let hostingView = NSHostingView(rootView: WelcomeView(coordinator: coordinator, done: { close() }))
        window.contentView = hostingView
        // Size first: centering a zero-sized window pins its corner to the screen center.
        window.setContentSize(hostingView.fittingSize)
        window.center()
        // Activation is cooperative on macOS 14+, so an agent app may not come forward on its own.
        window.orderFrontRegardless()
        window.makeKey()
        NSApp.activate()
        self.window = window
        UserDefaults.standard.set(true, forKey: didShowKey)
    }

    private static func close() {
        window?.close()
        window = nil
    }
}
