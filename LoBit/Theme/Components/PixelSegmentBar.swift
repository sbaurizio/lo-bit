// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelSegmentBar: View {
    private let value: Double
    private let segments: Int
    private let height: CGFloat
    private let gap: CGFloat
    private let showsHead: Bool

    init(
        value: Double,
        segments: Int = 30,
        height: CGFloat = 12,
        gap: CGFloat = 2,
        showsHead: Bool = true
    ) {
        self.value = value
        self.segments = segments
        self.height = height
        self.gap = gap
        self.showsHead = showsHead
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let count = max(segments, 0)
        let clamped = min(max(value, 0), 1)
        let filledCount = Int(clamped * Double(count))

        HStack(spacing: gap) {
            ForEach(0..<count, id: \.self) { index in
                Rectangle()
                    .fill(
                        segmentColor(
                            index: index,
                            filledCount: filledCount,
                            clamped: clamped,
                            palette: palette
                        )
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func segmentColor(
        index: Int,
        filledCount: Int,
        clamped: Double,
        palette: PixelPalette
    ) -> Color {
        if showsHead && clamped < 1 && index == filledCount {
            return Color(pixelHex: palette.accent2)
        }
        if index < filledCount {
            return Color(pixelHex: palette.accent)
        }
        return Color(pixelHex: palette.bg2)
    }
}
