// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelButtonStyle: ButtonStyle {
    enum Kind {
        case primary
        case secondary
    }

    let kind: Kind

    init(kind: Kind = .primary) {
        self.kind = kind
    }

    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let foreground = kind == .primary ? palette.bg : palette.accent
        let background = kind == .primary ? palette.accent : palette.bg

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
                if kind == .primary {
                    PixelClippedRectangle(cut: 6)
                        .stroke(Color(pixelHex: palette.hi), lineWidth: 3)
                        .padding(1.5)
                } else {
                    PixelClippedRectangle(cut: 6)
                        .stroke(Color(pixelHex: palette.accent), lineWidth: 2)
                        .padding(1)
                }
            }
            .clipShape(PixelClippedRectangle(cut: 6))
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
}
