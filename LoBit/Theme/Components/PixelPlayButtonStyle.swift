// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

/// The stepped clipped rectangle of the main play button (8- and 4-point steps at each corner).
struct PixelSteppedRectangle: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX
        let y = rect.minY
        let width = rect.width
        let height = rect.height
        var path = Path()
        path.move(to: CGPoint(x: x + 8, y: y))
        path.addLine(to: CGPoint(x: x + width - 8, y: y))
        path.addLine(to: CGPoint(x: x + width - 8, y: y + 4))
        path.addLine(to: CGPoint(x: x + width - 4, y: y + 4))
        path.addLine(to: CGPoint(x: x + width - 4, y: y + 8))
        path.addLine(to: CGPoint(x: x + width, y: y + 8))
        path.addLine(to: CGPoint(x: x + width, y: y + height - 8))
        path.addLine(to: CGPoint(x: x + width - 4, y: y + height - 8))
        path.addLine(to: CGPoint(x: x + width - 4, y: y + height - 4))
        path.addLine(to: CGPoint(x: x + width - 8, y: y + height - 4))
        path.addLine(to: CGPoint(x: x + width - 8, y: y + height))
        path.addLine(to: CGPoint(x: x + 8, y: y + height))
        path.addLine(to: CGPoint(x: x + 8, y: y + height - 4))
        path.addLine(to: CGPoint(x: x + 4, y: y + height - 4))
        path.addLine(to: CGPoint(x: x + 4, y: y + height - 8))
        path.addLine(to: CGPoint(x: x, y: y + height - 8))
        path.addLine(to: CGPoint(x: x, y: y + 8))
        path.addLine(to: CGPoint(x: x + 4, y: y + 8))
        path.addLine(to: CGPoint(x: x + 4, y: y + 4))
        path.addLine(to: CGPoint(x: x + 8, y: y + 4))
        path.closeSubpath()
        return path
    }
}

/// 84x84 pixel play button: accent fill, bg foreground, stepped bevel and a 2-point pressed shift.
struct PixelPlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let background = Color(pixelHex: palette.bg)

        return configuration.label
            .foregroundStyle(background)
            .frame(width: 84, height: 84)
            .background {
                ZStack {
                    PixelSteppedRectangle()
                        .fill(accent)
                    PixelSteppedRectangle()
                        .stroke(Color.white.opacity(0.4), lineWidth: 4)
                        .offset(x: 2, y: 2)
                    PixelSteppedRectangle()
                        .stroke(Color.black.opacity(0.31), lineWidth: 4)
                        .offset(x: -2, y: -2)
                }
            }
            .clipShape(PixelSteppedRectangle())
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

extension ButtonStyle where Self == PixelPlayButtonStyle {
    static var pixelPlay: PixelPlayButtonStyle {
        PixelPlayButtonStyle()
    }
}
