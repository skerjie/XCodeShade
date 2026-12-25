import SwiftUI

// MARK: - SettingsPage
/// The panel's second page: the few settings and actions, plus what the app is.
struct SettingsPage: View {

    @ObservedObject var coordinator: ThemeCoordinator
    let close: () -> Void

    @State private var didCopy = false

    private enum Constants {
        static let repositoryURL = URL(string: "https://github.com/skerjie/XCodeShade")
        static let iconSize = 44.0
        static let copiedFeedback = Duration.seconds(2)
    }

    var body: some View {
        VStack(spacing: 0.0) {
            header
            Form {
                Section {
                    Toggle("Launch at Login", isOn: launchAtLogin)
                    if let error = coordinator.loginItemError {
                        Text(error).font(.subheadline).foregroundStyle(.red)
                    }
                }
                Section {
                    LabeledContent {
                        Button("Show in Finder") { UserThemesFolder.reveal() }
                    } label: {
                        Text("Custom themes")
                        Text("Files you add appear after a refresh")
                    }
                    LabeledContent {
                        Button("Refresh") { coordinator.refreshThemes() }
                    } label: {
                        Text("Theme list")
                        Text(themeListSummary)
                    }
                }
                Section {
                    LabeledContent {
                        Button(didCopy ? "Copied" : "Copy") {
                            coordinator.copyDiagnostics()
                            didCopy = true
                        }
                    } label: {
                        Text("Diagnostics")
                        Text("Xcode version and theme preferences for bug reports")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            about
        }
        .onKeyPress(.escape) {
            close()
            return .handled
        }
        .task(id: didCopy) {
            guard didCopy else { return }

            try? await Task.sleep(for: Constants.copiedFeedback)
            didCopy = false
        }
    }

    private var header: some View {
        ZStack {
            Text("Settings").font(.headline)
            HStack {
                Button(action: close) { Label("Themes", systemImage: "chevron.left") }
                    .buttonStyle(.borderless)
                Spacer()
            }
        }
        .padding(.horizontal, 14.0)
        .padding(.top, 12.0)
    }

    private var about: some View {
        HStack(spacing: 12.0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: Constants.iconSize, height: Constants.iconSize)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1.0) {
                Text("XCodeShade").font(.headline)
                Text("Version \(Self.appVersion)").font(.subheadline).foregroundStyle(.secondary)
                Text("MIT License").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let url = Constants.repositoryURL {
                Link("GitHub", destination: url)
            }
        }
        .padding(.horizontal, 20.0)
        .padding(.bottom, 16.0)
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { coordinator.launchesAtLogin },
            set: { coordinator.setLaunchAtLogin($0) }
        )
    }

    private var themeListSummary: String {
        let count = coordinator.availableThemes.count
        let themes = count == 1 ? "1 theme" : "\(count) themes"
        guard let version = coordinator.xcodeVersion else { return themes }

        return "\(themes) from Xcode \(version)"
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
