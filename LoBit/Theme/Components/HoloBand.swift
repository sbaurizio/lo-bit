// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

/// Holographic sweep band drawn across artwork. Hidden when motion is reduced.
struct HoloBand: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let highlight = Color(pixelHex: store.palette.hi).opacity(0.14)

        if motionAllowed {
            TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
                let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.2)
                let step = ((tick % 16) + 16) % 16
                Canvas { context, size in
                    let bandWidth: CGFloat = 24
                    let height = size.height
                    let skew = CGFloat(tan(-20.0 * Double.pi / 180.0))
                    let left = -40 + CGFloat(step) / 16 * (size.width + 80)
                    let topX = left - skew * height / 2
                    let bottomX = left + skew * height / 2
                    var path = Path()
                    path.move(to: CGPoint(x: topX, y: 0))
                    path.addLine(to: CGPoint(x: topX + bandWidth, y: 0))
                    path.addLine(to: CGPoint(x: bottomX + bandWidth, y: height))
                    path.addLine(to: CGPoint(x: bottomX, y: height))
                    path.closeSubpath()
                    context.fill(path, with: .color(highlight))
                }
            }
            .allowsHitTesting(false)
            .clipped()
        }
    }
}
