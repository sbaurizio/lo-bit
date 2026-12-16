// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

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
        let fill = Color(pixelHex: palette.panel)
        let border = Color(pixelHex: palette.line)

        content
            .padding(padding)
            .background {
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
                    let cell: CGFloat = 2
                    let columns = Int(ceil(size.width / cell))
                    let rows = Int(ceil(size.height / cell))
                    for row in 0..<rows {
                        for column in 0..<columns where (column + row) % 2 == 0 {
                            let x = CGFloat(column) * cell
                            let y = CGFloat(row) * cell
                            let width = min(cell, size.width - x)
                            let height = min(cell, size.height - y)
                            guard width > 0, height > 0 else { continue }
                            context.fill(
                                Path(CGRect(x: x, y: y, width: width, height: height)),
                                with: .color(fill)
                            )
                        }
                    }
                }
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
