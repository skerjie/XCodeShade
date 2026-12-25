import AppKit

/// The handful of colors from a theme file needed to recognise a theme at a glance.
struct ThemePalette {

    let background: NSColor
    /// Keyword, type, string and comment colors, in the order they are drawn.
    let syntax: [NSColor]

    /// Relative widths of the preview's code lines, so it reads as source rather than stripes.
    private static let lineWidths: [CGFloat] = [0.72, 0.48, 0.86, 0.40]

    private static let syntaxKeys = [
        "xcode.syntax.keyword",
        "xcode.syntax.identifier.type",
        "xcode.syntax.string",
        "xcode.syntax.comment"
    ]

    /// The same four roles in an `.xcworkspacecolortheme`. `projectType` is what the
    /// classic `xcode.syntax.identifier.type` became.
    private static let workspaceSyntaxKeys = ["keyword", "projectType", "string", "comment"]
    private static let workspaceThemeExtension = "xcworkspacecolortheme"

    /// Reads a classic `.xccolortheme` / `.dvtcolortheme` plist, or an Xcode 26+
    /// `.xcworkspacecolortheme` JSON file.
    init?(contentsOf url: URL) {
        let colors = url.pathExtension.lowercased() == Self.workspaceThemeExtension
            ? Self.workspaceColors(at: url)
            : Self.classicColors(at: url)
        guard let colors, !colors.syntax.isEmpty else { return nil }

        self.background = colors.background
        self.syntax = colors.syntax
    }

    private static func classicColors(at url: URL) -> (background: NSColor, syntax: [NSColor])? {
        guard
            let plist = NSDictionary(contentsOf: url),
            let background = color(plist["DVTSourceTextBackground"])
        else { return nil }

        let colors = plist["DVTSourceTextSyntaxColors"] as? [String: Any] ?? [:]

        return (background, syntaxKeys.compactMap { color(colors[$0]) })
    }

    /// Only colors the file spells out are used. A theme that leaves a role to Xcode
    /// (derived from `palette.primary` / `secondary`) has no override for it, and Xcode's
    /// derivation is not documented, so that role is left out of the preview.
    private static func workspaceColors(at url: URL) -> (background: NSColor, syntax: [NSColor])? {
        guard
            let data = try? Data(contentsOf: url),
            let file = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let recipe = file["recipe"] as? [String: Any],
            let background = workspaceColor((recipe["background"] as? [String: Any])?["customColor"])
        else { return nil }

        let palette = recipe["palette"] as? [String: Any]
        let overrides = palette?["colorOverrides"] as? [String: Any] ?? [:]
        let syntax = workspaceSyntaxKeys.compactMap { key in
            workspaceColor((overrides[key] as? [String: Any])?["color"])
        }

        return (background, syntax)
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

    /// Draws a miniature block of code for use as an NSMenuItem image.
    func swatch(size: NSSize = NSSize(width: 34, height: 16)) -> NSImage {
        let image = NSImage(size: size)

        image.lockFocus()
        defer { image.unlockFocus() }

        let bounds = NSRect(origin: .zero, size: size)
        background.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3).fill()

        let inset: CGFloat = 3
        let content = bounds.insetBy(dx: inset, dy: inset)
        let lineHeight = max(1, (content.height - CGFloat(syntax.count - 1)) / CGFloat(syntax.count))
        let step = lineHeight + 1

        for (index, color) in syntax.enumerated() {
            color.setFill()
            // Draw top-down so the order matches `syntaxKeys`.
            let line = NSRect(
                x: content.minX,
                y: content.maxY - lineHeight - CGFloat(index) * step,
                width: content.width * Self.lineWidths[index % Self.lineWidths.count],
                height: lineHeight
            )
            NSBezierPath(roundedRect: line, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()
        }

        return image
    }
}
