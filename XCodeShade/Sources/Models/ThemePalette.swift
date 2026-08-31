import AppKit

/// The handful of colors from an `.xccolortheme` file needed to recognise a theme at a glance.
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

    init?(contentsOf url: URL) {
        guard
            let plist = NSDictionary(contentsOf: url),
            let background = Self.color(plist["DVTSourceTextBackground"])
        else { return nil }

        let colors = plist["DVTSourceTextSyntaxColors"] as? [String: Any] ?? [:]
        let syntax = Self.syntaxKeys.compactMap { Self.color(colors[$0]) }
        guard !syntax.isEmpty else { return nil }

        self.background = background
        self.syntax = syntax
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
