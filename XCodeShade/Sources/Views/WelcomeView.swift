import SwiftUI

// MARK: - WelcomeView
/// Shown once on first launch: an agent app has no window or Dock icon, so without this
/// nothing tells a new user where the app went.
struct WelcomeView: View {

    @ObservedObject var coordinator: ThemeCoordinator
    let done: () -> Void

    private enum Constants {
        static let wallpaper = [
            Color(red: 0.56, green: 0.72, blue: 0.86),
            Color(red: 0.79, green: 0.84, blue: 0.87),
            Color(red: 0.93, green: 0.83, blue: 0.71)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0.0) {
            menuBarPicture
            Text("XCodeShade Is in Your Menu Bar")
                .font(.title2.weight(.semibold))
                .padding(.top, 16.0)
            Text("Click its icon to change Xcode themes. Light and Dark each keep their own theme.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5.0)
            LaunchAtLoginToggle(coordinator: coordinator)
                .controlSize(.mini)
                .padding(.horizontal, 11.0)
                .padding(.vertical, 9.0)
                .background(.primary.opacity(PanelFill.resting), in: RoundedRectangle(cornerRadius: 9.0, style: .continuous))
                .padding(.top, 16.0)
            Button("Done", action: done)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 16.0)
        }
        .padding(EdgeInsets(top: 8.0, leading: 20.0, bottom: 18.0, trailing: 20.0))
        .frame(width: 360.0)
    }

    /// The right end of a menu bar with an arrow at the app's icon.
    private var menuBarPicture: some View {
        VStack(spacing: 0.0) {
            HStack(spacing: 12.0) {
                Spacer()
                Image("MenuBarIcon")
                    .frame(width: 30.0, height: 22.0)
                    .background(.black.opacity(0.14), in: RoundedRectangle(cornerRadius: 6.0, style: .continuous))
                    .overlay(alignment: .bottom) {
                        Image(systemName: "arrow.up").font(.system(size: 28.0, weight: .medium)).offset(y: 44.0)
                    }
                Text(Date.now, format: .dateTime.weekday().day().month())
                Text(Date.now, format: .dateTime.hour().minute())
            }
            .padding(.horizontal, 14.0)
            .frame(height: 24.0)
            .background(.white.opacity(0.45))
            Spacer()
        }
        .foregroundStyle(.black)
        .frame(height: 96.0)
        .background(LinearGradient(colors: Constants.wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 9.0, style: .continuous))
        .accessibilityHidden(true)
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
