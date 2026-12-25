import AppKit

/// The colors of a theme file needed to recognise it at a glance: the editor background
/// plus the roles the preview draws. Any role can be missing from a file.
struct ThemePalette {

    let background: NSColor
    let plainText: NSColor?
    let keyword: NSColor?
    let type: NSColor?
    let string: NSColor?
    let comment: NSColor?

    /// Where each role lives in a theme file.
    private struct RoleKeys {
        let plainText: String
        let keyword: String
        let type: String
        let string: String
        let comment: String
    }

    private static let classicKeys = RoleKeys(
        plainText: "xcode.syntax.plain",
        keyword: "xcode.syntax.keyword",
        type: "xcode.syntax.identifier.type",
        string: "xcode.syntax.string",
        comment: "xcode.syntax.comment"
    )
    /// `projectType` is what the classic `xcode.syntax.identifier.type` became.
    private static let workspaceKeys = RoleKeys(
        plainText: "plainText",
        keyword: "keyword",
        type: "projectType",
        string: "string",
        comment: "comment"
    )
    private static let workspaceThemeExtension = "xcworkspacecolortheme"

    /// Keyword, type, string and comment, in the order the preview draws them.
    var syntax: [NSColor?] { [keyword, type, string, comment] }

    /// Reads a classic `.xccolortheme` / `.dvtcolortheme` plist, or an Xcode 26+
    /// `.xcworkspacecolortheme` JSON file. Nil when the file has no background or none
    /// of the four syntax colors, since such a preview would not tell themes apart.
    init?(contentsOf url: URL) {
        let isWorkspaceTheme = url.pathExtension.lowercased() == Self.workspaceThemeExtension
        guard let palette = isWorkspaceTheme ? Self.workspacePalette(at: url) : Self.classicPalette(at: url),
              palette.syntax.contains(where: { $0 != nil }) else {
            return nil
        }

        self = palette
    }

    private init(background: NSColor, keys: RoleKeys, color: (String) -> NSColor?) {
        self.background = background
        self.plainText = color(keys.plainText)
        self.keyword = color(keys.keyword)
        self.type = color(keys.type)
        self.string = color(keys.string)
        self.comment = color(keys.comment)
    }

    private static func classicPalette(at url: URL) -> ThemePalette? {
        guard
            let plist = NSDictionary(contentsOf: url),
            let background = color(plist["DVTSourceTextBackground"])
        else { return nil }

        let colors = plist["DVTSourceTextSyntaxColors"] as? [String: Any] ?? [:]

        return ThemePalette(background: background, keys: classicKeys, color: { color(colors[$0]) })
    }

    /// Only colors the file spells out are used. A theme that leaves a role to Xcode
    /// (derived from `palette.primary` / `secondary`) has no override for it, and Xcode's
    /// derivation is not documented, so that role is left out of the preview.
    private static func workspacePalette(at url: URL) -> ThemePalette? {
        guard
            let data = try? Data(contentsOf: url),
            let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let recipe = file["recipe"] as? [String: Any],
            let background = workspaceColor((recipe["background"] as? [String: Any])?["customColor"])
        else { return nil }

        let palette = recipe["palette"] as? [String: Any]
        let overrides = palette?["colorOverrides"] as? [String: Any] ?? [:]

        return ThemePalette(
            background: background,
            keys: workspaceKeys,
            color: { workspaceColor((overrides[$0] as? [String: Any])?["color"]) }
        )
    }

    /// Xcode stores colors as space separated sRGB components, e.g. "0.12 0.13 0.14 1".
    private static func color(_ value: Any?) -> NSColor? {
        guard
            let components = (value as? String)?.split(separator: " ").compactMap({ Double($0) }),
            components.count == 4
        else { return nil }

        return NSColor(
            srgbRed: CGFloat(components[0]),
            green: CGFloat(components[1]),
            blue: CGFloat(components[2]),
            alpha: CGFloat(components[3])
        )
    }

    /// Xcode 26+ stores a color as OKLCH: `lightness` and `chroma` as `{"exact": …}`,
    /// `hue` as `{"radians": …}`. Other encodings are not handled and yield nil.
    private static func workspaceColor(_ value: Any?) -> NSColor? {
        guard
            let value = value as? [String: Any],
            let lightness = (value["lightness"] as? [String: Any])?["exact"] as? Double,
            let chroma = (value["chroma"] as? [String: Any])?["exact"] as? Double,
            let hue = (value["hue"] as? [String: Any])?["radians"] as? Double
        else { return nil }

        let opacity = value["opacity"] as? Double ?? 1.0
        let rgb = linearSRGB(lightness: lightness, chroma: chroma, hue: hue).map(gammaEncoded)
        // Extended sRGB keeps P3 colors outside sRGB instead of clipping them.
        let components = rgb.map { CGFloat($0) } + [CGFloat(opacity)]

        return NSColor(colorSpace: .extendedSRGB, components: components, count: components.count)
    }

    /// OKLCH → OKLab → linear sRGB, with the matrices from Björn Ottosson's
    /// "A perceptual color space for image processing" (bottosson.github.io/posts/oklab).
    private static func linearSRGB(lightness: Double, chroma: Double, hue: Double) -> [Double] {
        let a = chroma * cos(hue)
        let b = chroma * sin(hue)

        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)

        return [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        ]
    }

    /// The sRGB transfer function, mirrored for negative values as extended sRGB does.
    private static func gammaEncoded(_ linear: Double) -> Double {
        let magnitude = abs(linear)
        let encoded = magnitude <= 0.0031308 ? 12.92 * magnitude : 1.055 * pow(magnitude, 1.0 / 2.4) - 0.055

        return linear < 0 ? -encoded : encoded
    }
}
