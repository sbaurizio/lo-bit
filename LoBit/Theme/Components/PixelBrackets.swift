// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelBrackets: View {
    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)
        Canvas { context, size in
            let length: CGFloat = 14
            let inset: CGFloat = 1

            var topLeft = Path()
            topLeft.move(to: CGPoint(x: inset, y: inset + length))
            topLeft.addLine(to: CGPoint(x: inset, y: inset))
            topLeft.addLine(to: CGPoint(x: inset + length, y: inset))
            context.stroke(topLeft, with: .color(accent), lineWidth: 2)

            let right = size.width - inset
            let bottom = size.height - inset
            var bottomRight = Path()
            bottomRight.move(to: CGPoint(x: right - length, y: bottom))
            bottomRight.addLine(to: CGPoint(x: right, y: bottom))
            bottomRight.addLine(to: CGPoint(x: right, y: bottom - length))
            context.stroke(bottomRight, with: .color(accent), lineWidth: 2)
        }
        // Decoration only: the Canvas covers the whole view, so it must not swallow taps meant for the
        // content underneath (it blocked every button in the mini player).
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func pixelBrackets() -> some View {
        overlay {
            PixelBrackets()
        }
    }
}
