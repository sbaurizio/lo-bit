// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

struct ScanlineOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let accent = Color(pixelHex: store.palette.accent)
        let lineColor = Color.black.opacity(0.22)
        let bandColor = accent.opacity(0.06)

        TimelineView(.periodic(from: .now, by: 0.15)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.15)
            let step = ((tick % 40) + 40) % 40
            Canvas { context, size in
                var y: CGFloat = 0
                while y < size.height {
                    context.fill(
                        Path(CGRect(x: 0, y: y, width: size.width, height: 2)),
                        with: .color(lineColor)
                    )
                    y += 4
                }
                if motionAllowed {
                    let bandHeight: CGFloat = 40
                    let progress = CGFloat(step) / 40
                    let bandY = progress * (size.height + bandHeight) - bandHeight
                    context.fill(
                        Path(CGRect(x: 0, y: bandY, width: size.width, height: bandHeight)),
                        with: .color(bandColor)
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func pixelScanlines() -> some View {
        overlay {
            ScanlineOverlay()
        }
    }
}
