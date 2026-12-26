import AppKit
import SwiftUI

// MARK: - ThemePreview
/// A theme drawn as a miniature editor: colored bars in a list row, a few lines of code in
/// a slot card. Themes without readable colors get a placeholder, never invented colors.
struct ThemePreview: View {

    enum Style {
        /// Colored bars in a list row.
        case compact
        /// Code in the card of the slot that is not in use.
        case narrow
        /// Code in the card of the slot in use.
        case wide
    }

    enum Content {
        case palette(ThemePalette)
        /// Xcode 27+ presets keep their colors inside Xcode; nil label for unreadable files.
        case placeholder(label: LocalizedStringResource?)
        case missing
    }

    let content: Content
    let style: Style

    private enum Constants {
        static let compactSize = CGSize(width: 40.0, height: 24.0)
        static let codeHeight = 76.0
        static let compactRadius = 5.0
        static let codeRadius = 6.0
        /// Relative widths of the compact bars, so they read as code rather than stripes.
        static let barWidths: [CGFloat] = [0.72, 0.48, 0.9, 0.4]
        static let barHeight = 2.5
        static let narrowFontSize = 9.0
        static let wideFontSize = 11.5
        static let codeLineHeight = 14.5
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        contentView
            .frame(width: style == .compact ? Constants.compactSize.width : nil)
            .frame(maxWidth: style == .compact ? nil : .infinity)
            .frame(height: style == .compact ? Constants.compactSize.height : Constants.codeHeight)
            .clipShape(shape)
            .overlay { if hasBorder { shape.strokeBorder(.primary.opacity(0.18), lineWidth: 0.5) } }
            .accessibilityHidden(true)
    }

    /// A missing theme has its own dashed frame.
    private var hasBorder: Bool {
        switch content {
        case .palette, .placeholder: true
        case .missing: false
        }
    }

    private var radius: CGFloat {
        style == .compact ? Constants.compactRadius : Constants.codeRadius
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
                case .narrow, .wide:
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
        // A role the file leaves out is drawn in the plain text color.
        func role(_ color: NSColor?) -> Color {
            color.map { Color(nsColor: $0) } ?? plain
        }

        return VStack(alignment: .leading, spacing: 0.0) {
            Group {
                Text(verbatim: "// preview").foregroundStyle(role(palette.comment))
                Text(verbatim: "let").foregroundStyle(role(palette.keyword))
                    + Text(verbatim: " shade: ").foregroundStyle(plain)
                    + Text(verbatim: "Theme").foregroundStyle(role(palette.type))
                Text(verbatim: "  = load(").foregroundStyle(plain)
                    + Text(verbatim: "\"Dusk\"").foregroundStyle(role(palette.string))
                    + Text(verbatim: ")").foregroundStyle(plain)
                Text(verbatim: "return").foregroundStyle(role(palette.keyword))
                    + Text(verbatim: " shade").foregroundStyle(plain)
            }
            .frame(height: Constants.codeLineHeight)
        }
        .font(.system(size: style == .wide ? Constants.wideFontSize : Constants.narrowFontSize, design: .monospaced))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 10.0)
        .padding(.vertical, 9.0)
    }

    @ViewBuilder
    private func placeholder(label: LocalizedStringResource?) -> some View {
        ZStack {
            Rectangle().fill(.fill.tertiary)
            if style != .compact {
                VStack(spacing: 4.0) {
                    Text(verbatim: "{ }").font(.system(size: 20.0, weight: .medium, design: .monospaced))
                    if let label {
                        Text(label).font(.subheadline)
                    }
                }
                .foregroundStyle(.secondary)
            } else {
                Text(verbatim: "{ }").font(.system(size: 10.0, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
    }

    private var missing: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.primary.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [4.0, 3.0]))
            if style != .compact {
                VStack(spacing: 5.0) {
                    Image(systemName: "exclamationmark.triangle").font(.title3).foregroundStyle(.orange)
                    Text(.fileMissing).font(.subheadline).foregroundStyle(.secondary)
                }
            }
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
