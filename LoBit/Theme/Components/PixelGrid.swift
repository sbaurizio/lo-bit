// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

struct PixelGridBackground: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: palette.bg)
        let tile = PixelTiles.gridTile(for: palette).map { Image(decorative: $0, scale: 1) }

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
        .ignoresSafeArea()
    }
}
