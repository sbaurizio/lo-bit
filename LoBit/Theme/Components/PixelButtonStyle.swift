// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
        case destructive
    }

    let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    init(kind: Kind = .primary) {
        self.kind = kind
    }

    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let foreground: String
        let background: String
        switch kind {
        case .primary:
            foreground = palette.bg
            background = palette.accent
        case .secondary:
            foreground = palette.accent
            background = palette.bg
        case .destructive:
            foreground = palette.accent2
            background = palette.bg
        }

        return configuration.label
            .font(PixelFont.font(.label))
            .foregroundStyle(Color(pixelHex: foreground))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                PixelClippedRectangle(cut: 6)
                    .fill(Color(pixelHex: background))
            }
            .overlay {
                switch kind {
                case .primary:
                    PixelClippedRectangle(cut: 6)
                        .stroke(Color(pixelHex: palette.hi), lineWidth: 3)
                        .padding(1.5)
                case .secondary:
                    PixelClippedRectangle(cut: 6)
                        .stroke(Color(pixelHex: palette.accent), lineWidth: 2)
                        .padding(1)
                case .destructive:
                    PixelClippedRectangle(cut: 6)
                        .stroke(Color(pixelHex: palette.accent2), lineWidth: 2)
                        .padding(1)
                }
            }
            .clipShape(PixelClippedRectangle(cut: 6))
            .opacity(isEnabled ? 1 : 0.35)
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

extension ButtonStyle where Self == PixelButtonStyle {
    static var pixel: PixelButtonStyle {
        PixelButtonStyle(kind: .primary)
    }

    static var pixelSecondary: PixelButtonStyle {
        PixelButtonStyle(kind: .secondary)
    }

    /// Destructive outline button (prototype `.danger-btn`): `bg` fill, `accent2` text and 2-pt border.
    static var pixelDestructive: PixelButtonStyle {
        PixelButtonStyle(kind: .destructive)
    }
}
