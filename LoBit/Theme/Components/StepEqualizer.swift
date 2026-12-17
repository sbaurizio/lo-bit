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
    /// Measured 0...1 band levels, ordered low → high. Empty when no meter feeds this equalizer.
    private let levels: [CGFloat]
    /// True while `levels` are arriving from the live audio engine.
    private let hasLiveLevels: Bool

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
        self.levels = []
        self.hasLiveLevels = false
    }

    /// Real-audio initializer: the bars follow `levels` while `isLive` is true and motion is allowed.
    /// When no levels arrive (or `isLive` is false) it falls back to the stepped demo pattern;
    /// with reduce motion on it stays static like the plain initializer.
    init(
        isActive: Bool,
        bars: Int = 3,
        barWidth: CGFloat = 4,
        maxHeight: CGFloat = 16,
        levels: [CGFloat],
        isLive: Bool = true
    ) {
        self.isActive = isActive
        self.bars = bars
        self.barWidth = barWidth
        self.maxHeight = maxHeight
        self.levels = levels
        self.hasLiveLevels = isLive
    }

    var body: some View {
        let store = ThemeStore.shared
        let color = Color(pixelHex: store.palette.accent2)
        let isStatic = !isActive || store.reduceMotion || systemReduceMotion
        let measured: [CGFloat] = (!isStatic && hasLiveLevels) ? foldedLevels() : []

        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / 0.2)
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<max(bars, 0), id: \.self) { index in
                    barView(
                        index: index,
                        tick: tick,
                        isStatic: isStatic,
                        measured: index < measured.count ? measured[index] : nil,
                        color: color
                    )
                }
            }
            .frame(height: maxHeight, alignment: .bottom)
        }
    }

    private func barView(index: Int, tick: Int, isStatic: Bool, measured: CGFloat?, color: Color) -> some View {
        let fraction: CGFloat
        if isStatic {
            fraction = Self.staticTable[index % Self.staticTable.count]
        } else if let measured {
            fraction = measured
        } else {
            let count = Self.stepTable.count
            let tableIndex = ((tick + index) % count + count) % count
            fraction = Self.stepTable[tableIndex]
        }
        return Rectangle()
            .fill(color)
            .frame(width: barWidth, height: max(2, maxHeight * fraction))
    }

    /// Folds the measured bands (or spreads them) onto this equalizer's bar count, in pixel steps.
    private func foldedLevels() -> [CGFloat] {
        guard bars > 0, !levels.isEmpty else { return [] }
        let clamped = levels.map { min(max($0, 0), 1) }
        if clamped.count == bars {
            return clamped.map { Self.quantized($0) }
        }
        if clamped.count > bars {
            return (0..<bars).map { bar in
                let lower = bar * clamped.count / bars
                let upper = max(lower + 1, (bar + 1) * clamped.count / bars)
                let slice = clamped[lower..<min(upper, clamped.count)]
                return Self.quantized(slice.max() ?? 0)
            }
        }
        if clamped.count == 1 {
            return Array(repeating: Self.quantized(clamped[0]), count: bars)
        }
        return (0..<bars).map { bar in
            let position = CGFloat(bar) * CGFloat(clamped.count - 1) / CGFloat(bars - 1)
            let lowIndex = Int(position.rounded(.down))
            let highIndex = min(lowIndex + 1, clamped.count - 1)
            let blend = position - CGFloat(lowIndex)
            let value = clamped[lowIndex] + (clamped[highIndex] - clamped[lowIndex]) * blend
            return Self.quantized(value)
        }
    }

    /// Pixel-style steps so real levels keep the stepped look of the equalizer.
    private nonisolated static func quantized(_ value: CGFloat) -> CGFloat {
        let clamped = min(max(value, 0), 1)
        let steps: CGFloat = 8
        return (clamped * steps).rounded() / steps
    }
}
