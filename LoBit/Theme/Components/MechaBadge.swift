// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

/// The 16x13 mecha unit badge drawn with a Canvas, one rectangle per filled pixel.
struct MechaBadge: View {
    private let size: CGFloat

    init(size: CGFloat = 24) {
        self.size = size
    }

    var body: some View {
        let colors: [Character: Color] = MechaBadgeData.colors.mapValues { hex in
            Color(pixelHex: String(format: "#%06x", hex))
        }
        Canvas { context, size in
            let cell = size.width / 16
            for (rowIndex, row) in MechaBadgeData.rows.enumerated() {
                for (column, character) in row.enumerated() {
                    guard let color = colors[character] else { continue }
                    let rect = CGRect(
                        x: CGFloat(column) * cell,
                        y: CGFloat(rowIndex) * cell,
                        width: cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size * 13 / 16)
        .accessibilityHidden(true)
    }
}
