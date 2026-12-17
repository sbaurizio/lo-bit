// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI

struct PixelPanel<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: palette.bg)
        let border = Color(pixelHex: palette.line)
        let tile = PixelTiles.checkerTile(for: palette).map { Image(decorative: $0, scale: 1) }

        content
            .padding(padding)
            .background {
                Canvas { context, size in
                    let rect = Path(CGRect(origin: .zero, size: size))
                    if let tile {
                        context.fill(rect, with: .tiledImage(tile))
                    } else {
                        context.fill(rect, with: .color(background))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay {
                PixelClippedRectangle()
                    .stroke(border, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
            .clipShape(PixelClippedRectangle())
    }
}

extension View {
    func pixelPanel(padding: CGFloat = 8) -> some View {
        PixelPanel(padding: padding) {
            self
        }
    }
}
