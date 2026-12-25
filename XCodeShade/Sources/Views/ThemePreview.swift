import AppKit
import SwiftUI

// MARK: - ThemePreview
/// A theme drawn as a miniature editor: colored bars in a list row, a few lines of code in
/// a slot card. Themes without readable colors get a placeholder, never invented colors.
struct ThemePreview: View {

    enum Style {
        case compact
        case large
    }

    enum Content {
        case palette(ThemePalette)
        /// Xcode 26+ presets keep their colors inside Xcode; nil label for unreadable files.
        case placeholder(label: String?)
        case missing
    }

    let content: Content
    let style: Style

    private enum Constants {
        static let compactSize = CGSize(width: 40.0, height: 24.0)
        static let largeHeight = 76.0
        static let compactRadius = 5.0
        static let largeRadius = 6.0
        /// Relative widths of the compact bars, so they read as code rather than stripes.
        static let barWidths: [CGFloat] = [0.72, 0.48, 0.9, 0.4]
        static let barHeight = 2.5
        static let codeFontSize = 10.5
        /// A role the file leaves out is drawn in plain text color, dimmed.
        static let missingRoleOpacity = 0.55
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        contentView
            .frame(width: style == .compact ? Constants.compactSize.width : nil)
            .frame(maxWidth: style == .large ? .infinity : nil)
            .frame(height: style == .compact ? Constants.compactSize.height : Constants.largeHeight)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
            .accessibilityHidden(true)
    }

    private var radius: CGFloat {
        style == .compact ? Constants.compactRadius : Constants.largeRadius
    }

    @ViewBuilder
    private var contentView: some View {
        switch content {
        case .palette(let palette):
            ZStack(alignment: .topLeading) {
                Color(nsColor: palette.background)
                switch style {
                case .compact:
                    bars(palette)
                case .large:
                    code(palette)
                }
            }
        case .placeholder(let label):
            placeholder(label: label)
        case .missing:
            missing
        }
    }

    private func bars(_ palette: ThemePalette) -> some View {
        let plain = plainColor(palette)

        return GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 2.0) {
                ForEach(Array(palette.syntax.enumerated()), id: \.offset) { index, color in
                    Capsule()
                        .fill(color.map { Color(nsColor: $0) } ?? plain.opacity(0.3))
                        .frame(width: (proxy.size.width - 10.0) * Constants.barWidths[index], height: Constants.barHeight)
                }
            }
            .padding(.horizontal, 5.0)
            .frame(maxHeight: .infinity)
        }
    }

    private func code(_ palette: ThemePalette) -> some View {
        let plain = plainColor(palette)
        func role(_ color: NSColor?) -> Color {
            color.map { Color(nsColor: $0) } ?? plain.opacity(Constants.missingRoleOpacity)
        }

        return VStack(alignment: .leading, spacing: 0.0) {
            Text("// preview").foregroundStyle(role(palette.comment))
            Text("let").foregroundStyle(role(palette.keyword))
                + Text(" shade: ").foregroundStyle(plain)
                + Text("Theme").foregroundStyle(role(palette.type))
            Text("  = load(").foregroundStyle(plain)
                + Text("\"Dusk\"").foregroundStyle(role(palette.string))
                + Text(")").foregroundStyle(plain)
            Text("return").foregroundStyle(role(palette.keyword))
                + Text(" shade").foregroundStyle(plain)
        }
        .font(.system(size: Constants.codeFontSize, design: .monospaced))
        .lineSpacing(2.0)
        .lineLimit(1)
        .padding(.horizontal, 9.0)
        .padding(.vertical, 8.0)
    }

    @ViewBuilder
    private func placeholder(label: String?) -> some View {
        ZStack {
            Rectangle().fill(.fill.tertiary)
            if style == .large {
                VStack(spacing: 4.0) {
                    Text("{ }").font(.system(size: 20.0, weight: .medium, design: .monospaced))
                    if let label {
                        Text(label).font(.subheadline)
                    }
                }
                .foregroundStyle(.secondary)
            } else {
                Text("{ }").font(.system(size: 10.0, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
    }

    private var missing: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.red.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [4.0, 3.0]))
            // The slot card already says "File missing" next to it.
            Image(systemName: "questionmark.square.dashed")
                .font(style == .large ? .title2 : .body)
                .foregroundStyle(.red)
        }
    }

    /// The theme's plain text color, or black or white by background brightness when the
    /// file does not set one.
    private func plainColor(_ palette: ThemePalette) -> Color {
        if let plainText = palette.plainText {
            return Color(nsColor: plainText)
        }
        let background = palette.background.usingColorSpace(.sRGB) ?? palette.background
        let luminance = 0.2126 * background.redComponent
            + 0.7152 * background.greenComponent
            + 0.0722 * background.blueComponent

        return luminance > 0.5 ? .black : .white
    }
}
