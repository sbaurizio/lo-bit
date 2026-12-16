// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

struct StepEqualizer: View {
    private let isActive: Bool
    private let bars: Int
    private let barWidth: CGFloat
    private let maxHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private nonisolated static let stepTable: [CGFloat] = [
        0.35, 0.85, 0.55, 1.0, 0.45, 0.75, 0.3, 0.9
    ]
    private nonisolated static let staticTable: [CGFloat] = [
        0.45, 0.75, 0.55
    ]

    init(isActive: Bool, bars: Int = 3, barWidth: CGFloat = 4, maxHeight: CGFloat = 16) {
        self.isActive = isActive
        self.bars = bars
        self.barWidth = barWidth
        self.maxHeight = maxHeight
    }

    var body: some View {
        let store = ThemeStore.shared
        let color = Color(pixelHex: store.palette.accent2)
        let isStatic = !isActive || store.reduceMotion || systemReduceMotion

        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / 0.2)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<max(bars, 0), id: \.self) { index in
                    barView(index: index, tick: tick, isStatic: isStatic, color: color)
                }
            }
            .frame(height: maxHeight, alignment: .bottom)
        }
    }

    private func barView(index: Int, tick: Int, isStatic: Bool, color: Color) -> some View {
        let fraction: CGFloat
        if isStatic {
            fraction = Self.staticTable[index % Self.staticTable.count]
        } else {
            let count = Self.stepTable.count
            let tableIndex = ((tick + index) % count + count) % count
            fraction = Self.stepTable[tableIndex]
        }
        return Rectangle()
            .fill(color)
            .frame(width: barWidth, height: max(2, maxHeight * fraction))
    }
}
