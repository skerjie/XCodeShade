import Foundation

/// Represents a single Xcode font and color theme file.
struct XcodeTheme: Identifiable, Hashable {

    /// File name as Xcode stores it in preferences (e.g., "Default (Dark).xccolortheme").
    let fileName: String

    /// Human-readable name derived from filename without extension.
    let displayName: String

    /// Full path to the theme file on disk.
    let fileURL: URL

    /// Whether this theme ships with Xcode (true) or lives in user directory (false).
    let isBuiltIn: Bool

    /// Unique identifier. A user theme is often a copy of a built-in one and keeps the
    /// same file name, so the source has to be part of the identity.
    var id: String { (isBuiltIn ? "builtin:" : "user:") + fileName }

    init(fileURL: URL, isBuiltIn: Bool) {
        self.fileURL = fileURL
        self.isBuiltIn = isBuiltIn
        self.fileName = fileURL.lastPathComponent
        self.displayName = fileURL.deletingPathExtension().lastPathComponent
    }
}
