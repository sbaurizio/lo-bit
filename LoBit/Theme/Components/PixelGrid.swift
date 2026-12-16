// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelGridBackground: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: palette.bg)
        let lineColor = Color(pixelHex: palette.grid).opacity(0.55)

        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
            var x: CGFloat = 0
            while x < size.width {
                context.fill(
                    Path(CGRect(x: x, y: 0, width: 2, height: size.height)),
                    with: .color(lineColor)
                )
                x += 32
            }
            var y: CGFloat = 0
            while y < size.height {
                context.fill(
                    Path(CGRect(x: 0, y: y, width: size.width, height: 2)),
                    with: .color(lineColor)
                )
                y += 32
            }
        }
        .ignoresSafeArea()
    }
}
