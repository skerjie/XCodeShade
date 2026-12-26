import SwiftUI

// MARK: - LaunchAtLoginToggle
/// The login item switch, with the reason under it when macOS refused the change.
struct LaunchAtLoginToggle: View {

    @ObservedObject var coordinator: ThemeCoordinator

    var body: some View {
        Toggle(isOn: Binding(
            get: { coordinator.launchesAtLogin },
            set: { coordinator.setLaunchAtLogin($0) }
        )) {
            VStack(alignment: .leading, spacing: 1.0) {
                Text(.launchAtLogin)
                if let error = coordinator.loginItemError {
                    Text(error).font(.subheadline).foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}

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
                    LaunchAtLoginToggle(coordinator: coordinator)
                }
                Section {
                    LabeledContent {
                        Button(.showInFinder) { UserThemesFolder.reveal() }
                    } label: {
                        Text(.customThemes)
                        Text(.customThemesCaption)
                    }
                    LabeledContent {
                        Button(.refresh) { coordinator.refreshThemes() }
                    } label: {
                        Text(.themeList)
                        Text(themeListSummary)
                    }
                }
                Section {
                    LabeledContent {
                        Button(.checkNow, action: coordinator.checkForUpdates)
                    } label: {
                        Text(.updates)
                        Text(.updatesCaption)
                    }
                    LabeledContent {
                        Button {
                            coordinator.copyDiagnostics()
                            didCopy = true
                        } label: {
                            if didCopy {
                                Label(.copied, systemImage: "checkmark")
                            } else {
                                Text(.copy)
                            }
                        }
                    } label: {
                        Text(.diagnostics)
                        Text(.diagnosticsCaption)
                    }
                }
            }
            .formStyle(.grouped)
            .actionButtonStyle()
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            about
        }
        .task(id: didCopy) {
            guard didCopy else { return }

            try? await Task.sleep(for: Constants.copiedFeedback)
            didCopy = false
        }
    }

    private var header: some View {
        ZStack {
            Text(.settings).font(.headline)
            HStack {
                Button(action: close) { Label(.backToThemes, systemImage: "chevron.left") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    // Esc; a shortcut, because nothing on this page takes keyboard focus.
                    .keyboardShortcut(.cancelAction)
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
                Text(verbatim: "XCodeShade").font(.title3.weight(.semibold))
                Text(.appVersion(number: Self.appVersion)).font(.callout).foregroundStyle(.secondary)
                Text(.mitLicense).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if let url = Constants.repositoryURL {
                Link(destination: url) { Text(verbatim: "GitHub") }.actionButtonStyle()
            }
        }
        .padding(.horizontal, 20.0)
        .padding(.bottom, 16.0)
    }

    private var themeListSummary: LocalizedStringResource {
        let count = coordinator.availableThemes.count
        guard let version = coordinator.xcodeVersion else {
            return .themeCount(count: count)
        }

        return .themeCountFromXcode(count: count, version: version)
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }
}
