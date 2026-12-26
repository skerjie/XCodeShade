import Foundation

/// One theme as the menu shows it, from either of Xcode's theme systems.
struct XcodeTheme: Identifiable, Hashable {

    /// What Xcode stores in a slot for this theme: the file name of a classic theme
    /// (e.g. "Default (Dark).xccolortheme"), or the preset name / saved recipe id of an
    /// Xcode 27+ theme (see `WorkspaceThemeSelection.preferenceValue`).
    let preferenceValue: String

    /// Human-readable name derived from filename without extension.
    let displayName: String

    /// The theme file on disk; nil for Xcode 27+ presets, which ship inside Xcode.
    let fileURL: URL?

    /// Whether this theme ships with Xcode (true) or lives in user directory (false).
    let isBuiltIn: Bool

    /// Unique identifier. A user theme is often a copy of a built-in one and keeps the
    /// same file name, so the source has to be part of the identity.
    var id: String { (isBuiltIn ? "builtin:" : "user:") + preferenceValue }

    /// A classic `.xccolortheme` / `.dvtcolortheme` file.
    init(fileURL: URL, isBuiltIn: Bool) {
        self.fileURL = fileURL
        self.isBuiltIn = isBuiltIn
        self.preferenceValue = fileURL.lastPathComponent
        self.displayName = fileURL.deletingPathExtension().lastPathComponent
    }

    /// An Xcode 27+ theme: a preset, or a custom `.xcworkspacecolortheme` file.
    init(displayName: String, selection: WorkspaceThemeSelection, fileURL: URL?) {
        self.preferenceValue = selection.preferenceValue
        self.displayName = displayName
        self.fileURL = fileURL
        self.isBuiltIn = switch selection {
        case .preset: true
        case .savedRecipe: false
        }
    }
}
