import SwiftUI

// MARK: - Preview content
extension ThemeCoordinator {

    /// What a theme's preview can honestly show.
    func previewContent(for theme: XcodeTheme) -> ThemePreview.Content {
        if let palette = palettes[theme.id] {
            return .palette(palette)
        }

        return .placeholder(label: theme.fileURL == nil ? .colorsInXcode : nil)
    }
}

// MARK: - Action buttons
extension View {

    /// Liquid Glass on macOS 26 and later, the standard bordered buttons before. Only for
    /// buttons that act: rows, tiles and cards are content, which glass is not meant for.
    @ViewBuilder
    func actionButtonStyle(isProminent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if isProminent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else if isProminent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}

// MARK: - PanelFill
/// Neutral fill strengths shared by cards, tiles, rows and notices.
enum PanelFill {
    static let resting = 0.045
    static let hovered = 0.07
    static let pressed = 0.12
}

// MARK: - SlotCard
/// The Light or Dark slot: its theme, whether it is in use, and whether the list below is
/// choosing for it. The slot in use is the wider card, so the two states never look alike.
struct SlotCard: View {

    let isDark: Bool
    let themeName: String?
    let preview: ThemePreview.Content
    let isInUse: Bool
    let isChosen: Bool
    let action: () -> Void

    private enum Constants {
        static let inUseWidth = 200.0
        static let otherWidth = 128.0
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10.0, style: .continuous)
        let name = themeName ?? String(localized: .slotNotSet)

        Button(action: action) {
            VStack(alignment: .leading, spacing: 0.0) {
                ThemePreview(content: preview, style: isInUse ? .wide : .narrow)
                Group {
                    HStack(spacing: 4.0) {
                        Image(systemName: isDark ? "moon" : "sun.max")
                        Text(isDark ? .dark : .light)
                        Spacer(minLength: 4.0)
                        if isInUse {
                            Text(.slotInUse)
                                .fontWeight(.medium)
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 6.0)
                                .background(.primary.opacity(PanelFill.hovered), in: Capsule())
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8.0)
                    Text(name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(themeName == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(name)
                }
                .padding(.horizontal, 3.0)
            }
            .padding(EdgeInsets(top: 6.0, leading: 6.0, bottom: 9.0, trailing: 6.0))
            .frame(width: isInUse ? Constants.inUseWidth : Constants.otherWidth)
            .background(isChosen ? Color.accentColor.opacity(0.1) : .primary.opacity(PanelFill.resting), in: shape)
            .overlay(shape.strokeBorder(isChosen ? Color.accentColor : .clear, lineWidth: 2.0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(isDark ? .slotDarkTheme(name: name) : .slotLightTheme(name: name)))
        .accessibilityValue(isInUse ? Text(.slotInUse) : Text(verbatim: ""))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: - SlotBadges
/// Sun and moon marks for the slots a theme is assigned to.
struct SlotBadges: View {

    let isLight: Bool
    let isDark: Bool

    var body: some View {
        HStack(spacing: 3.0) {
            if isLight {
                Image(systemName: "sun.max").accessibilityLabel(Text(.lightTheme))
            }
            if isDark {
                Image(systemName: "moon").accessibilityLabel(Text(.darkTheme))
            }
        }
        .font(.system(size: 11.0))
    }
}

// MARK: - ThemeButtonStyle
/// Background of a list row or preset tile in each of its states. The keyboard highlight
/// looks like a selected row in a system list, so it cannot be mistaken for hover.
struct ThemeButtonStyle: ButtonStyle {

    let restingFill: Double
    let isHovered: Bool
    let isHighlighted: Bool
    let isOutlined: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7.0, style: .continuous)
        let fill = configuration.isPressed ? PanelFill.pressed : (isHovered ? PanelFill.hovered : restingFill)
        let background = if isHighlighted {
            Color(nsColor: .selectedContentBackgroundColor)
        } else if isOutlined {
            Color.accentColor.opacity(0.1)
        } else {
            Color.primary.opacity(fill)
        }

        configuration.label
            .foregroundStyle(isHighlighted ? Color(nsColor: .alternateSelectedControlTextColor) : .primary)
            .background(background, in: shape)
            .overlay(shape.strokeBorder(isOutlined && !isHighlighted ? Color.accentColor : .clear, lineWidth: 1.5))
            .contentShape(shape)
    }
}

// MARK: - ThemeName
/// A theme name with the part that matches the search in bold.
struct ThemeName: View {

    let name: String
    let query: String
    let isChecked: Bool

    var body: some View {
        Text(highlighted)
            .fontWeight(isChecked ? .semibold : .regular)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var highlighted: AttributedString {
        var text = AttributedString(name)
        if let match = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[match].inlinePresentationIntent = .stronglyEmphasized
        }

        return text
    }
}

// MARK: - ThemeRow
/// One theme in the list. A click puts it into the chosen slot.
struct ThemeRow: View {

    let name: String
    let query: String
    let preview: ThemePreview.Content
    let isLight: Bool
    let isDark: Bool
    let isChecked: Bool
    let isHighlighted: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10.0) {
                ThemePreview(content: preview, style: .compact)
                ThemeName(name: name, query: query, isChecked: isChecked)
                SlotBadges(isLight: isLight, isDark: isDark)
                if isChecked {
                    Checkmark()
                }
            }
            .padding(.horizontal, 9.0)
            .frame(height: 34.0)
        }
        .buttonStyle(ThemeButtonStyle(
            restingFill: 0.0,
            isHovered: isHovered,
            isHighlighted: isHighlighted,
            isOutlined: false
        ))
        .help(name)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

// MARK: - MissingThemeRow
/// The theme a slot still points at after its file is gone. It cannot be chosen.
struct MissingThemeRow: View {

    let name: String
    let isLight: Bool
    let isDark: Bool
    let isChecked: Bool

    var body: some View {
        HStack(spacing: 10.0) {
            ThemePreview(content: .missing, style: .compact)
            ThemeName(name: name, query: "", isChecked: isChecked)
            Text(.fileMissing).font(.subheadline)
            SlotBadges(isLight: isLight, isDark: isDark)
            if isChecked {
                Checkmark()
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9.0)
        .frame(height: 34.0)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Checkmark
private struct Checkmark: View {

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 11.0, weight: .semibold))
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
    }
}

// MARK: - PresetTile
/// An Xcode 27+ preset: a name tile, since its colors are not on disk.
struct PresetTile: View {

    let name: String
    let query: String
    let isLight: Bool
    let isDark: Bool
    let isChecked: Bool
    let isHighlighted: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.0) {
                ThemeName(name: name, query: query, isChecked: isChecked)
                SlotBadges(isLight: isLight, isDark: isDark)
            }
            .padding(.horizontal, 8.0)
            .frame(height: 32.0)
        }
        .buttonStyle(ThemeButtonStyle(
            restingFill: PanelFill.resting,
            isHovered: isHovered,
            isHighlighted: isHighlighted,
            isOutlined: isChecked
        ))
        .help(name)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

// MARK: - NoticeView
/// An explanation with optional buttons, for states the user can fix.
struct NoticeView<Actions: View>: View {

    let systemImage: String
    let tint: Color
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: 9.0) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .font(.system(size: 14.0))
            VStack(alignment: .leading, spacing: 2.0) {
                Text(title).fontWeight(.semibold)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if Actions.self != EmptyView.self {
                    HStack(spacing: 8.0) { actions }
                        .actionButtonStyle()
                        .padding(.top, 6.0)
                }
            }
            Spacer(minLength: 0.0)
        }
        .padding(.horizontal, 11.0)
        .padding(.vertical, 10.0)
        .background(.primary.opacity(PanelFill.resting), in: RoundedRectangle(cornerRadius: 9.0, style: .continuous))
    }
}
