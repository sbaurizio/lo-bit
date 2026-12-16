// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelIcon: View {
    private let name: PixelIconName
    private let size: CGFloat
    private let color: Color?

    init(_ name: PixelIconName, size: CGFloat = 32, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelIcons.rows(for: name)
        Canvas { context, canvasSize in
            let cell = canvasSize.width / 16
            for (rowIndex, row) in rows.enumerated() {
                let cells = Array(row)
                var column = 0
                while column < cells.count {
                    guard cells[column] == "x" else {
                        column += 1
                        continue
                    }
                    let start = column
                    while column < cells.count && cells[column] == "x" {
                        column += 1
                    }
                    let rect = CGRect(
                        x: CGFloat(start) * cell,
                        y: CGFloat(rowIndex) * cell,
                        width: CGFloat(column - start) * cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(fill))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
