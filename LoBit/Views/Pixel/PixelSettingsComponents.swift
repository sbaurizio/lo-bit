// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

// MARK: - Row panel

/// Checkered panel background used for each settings row on iOS (`listRowBackground`).
struct PixelSettingsRowBackground: View {
    var body: some View {
        PixelPanel(padding: 0) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Section header

/// Settings section header: uppercase accent label with a dashed rule on iOS, plain system
/// header on macOS (which keeps its own settings scene look).
struct PixelSettingsSectionHeader: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        #if os(iOS)
        PixelSectionHeader(title)
        #else
        Text(title)
        #endif
    }
}

// MARK: - Row label

/// Row label with a pixel icon in `accent` and pixel text on iOS (prototype `.row`), or the
/// original `SettingsIcon` square and system text on macOS.
struct PixelSettingsRowLabel: View {
    private let title: LocalizedStringKey
    private let icon: PixelIconName?
    private let systemImage: String
    private let legacyColor: Color
    private let subtitle: LocalizedStringKey?

    init(
        _ title: LocalizedStringKey,
        icon: PixelIconName?,
        systemImage: String,
        legacyColor: Color,
        subtitle: LocalizedStringKey? = nil
    ) {
        self.title = title
        self.icon = icon
        self.systemImage = systemImage
        self.legacyColor = legacyColor
        self.subtitle = subtitle
    }

    var body: some View {
        #if os(iOS)
        iOSLabel
        #else
        macOSLabel
        #endif
    }

    #if os(iOS)
    private var iOSLabel: some View {
        let palette = ThemeStore.shared.palette
        return Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(Color(pixelHex: palette.text))
                if let subtitle {
                    Text(subtitle)
                        .pixelFont(.caption)
                        .foregroundStyle(Color(pixelHex: palette.dim))
                }
            }
        } icon: {
            if let icon {
                PixelIcon(icon, size: 32, color: Color(pixelHex: palette.accent))
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(pixelHex: palette.accent))
                    .frame(width: 32, height: 32)
            }
        }
    }
    #else
    private var macOSLabel: some View {
        Label {
            Text(title)
        } icon: {
            SettingsIcon(systemImage: systemImage, color: legacyColor)
        }
    }
    #endif
}

/// Plain row label without an icon (About rows, etc.): pixel body text on iOS, system text on macOS.
struct PixelSettingsRowText: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        #if os(iOS)
        Text(title)
            .pixelFont(.body)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.text))
        #else
        Text(title)
        #endif
    }
}

// MARK: - Row values

/// Trailing value text in a settings row (prototype `.row .val`): label pixel font in `dim`
/// on iOS. On macOS it applies the exact style the row had before the pixel skin.
struct PixelSettingsValue<Content: View>: View {
    enum MacOSStyle {
        case automatic
        case secondary
        case secondaryMonospaced
        case emphasized
    }

    private let macStyle: MacOSStyle
    private let content: Content

    init(macStyle: MacOSStyle = .automatic, @ViewBuilder content: () -> Content) {
        self.macStyle = macStyle
        self.content = content()
    }

    var body: some View {
        #if os(iOS)
        content
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
        #else
        macBody
        #endif
    }

    #if os(macOS)
    @ViewBuilder
    private var macBody: some View {
        switch macStyle {
        case .automatic:
            content
        case .secondary:
            content
                .foregroundStyle(.secondary)
        case .secondaryMonospaced:
            content
                .foregroundStyle(.secondary)
                .monospacedDigit()
        case .emphasized:
            content
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .font(.body.weight(.medium))
        }
    }
    #endif
}

/// Muted message row (empty states): pixel label text in `dim` on iOS, original secondary
/// text on macOS.
struct PixelSettingsMessageText: View {
    private let title: LocalizedStringKey
    private let macFootnote: Bool

    init(_ title: LocalizedStringKey, macFootnote: Bool = false) {
        self.title = title
        self.macFootnote = macFootnote
    }

    var body: some View {
        #if os(iOS)
        Text(title)
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
        #else
        macBody
        #endif
    }

    #if os(macOS)
    @ViewBuilder
    private var macBody: some View {
        if macFootnote {
            Text(title)
                .foregroundStyle(.secondary)
                .font(.footnote)
        } else {
            Text(title)
                .foregroundStyle(.secondary)
        }
    }
    #endif
}

// MARK: - Destructive row label

/// Label for destructive actions (`Clear cache`, `Clear all downloads`): accent2 pixel icon
/// and text on iOS (prototype `.row.danger`), original system label on macOS.
struct PixelSettingsDestructiveLabel: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let isWorking: Bool

    init(title: LocalizedStringKey, systemImage: String, isWorking: Bool) {
        self.title = title
        self.systemImage = systemImage
        self.isWorking = isWorking
    }

    var body: some View {
        #if os(iOS)
        iOSBody
        #else
        macOSBody
        #endif
    }

    #if os(iOS)
    private var iOSBody: some View {
        let accent2 = Color(pixelHex: ThemeStore.shared.palette.accent2)
        return Group {
            if isWorking {
                HStack(spacing: LoBitSpacing.s) {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Clearing…")
                        .pixelFont(.body)
                        .foregroundStyle(accent2)
                }
            } else {
                HStack(spacing: 10) {
                    PixelIcon(.minusCircle, size: 32, color: accent2)
                    Text(title)
                        .pixelFont(.body)
                        .foregroundStyle(accent2)
                }
            }
        }
    }
    #else
    private var macOSBody: some View {
        Group {
            if isWorking {
                HStack(spacing: LoBitSpacing.s) {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Clearing…")
                }
            } else {
                Label(title, systemImage: systemImage)
            }
        }
    }
    #endif
}

// MARK: - Nested rows (downloads)

/// Title of a nested settings row (downloaded album or playlist): pixel body text on iOS,
/// original subheadline on macOS.
struct PixelSettingsNestedTitle: View {
    private let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        #if os(iOS)
        text
            .pixelFont(.body)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.text))
            .lineLimit(1)
        #else
        text
            .font(.subheadline)
            .lineLimit(1)
        #endif
    }
}

/// Subtitle of a nested settings row: pixel caption in `dim` on iOS, original caption on macOS.
struct PixelSettingsNestedSubtitle: View {
    private let text: Text

    init(_ text: Text) {
        self.text = text
    }

    var body: some View {
        #if os(iOS)
        text
            .pixelFont(.caption)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
        #else
        text
            .font(.caption)
            .foregroundStyle(.secondary)
        #endif
    }
}

// MARK: - Row modifiers

private struct PixelSettingsRowModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .listRowBackground(PixelSettingsRowBackground())
            .listRowSeparatorTint(Color(pixelHex: ThemeStore.shared.palette.grid))
        #else
        content
        #endif
    }
}

private struct PixelSettingsToggleModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .toggleStyle(.pixel)
        #else
        content
        #endif
    }
}

private struct PixelSettingsTintModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        #else
        content
        #endif
    }
}

private struct PixelSettingsFooterModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .pixelFont(.caption)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
        #else
        content
        #endif
    }
}

private struct PixelSettingsLinkStyleModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.accent))
        #else
        content
            .foregroundStyle(Color.accentColor)
        #endif
    }
}

extension View {
    /// Puts the row on a pixel panel with grid-tinted separators (iOS); no-op on macOS.
    func pixelSettingsRow() -> some View {
        modifier(PixelSettingsRowModifier())
    }

    /// Uses the square pixel switch for a toggle (iOS); original style on macOS.
    func pixelSettingsToggle() -> some View {
        modifier(PixelSettingsToggleModifier())
    }

    /// Tints a control (stepper, slider) with the theme accent (iOS); no-op on macOS.
    func pixelSettingsTint() -> some View {
        modifier(PixelSettingsTintModifier())
    }

    /// Styles section footer text: pixel caption in `dim` on iOS; original style on macOS.
    func pixelSettingsFooter() -> some View {
        modifier(PixelSettingsFooterModifier())
    }

    /// Styles an inline link/button value: pixel label in `accent` on iOS, original accent on macOS.
    func pixelSettingsLinkStyle() -> some View {
        modifier(PixelSettingsLinkStyleModifier())
    }
}
