import CryptoKit
import Foundation

// MARK: - WorkspaceThemeSelection
/// What one slot of Xcode 26+'s `DVTWorkspaceThemeSettings` points at.
///
/// Xcode stores each slot as a Swift enum encoded to JSON, e.g.
/// `{"preset":{"_0":"Sunrise"}}` or `{"savedRecipe":{"_0":"B0B05CDA-…"}}`.
/// Other cases exist (`classicTheme`); they are left untouched and read as `nil`.
enum WorkspaceThemeSelection: Hashable {
    /// A built-in theme from the Presets section, stored under its name.
    case preset(String)
    /// A custom `.xcworkspacecolortheme`, stored as an id derived from its file name.
    case savedRecipe(UUID)

    private enum Constants {
        static let presetKey = "preset"
        static let savedRecipeKey = "savedRecipe"
        static let valueKey = "_0"
        /// The namespace Xcode derives saved recipe ids from. It is the only UUID literal
        /// in DVTUserInterfaceKit, and reproduces the ids Xcode writes for custom themes.
        static let recipeNamespace = UUID(
            uuid: (0xB1, 0xFE, 0x9A, 0x0C, 0x7E, 0x4D, 0x4D, 0x5E, 0x9C, 0x5F, 0x1D, 0x7B, 0x2A, 0x0E, 0x63, 0xA1)
        )
    }

    /// Reads back `preferenceValue`. A preset name is never a UUID, so the two cases
    /// cannot be confused.
    init(preferenceValue: String) {
        if let id = UUID(uuidString: preferenceValue) {
            self = .savedRecipe(id)
        } else {
            self = .preset(preferenceValue)
        }
    }

    init?(slot: Any?) {
        guard let slot = slot as? [String: Any] else { return nil }

        if let name = (slot[Constants.presetKey] as? [String: Any])?[Constants.valueKey] as? String {
            self = .preset(name)
        } else if let value = (slot[Constants.savedRecipeKey] as? [String: Any])?[Constants.valueKey] as? String,
                  let id = UUID(uuidString: value) {
            self = .savedRecipe(id)
        } else {
            return nil
        }
    }

    /// The string the coordinator keeps for a slot and compares menu rows against.
    var preferenceValue: String {
        switch self {
        case .preset(let name):
            name
        case .savedRecipe(let id):
            id.uuidString
        }
    }

    /// The JSON object Xcode expects in a slot.
    var slot: [String: Any] {
        switch self {
        case .preset(let name):
            [Constants.presetKey: [Constants.valueKey: name]]
        case .savedRecipe(let id):
            [Constants.savedRecipeKey: [Constants.valueKey: id.uuidString]]
        }
    }

    /// UUIDv5 of the theme's file name without extension, as Xcode computes it.
    static func recipeID(forThemeNamed name: String) -> UUID {
        let namespace = withUnsafeBytes(of: Constants.recipeNamespace.uuid) { Data($0) }
        var bytes = Array(Insecure.SHA1.hash(data: namespace + Data(name.utf8)).prefix(16))
        // RFC 4122: version 5 in the high nibble of byte 6, variant 10 in byte 8.
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return bytes.withUnsafeBytes { UUID(uuid: $0.load(as: uuid_t.self)) }
    }
}
