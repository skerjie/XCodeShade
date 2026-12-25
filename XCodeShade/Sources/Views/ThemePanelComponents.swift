import SwiftUI

// MARK: - Preview content
extension ThemeCoordinator {

    /// What a theme's preview can honestly show.
    func previewContent(for theme: XcodeTheme) -> ThemePreview.Content {
        if let palette = palettes[theme.id] {
            return .palette(palette)
        }

        return .placeholder(label: theme.fileURL == nil ? "Colors in Xcode" : nil)
    }
}

// MARK: - SlotCard
/// The Light or Dark slot: its theme, whether it is in use, and whether the list below is
/// choosing for it.
struct SlotCard: View {

    let isDark: Bool
    let themeName: String?
    let preview: ThemePreview.Content
    let isInUse: Bool
    let isChosen: Bool
    let isMissing: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10.0, style: .continuous)

        Button(action: action) {
            VStack(alignment: .leading, spacing: 0.0) {
                ThemePreview(content: preview, style: .large)
                HStack(spacing: 4.0) {
                    Image(systemName: isDark ? "moon" : "sun.max")
                    Text(isDark ? "Dark" : "Light")
                    Spacer(minLength: 4.0)
                    if isMissing {
                        pill("File missing", tint: .red)
                    } else if isInUse {
                        pill("In use", tint: .primary)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 8.0)
                Text(themeName ?? "Not set")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isMissing ? .red : (themeName == nil ? .secondary : .primary))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(themeName ?? "")
            }
            .padding(EdgeInsets(top: 6.0, leading: 6.0, bottom: 8.0, trailing: 6.0))
            .background(isChosen ? AnyShapeStyle(Color.accentColor.opacity(0.12)) : AnyShapeStyle(.fill.quaternary), in: shape)
            .overlay(shape.strokeBorder(isChosen ? Color.accentColor : .clear, lineWidth: 2.0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isDark ? "Dark" : "Light") theme, \(themeName ?? "not set")\(isInUse ? ", in use" : "")")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func pill(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6.0)
            .padding(.vertical, 1.0)
            .background(tint.opacity(0.1), in: Capsule())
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
                Image(systemName: "sun.max").accessibilityLabel("Light theme")
            }
            if isDark {
                Image(systemName: "moon").accessibilityLabel("Dark theme")
            }
        }
        .font(.system(size: 11.0))
        .foregroundStyle(.secondary)
    }
}

// MARK: - ThemeRow
/// One theme in the list. A click puts it into the chosen slot.
struct ThemeRow: View {

    let theme: XcodeTheme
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
                Text(theme.displayName)
                    .fontWeight(isChecked ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SlotBadges(isLight: isLight, isDark: isDark)
                Image(systemName: "checkmark")
                    .font(.system(size: 11.0, weight: .semibold))
                    .foregroundStyle(.tint)
                    .opacity(isChecked ? 1.0 : 0.0)
                    .accessibilityHidden(!isChecked)
            }
            .padding(.horizontal, 9.0)
            .frame(height: 34.0)
            .background(rowBackground, in: RoundedRectangle(cornerRadius: 7.0, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(theme.displayName)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }

    private var rowBackground: AnyShapeStyle {
        if isHighlighted {
            return AnyShapeStyle(Color.accentColor.opacity(0.22))
        }

        return isHovered ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.clear)
    }
}

// MARK: - PresetTile
/// An Xcode 26+ preset: a name tile, since its colors are not on disk.
struct PresetTile: View {

    let theme: XcodeTheme
    let isLight: Bool
    let isDark: Bool
    let isChecked: Bool
    let isHighlighted: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7.0, style: .continuous)

        Button(action: action) {
            HStack(spacing: 4.0) {
                Text(theme.displayName)
                    .fontWeight(isChecked ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SlotBadges(isLight: isLight, isDark: isDark)
            }
            .padding(.horizontal, 9.0)
            .frame(height: 34.0)
            .background(isHighlighted || isHovered ? AnyShapeStyle(.fill.secondary) : AnyShapeStyle(.fill.quaternary), in: shape)
            .overlay(shape.strokeBorder(isChecked ? Color.accentColor : .clear, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(theme.displayName)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

// MARK: - NoticeView
/// An explanation with optional buttons, for states the user can fix.
struct NoticeView<Actions: View>: View {

    let systemImage: String
    let tint: Color
    let title: String
    let message: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: 9.0) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .font(.system(size: 14.0))
            VStack(alignment: .leading, spacing: 3.0) {
                Text(title).font(.callout.weight(.semibold))
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6.0) { actions }
                    .controlSize(.small)
                    .padding(.top, 4.0)
            }
            Spacer(minLength: 0.0)
        }
        .padding(10.0)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 9.0, style: .continuous))
    }
}
