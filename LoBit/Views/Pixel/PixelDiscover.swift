// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import CoreGraphics
import Foundation
import OSLog
import SwiftSonic
import SwiftUI

// MARK: - Generated pixel art (original, code-drawn, from prototype 09)

/// 16x16 glyphs added by prototype 09 that are not part of the shared `PixelIcons` set yet.
nonisolated enum PixelDiscoverGlyphName: Sendable {
    case antenna
    case arrowUpRight
    case arrowRightCircle
    case playCircle
    case waveformCircle
    case warningTriangle
    case lockCircle

    static func rows(for name: PixelDiscoverGlyphName) -> [String] {
        switch name {
        case .antenna:
            return [
                "................",
                ".......xx.......",
                "......xxxx......",
                ".......xx.......",
                "...x...xx...x...",
                "..x....xx....x..",
                ".x.....xx.....x.",
                "x..x...xx...x..x",
                ".x.....xx.....x.",
                "..x....xx....x..",
                "...x...xx...x...",
                "......xxxx......",
                ".....xx..xx.....",
                "....xx....xx....",
                "................",
                "................",
            ]
        case .arrowUpRight:
            return [
                "................",
                "........xxxxxx..",
                "........xxxxxx..",
                "............xx..",
                "...........xxx..",
                "..........xxxx..",
                ".........xx.xx..",
                "........xx......",
                ".......xx.......",
                "......xx........",
                ".....xx.........",
                "....xx..........",
                "...xx...........",
                "..xx............",
                "................",
                "................",
            ]
        case .arrowRightCircle:
            return [
                "................",
                "....xxxxxxxx....",
                "...xxxxxxxxxx...",
                "..xxx......xxx..",
                ".xxx...x....xxx.",
                ".xx.....x....xx.",
                ".xx......x...xx.",
                ".xx.xxxxxxxx.xx.",
                ".xx.xxxxxxxx.xx.",
                ".xx......x...xx.",
                ".xx.....x....xx.",
                ".xxx...x....xxx.",
                "..xxx......xxx..",
                "...xxxxxxxxxx...",
                "....xxxxxxxx....",
                "................",
            ]
        case .playCircle:
            return [
                "................",
                "....xxxxxxxx....",
                "...xxxxxxxxxx...",
                "..xxx......xxx..",
                ".xxx........xxx.",
                ".xx...x......xx.",
                ".xx...xx.....xx.",
                ".xx...xxx....xx.",
                ".xx...xxx....xx.",
                ".xx...xx.....xx.",
                ".xx...x......xx.",
                ".xxx........xxx.",
                "..xxx......xxx..",
                "...xxxxxxxxxx...",
                "....xxxxxxxx....",
                "................",
            ]
        case .waveformCircle:
            return [
                "................",
                "....xxxxxxxx....",
                "...xxxxxxxxxx...",
                "..xxx......xxx..",
                ".xxx...x....xxx.",
                ".xx...xxx....xx.",
                ".xx..xxxxx...xx.",
                ".xx.xxxxxxx..xx.",
                ".xx.xxxxxxx..xx.",
                ".xx..xxxxx...xx.",
                ".xx...xxx....xx.",
                ".xxx...x....xxx.",
                "..xxx......xxx..",
                "...xxxxxxxxxx...",
                "....xxxxxxxx....",
                "................",
            ]
        case .warningTriangle:
            return [
                "................",
                "................",
                ".......xxx......",
                ".......xxx......",
                "......xx.xx.....",
                "......xx.xx.....",
                ".....xxxx.xx....",
                ".....xxxx.xx....",
                "....xx.xx..xx...",
                "....xx.xx..xx...",
                "...xx..xx...xx..",
                "...xx.......xx..",
                "..xx...xx....xx.",
                "..xxxxxxxxxxxxx.",
                "..xxxxxxxxxxxxx.",
                "................",
            ]
        case .lockCircle:
            return [
                "................",
                "....xxxxxxxx....",
                "...xxx....xxx...",
                "..xx........xx..",
                ".xx...x..x...xx.",
                ".xx..xxxxxx..xx.",
                ".x...xxxxxx...x.",
                ".x............x.",
                ".x..xxxxxxxx..x.",
                ".x..xxxxxxxx..x.",
                ".xx.xxxxxxxx.xx.",
                ".xx.xxxxxxxx.xx.",
                "..xxxxxxxxxxxx..",
                "...xxx....xxx...",
                "....xxxxxxxx....",
                "................",
            ]
        }
    }
}

struct PixelDiscoverGlyph: View {
    let name: PixelDiscoverGlyphName
    let size: CGFloat
    let color: Color

    init(_ name: PixelDiscoverGlyphName, size: CGFloat = 32, color: Color) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let rows = PixelDiscoverGlyphName.rows(for: name)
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
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Pixel art cache

private nonisolated struct PixelDiscoverRaster {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        for index in stride(from: 3, to: buffer.count, by: 4) {
            buffer[index] = 255
        }
        self.pixels = buffer
    }

    mutating func set(_ x: Int, _ y: Int, _ color: PixelRGB) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        let index = (y * width + x) * 4
        pixels[index] = color.r
        pixels[index + 1] = color.g
        pixels[index + 2] = color.b
        pixels[index + 3] = 255
    }

    mutating func blend(_ x: Int, _ y: Int, _ color: PixelRGB, alpha: Double) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        let index = (y * width + x) * 4
        let inverse = 1.0 - alpha
        func mix(_ old: UInt8, _ new: UInt8) -> UInt8 {
            let value = Double(old) * inverse + Double(new) * alpha
            return UInt8(max(0, min(255, value.rounded())))
        }
        pixels[index] = mix(pixels[index], color.r)
        pixels[index + 1] = mix(pixels[index + 1], color.g)
        pixels[index + 2] = mix(pixels[index + 2], color.b)
        pixels[index + 3] = 255
    }

    func makeImage() -> CGImage? {
        let bytesPerRow = width * 4
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        var data = pixels
        return data.withUnsafeMutableBytes { raw -> CGImage? in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return nil }
            return context.makeImage()
        }
    }
}

@MainActor
private enum PixelDiscoverArtCache {
    private static var moodImages: [String: CGImage] = [:]
    private static var wrappedImages: [Int: CGImage] = [:]
    private static var fallbackImage: CGImage?

    private static let bayer: [[Int]] = [
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5],
    ]

    private static func rgb(_ hex: String) -> PixelRGB {
        PixelRGB(hex: hex) ?? PixelRGB(r: 255, g: 0, b: 255)
    }

    private static func ditherIndex(x: Int, y: Int, width: Int, height: Int, xWeight: Double, yWeight: Double) -> Int {
        let maxX = Double(max(width - 1, 1))
        let maxY = Double(max(height - 1, 1))
        let t = (Double(x) / maxX) * xWeight + (Double(y) / maxY) * yWeight
        let value = t * 2.0
        let threshold = Double(bayer[y % 4][x % 4]) / 16.0
        var index = Int(floor(value))
        if value - Double(index) > threshold {
            index += 1
        }
        return max(0, min(2, index))
    }

    // MARK: Mood covers

    private static let moodPalettes: [String: [String]] = [
        "night": ["#080b20", "#1a2463", "#3fd9ff"],
        "energetic": ["#3b2fc4", "#ff3fb4", "#ffd84a"],
        "workout": ["#7b3fe4", "#ff3fb4", "#ff8a3d"],
        "chill": ["#0b1240", "#1fd6b0", "#35e6ff"],
        "focus": ["#120a3a", "#3fd9ff", "#b8f24b"],
    ]

    private static let moodIcons: [String: [String]] = [
        "night": [
            "................", "................", ".....xxxxxx.....", "...xxxxxxxx.....", "..xxxxxx........",
            "..xxxxx.........", ".xxxxxx.........", ".xxxxx..........", ".xxxxx..........", ".xxxxxx.........",
            "..xxxxx.........", "..xxxxxx........", "...xxxxxxx......", ".....xxxxxxxx...", ".......xxxxx....", "................",
        ],
        "energetic": [
            "................", "........xxxx....", ".......xxxx.....", "......xxxx......", ".....xxxx.......",
            "....xxxx........", "...xxxxxxxxx....", "..xxxxxxxxxx....", ".......xxxx.....", "......xxxx......",
            ".....xxxx.......", "....xxxx........", "...xxxx.........", "..xxx...........", "................", "................",
        ],
        "workout": [
            "................", ".......xxx......", "......xxxxx.....", "......xxxxx.....", ".......xxx......",
            "......xxxx......", ".....xxxxxx.....", "....xxxxxxxx....", "..xxxx.xxxx.....", ".xxx....xxx.....",
            ".......xxxx.....", "......xx.xxx....", ".....xx...xx....", "....xx.....x....", "...xx...........", "................",
        ],
        "chill": [
            "................", "..........xxxx..", "........xxxxxx..", "......xxxxxxx...", ".....xxxxxxx....",
            "....xxxxxxx.....", "...xxxxxxx......", "..xxxxxxx.......", ".xxxxxxx........", ".xxxxxx.........",
            ".xxxxx..........", "..xxx...........", "...x............", "..x.............", ".x..............", "................",
        ],
        "focus": [
            "................", "................", "....xxxxxxxx....", "..xx........xx..", ".xx..........xx.",
            ".xx..........xx.", "xx............xx", "xx............xx", "xx............xx", "xxx..........xxx",
            "xxxx........xxxx", "xxxx........xxxx", "xxxx........xxxx", ".xx..........xx.", "................", "................",
        ],
    ]

    static func moodImage(for mood: Mood) -> CGImage? {
        let key = mood.rawValue
        if let cached = moodImages[key] { return cached }

        let size = 48
        let palette = (moodPalettes[key] ?? moodPalettes["night"] ?? []).map { rgb($0) }
        let icon = moodIcons[key] ?? moodIcons["night"] ?? []
        var raster = PixelDiscoverRaster(width: size, height: size)

        for y in 0..<size {
            for x in 0..<size {
                let index = ditherIndex(x: x, y: y, width: size, height: size, xWeight: 0.45, yWeight: 0.55)
                let color = palette.indices.contains(index) ? palette[index] : rgb("#080b20")
                raster.set(x, y, color)
            }
        }

        let shadow = rgb("#080b20")
        let foreground = rgb("#e6fbff")
        let shadowAlpha = 136.0 / 255.0
        for (rowIndex, row) in icon.enumerated() {
            let cells = Array(row)
            for (columnIndex, cell) in cells.enumerated() where cell == "x" {
                for dy in 0..<2 {
                    for dx in 0..<2 {
                        raster.blend(9 + columnIndex * 2 + dx, 9 + rowIndex * 2 + dy, shadow, alpha: shadowAlpha)
                    }
                }
            }
        }
        for (rowIndex, row) in icon.enumerated() {
            let cells = Array(row)
            for (columnIndex, cell) in cells.enumerated() where cell == "x" {
                for dy in 0..<2 {
                    for dx in 0..<2 {
                        raster.set(8 + columnIndex * 2 + dx, 8 + rowIndex * 2 + dy, foreground)
                    }
                }
            }
        }

        let image = raster.makeImage()
        if let image { moodImages[key] = image }
        return image
    }

    // MARK: Wrapped covers

    private static let wrappedPalettes: [[String]] = [
        ["#FF8C42", "#C62828", "#F9A825"],
        ["#AB47BC", "#EC407A", "#283593"],
        ["#6C47F5", "#3F1FAF", "#9F86FA"],
        ["#00BCD4", "#009688", "#2979FF"],
        ["#2E7D32", "#F9A825", "#80CBC4"],
        ["#1A237E", "#6A1BA9", "#0D47A1"],
        ["#FF6B6B", "#E91E63", "#FF7043"],
        ["#607D8B", "#5C6BC0", "#283593"],
    ]

    private static func wrappedPalette(for year: Int) -> [PixelRGB] {
        let raw = year == 0 ? 2026 : year
        let index = ((raw % 8) + 8) % 8
        let palettes = wrappedPalettes
        let hexes = palettes.indices.contains(index) ? palettes[index] : palettes[2]
        return hexes.map { rgb($0) }
    }

    private static func mulberry32(seed: Int) -> () -> Double {
        var state = UInt32(truncatingIfNeeded: seed)
        return {
            state = state &+ 0x6D2B79F5
            var t = (state ^ (state >> 15)) &* (1 | state)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4294967296.0
        }
    }

    static func wrappedImage(for year: Int) -> CGImage? {
        if let cached = wrappedImages[year] { return cached }

        let width = 48
        let height = 56
        let palette = wrappedPalette(for: year)
        var raster = PixelDiscoverRaster(width: width, height: height)

        for y in 0..<height {
            for x in 0..<width {
                let index = ditherIndex(x: x, y: y, width: width, height: height, xWeight: 0.42, yWeight: 0.58)
                let color = palette.indices.contains(index) ? palette[index] : rgb("#6C47F5")
                raster.set(x, y, color)
            }
        }

        let random = mulberry32(seed: year == 0 ? 2026 : year)
        let sparkle = rgb("#ffffff")
        for _ in 0..<7 {
            let sx = Int(floor(random() * Double(width - 4))) + 2
            let sy = Int(floor(random() * Double(height - 22))) + 2
            raster.blend(sx, sy, sparkle, alpha: 0x66 / 255.0)
        }

        let image = raster.makeImage()
        if let image { wrappedImages[year] = image }
        return image
    }

    // MARK: Radio fallback

    static func radioFallbackImage() -> CGImage? {
        if let cached = fallbackImage { return cached }

        let width = 48
        let height = 56
        let first = rgb("#2979FF")
        let second = rgb("#009688")
        var raster = PixelDiscoverRaster(width: width, height: height)

        for y in 0..<height {
            for x in 0..<width {
                let t = (Double(x) / Double(width - 1)) * 0.5 + (Double(y) / Double(height - 1)) * 0.5
                let threshold = Double(bayer[y % 4][x % 4]) / 16.0
                raster.set(x, y, t > threshold ? second : first)
            }
        }

        let antennaRows = PixelDiscoverGlyphName.rows(for: .antenna)
        let antennaColor = rgb("#ffffff")
        let antennaAlpha = 0x40 / 255.0
        for (rowIndex, row) in antennaRows.enumerated() {
            let cells = Array(row)
            for (columnIndex, cell) in cells.enumerated() where cell == "x" {
                for dy in 0..<2 {
                    for dx in 0..<2 {
                        raster.blend(8 + columnIndex * 2 + dx, 12 + rowIndex * 2 + dy, antennaColor, alpha: antennaAlpha)
                    }
                }
            }
        }

        let image = raster.makeImage()
        if let image { fallbackImage = image }
        return image
    }
}

// MARK: - Shared building blocks

/// Section header with an optional trailing text accessory ("See all"): uppercase accent label,
/// dashed rule and a plain text button, vertically aligned with the label.
struct PixelDiscoverSectionHeaderRow<Accessory: View>: View {
    private let title: LocalizedStringKey
    private let accessory: Accessory

    init(_ title: LocalizedStringKey, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.accessory = accessory()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            PixelSectionHeader(title)
            accessory
                .padding(.top, 6)
        }
    }
}

/// Uppercase accent pixel label used for the trailing "See all" buttons and links.
struct PixelDiscoverTextLinkLabel: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)
        Text(title)
            .pixelFont(.label)
            .foregroundStyle(accent)
            .textCase(.uppercase)
            .lineLimit(1)
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
    }
}

/// Terminal cell of the Fresh Releases carousel: checkered box with arrow and "See all",
/// plus the past-90-days caption underneath.
struct PixelDiscoverSeeAllCell: View {
    let onSeeAll: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)

        Button(action: onSeeAll) {
            VStack(alignment: .leading, spacing: 0) {
                PixelPanel(padding: 0) {
                    VStack(spacing: 8) {
                        PixelDiscoverGlyph(.arrowRightCircle, size: 40, color: accent)
                        Text("See all")
                            .pixelFont(.body)
                            .foregroundStyle(accent)
                            .lineLimit(1)
                    }
                    .frame(width: 140, height: 140)
                }
                Text("Past 90 days")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .padding(.top, 4)
            }
            .frame(width: 140, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

nonisolated enum PixelDiscoverFreshPlaceholderIcon: Sendable {
    case waveformCircle
    case note
}

/// Placeholder shown at the bottom of the Fresh Releases section when ListenBrainz is off or
/// there are no releases in the past 7 days.
struct PixelDiscoverFreshPlaceholder: View {
    let icon: PixelDiscoverFreshPlaceholderIcon
    let message: LocalizedStringKey

    var body: some View {
        let dim = Color(pixelHex: ThemeStore.shared.palette.dim)
        VStack(spacing: 10) {
            Group {
                switch icon {
                case .waveformCircle:
                    PixelDiscoverGlyph(.waveformCircle, size: 40, color: dim)
                case .note:
                    PixelIcon(.note, size: 40, color: dim)
                }
            }
            Text(message)
                .pixelFont(.label)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(1)
                .frame(maxWidth: 310)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 168)
    }
}

/// Static pixel skeleton card row used by Discover while sections are loading.
struct PixelDiscoverSkeletonScroll: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let fill = Color(pixelHex: palette.bg2)
        let border = Color(pixelHex: palette.line)

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 6) {
                        Rectangle()
                            .fill(fill)
                            .frame(width: 140, height: 140)
                            .overlay {
                                Rectangle()
                                    .strokeBorder(border, lineWidth: 2)
                            }
                        Rectangle()
                            .fill(fill)
                            .frame(width: 110, height: 14)
                        Rectangle()
                            .fill(fill)
                            .frame(width: 80, height: 10)
                    }
                    .frame(width: 140, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 10)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Checkered error panel with accent2 border, warning glyph, message and Retry button.
struct PixelDiscoverErrorBanner: View {
    let message: String?
    let onRetry: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let dim = Color(pixelHex: palette.dim)

        PixelPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    PixelDiscoverGlyph(.warningTriangle, size: 28, color: accent2)
                    Text("Unable to load Discover")
                        .pixelFont(.body)
                        .foregroundStyle(accent2)
                        .lineLimit(1)
                }
                if let message {
                    Text(message)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                Button(action: onRetry) {
                    Text("Retry")
                }
                .buttonStyle(.pixel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            PixelClippedRectangle()
                .stroke(accent2, lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
        .pixelReadableWidth()
    }
}

/// Back navigation row used at the top of pushed pixel screens: accent chevron + body label.
struct PixelDiscoverNavRow: View {
    let title: LocalizedStringKey
    let onBack: () -> Void

    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)
        HStack {
            Button(action: onBack) {
                HStack(spacing: 4) {
                    PixelIcon(.chevronLeft, size: 24, color: accent)
                    Text(title)
                        .pixelFont(.body)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                .padding(.trailing, 6)
                .frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .frame(height: 44)
    }
}

/// 3x3 stepped pixel spinner (prototype `.spinner`), static with reduce motion.
struct PixelDiscoverSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private nonisolated static let delays: [[Int]] = [
        [0, 1, 2],
        [7, -1, 3],
        [6, 5, 4],
    ]

    var body: some View {
        let isStatic = ThemeStore.shared.reduceMotion || systemReduceMotion
        Group {
            if isStatic {
                grid(time: nil)
            } else {
                TimelineView(.periodic(from: .now, by: 0.05)) { timeline in
                    grid(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }

    private func grid(time: TimeInterval?) -> some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)
        return VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        let delay = Self.delays[row][column]
                        Rectangle()
                            .fill(accent)
                            .frame(width: 10, height: 10)
                            .opacity(delay < 0 ? 0 : opacity(time: time, delay: delay))
                    }
                }
            }
        }
    }

    private func opacity(time: TimeInterval?, delay: Int) -> Double {
        guard let time else { return 0.55 }
        let cycle = 0.9
        let shifted = time + Double(delay) * 0.1125
        let remainder = shifted.truncatingRemainder(dividingBy: cycle)
        let phase = (remainder < 0 ? remainder + cycle : remainder) / cycle
        let step = min(3, max(0, Int(floor(phase * 4))))
        return [1.0, 0.7, 0.4, 0.18][step]
    }
}

/// Centered pixel empty state: large dim icon, pixel title with accent2 shadow and hint.
struct PixelDiscoverEmptyState: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: 12) {
            PixelIcon(icon, size: 56, color: dim)
            Text(title)
                .pixelFont(.title)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
            Text(message)
                .pixelFont(.label)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 286)
        }
        .padding(.top, 44)
        .padding(.horizontal, 12)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Pixel covers

/// Pixelated cover for a fresh release (external URL, loaded through `ExternalArtworkCache`),
/// framed like `PixelCoverArt`. Size it with `.frame` or `.aspectRatio(1, contentMode: .fit)`.
struct PixelDiscoverExternalCover: View {
    let url: URL?

    @Environment(\.appContainer) private var container
    @State private var image: CGImage?

    var body: some View {
        PixelatedImage(cgImage: image, respectsOriginalCovers: true)
            .padding(2)
            .background(Color(pixelHex: ThemeStore.shared.palette.line))
            .clipShape(PixelClippedRectangle())
            .task(id: url) {
                image = nil
                guard let url else { return }
                let loaded = await container?.externalArtworkCache.image(for: url)
                guard !Task.isCancelled, let loaded else { return }
                image = Self.cgImage(from: loaded)
            }
            .accessibilityHidden(true)
    }

    private static func cgImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}

/// Palette-dithered square art for a Mood, generated from prototype 09's original mood art.
struct PixelDiscoverMoodCover: View {
    let mood: Mood

    var body: some View {
        let line = Color(pixelHex: ThemeStore.shared.palette.line)
        Group {
            if let image = PixelDiscoverArtCache.moodImage(for: mood) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(1, contentMode: .fit)
            } else {
                Color(pixelHex: ThemeStore.shared.palette.bg2)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .padding(2)
        .background(line)
        .clipShape(PixelClippedRectangle())
        .accessibilityHidden(true)
    }
}

/// Server cover art for the radio cards, rendered pixelated and square so the parent can crop it
/// to the card's 140x160 frame.
private struct PixelDiscoverServerCover: View {
    let coverArtId: String?

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var image: CGImage?

    var body: some View {
        PixelatedImage(cgImage: image, respectsOriginalCovers: true)
            .task(id: coverArtId) {
                guard let coverArtId, !coverArtId.isEmpty else {
                    image = nil
                    return
                }
                if let cached = artworkImageCache.cached(for: coverArtId, tier: .thumb) {
                    image = Self.cgImage(from: cached)
                    return
                }
                let loaded = await artworkImageCache.load(coverArtId: coverArtId, tier: .thumb)
                guard !Task.isCancelled else { return }
                image = loaded.flatMap(Self.cgImage(from:))
            }
            .accessibilityHidden(true)
    }

    private static func cgImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}

// MARK: - Discover sections

/// 140-pt album card for Discover's Recently Played / Most Played rows (prototype `.fr-card`).
/// Keeps the album context menu and cover preload of `AlbumCard`.
struct PixelDiscoverAlbumCard: View {
    let album: AlbumID3

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 0) {
            PixelCoverArt(coverArtId: album.coverArt ?? album.id)
                .aspectRatio(1, contentMode: .fit)

            Text(album.name)
                .pixelFont(.label)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)

            if let artist = album.artist {
                Text(artist)
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 140, alignment: .leading)
        .task(id: album.id) {
            coverImage = await artworkImageCache.load(coverArtId: album.coverArt ?? album.id)
        }
        .lazyCollectionContextMenu(
            itemType: .album,
            itemId: album.id,
            displayName: album.name,
            displaySubtitle: album.artist ?? "",
            coverArtId: album.coverArt,
            coverImage: coverImage,
            favoriteType: .album,
            songLoader: {
                guard let c = container else { return [] }
                let loaded = try await c.libraryService.album(id: album.id)
                return (loaded.song ?? []).map { DisplayableSong(from: $0, isDownloaded: false) }
            }
        )
    }
}

/// Discover album carousel section (Recently Played / Most Played): pixel section header,
/// loading skeleton, empty message or horizontally scrolling pixel album cards.
struct PixelDiscoverAlbumSection: View {
    let title: LocalizedStringKey
    let albums: [AlbumID3]
    let isLoading: Bool
    let emptyMessage: LocalizedStringKey
    let namespace: Namespace.ID

    @Environment(ArtworkImageCache.self) private var artworkImageCache

    var body: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader(title)
                .padding(.horizontal, 16)

            if isLoading {
                PixelDiscoverSkeletonScroll()
            } else if albums.isEmpty {
                Text(emptyMessage)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(albums, id: \.id) { album in
                            NavigationLink {
                                AlbumDetailView(
                                    album: album,
                                    zoomSourceId: album.id,
                                    zoomNamespace: namespace,
                                    initialCoverImage: artworkImageCache.cachedImage(for: album.coverArt ?? album.id)
                                )
                            } label: {
                                PixelDiscoverAlbumCard(album: album)
                                    .loBitMatchedTransitionSource(id: album.id, in: namespace)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                }
            }
        }
        .pixelReadableWidth()
    }
}

/// Smart Shuffle section: section header and a tappable checkered panel with icon, title,
/// subtitle and chevron.
struct PixelDiscoverSmartShuffleSection: View {
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Smart Shuffle")
                .padding(.horizontal, 16)

            Button(action: action) {
                PixelPanel(padding: 0) {
                    HStack(spacing: 12) {
                        PixelIcon(isActive ? .sparkles : .shuffle, size: 32, color: accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(isActive ? "Exit Smart Shuffle" : "Rediscover Your Library")
                                .pixelFont(.body)
                                .foregroundStyle(text)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text("A random mix from your library")
                                .pixelFont(.label)
                                .foregroundStyle(dim)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        PixelIcon(.chevronRight, size: 24, color: dim)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
        }
        .pixelReadableWidth()
    }
}

// MARK: - Wrapped cards

/// Pixel Wrapped card body (prototype `.wrap-card`): dithered year art, title and subtitle
/// bottom-left, checkered panel border with clipped corners.
private struct PixelDiscoverWrappedArt: View {
    let year: Int
    let title: String
    let subtitle: String
    let isMonth: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        PixelPanel(padding: 0) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let image = PixelDiscoverArtCache.wrappedImage(for: year) {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.none)
                    } else {
                        Color(pixelHex: palette.bg2)
                    }
                }
                .frame(width: 140, height: 160)
                .clipped()

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .pixelFont(isMonth ? .body : .title)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(verbatim: subtitle)
                        .pixelFont(.caption)
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(1)
                }
                .shadow(color: .black.opacity(0.6), radius: 0, x: 2, y: 2)
                .padding(.leading, 10)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            .frame(width: 140, height: 160)
        }
    }
}

/// Pixel counterpart of `WrappedYearlyCard`: opens the yearly playlist and, when the story is
/// available, offers the play button that presents `WrappedStoryPlayerView`.
struct PixelDiscoverWrappedYearCard: View {
    let playlist: WrappedYearlyPlaylist

    @State private var showStoryPlayer = false

    private var storyAvailable: Bool {
        WrappedStoryAvailability.isStoryAvailable(forYear: playlist.year)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            NavigationLink {
                PlaylistDetailView(
                    playlistId: playlist.id,
                    name: playlist.name,
                    coverArtId: playlist.coverArtId
                )
            } label: {
                PixelDiscoverWrappedArt(
                    year: playlist.year,
                    title: String(playlist.year),
                    subtitle: String(localized: "Wrapped"),
                    isMonth: false
                )
            }
            .buttonStyle(.plain)

            if storyAvailable {
                Button {
                    showStoryPlayer = true
                } label: {
                    PixelDiscoverGlyph(.playCircle, size: 28, color: .white)
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play Wrapped story")
            }
        }
        .frame(width: 140, height: 160)
        .loBitFullScreenCover(isPresented: $showStoryPlayer) {
            WrappedStoryPlayerView(year: playlist.year)
        }
    }
}

/// Pixel counterpart of `WrappedCurrentYearCard`: locked until the story unlocks; shows the
/// play glyph when unlocked.
struct PixelDiscoverWrappedCurrentYearCard: View {
    let year: Int

    @State private var showStoryPlayer = false

    private var isUnlocked: Bool {
        WrappedStoryAvailability.isStoryAvailable(forYear: year)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            PixelDiscoverWrappedArt(
                year: year,
                title: String(year),
                subtitle: String(localized: "Wrapped"),
                isMonth: false
            )

            Button {
                guard isUnlocked else { return }
                showStoryPlayer = true
            } label: {
                Group {
                    if isUnlocked {
                        PixelDiscoverGlyph(.playCircle, size: 28, color: .white)
                    } else {
                        PixelDiscoverGlyph(.lockCircle, size: 28, color: .white)
                    }
                }
                .padding(8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isUnlocked ? 1.0 : 0.45)
            .accessibilityLabel(isUnlocked ? "Play Wrapped story" : "Wrapped story locked")
        }
        .frame(width: 140, height: 160)
        .loBitFullScreenCover(isPresented: $showStoryPlayer) {
            WrappedStoryPlayerView(year: year)
        }
    }
}

/// Pixel counterpart of `WrappedRecapMonthCard`: opens the monthly (or yearly) Wrapped view.
struct PixelDiscoverWrappedRecapMonthCard: View {
    let period: WrappedPeriod

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM"
        formatter.locale = .current
        return formatter
    }()

    private var year: Int {
        switch period {
        case .month(let year, _): return year
        case .year(let year): return year
        }
    }

    private var title: String {
        switch period {
        case .month(let year, let month):
            var components = DateComponents()
            components.year = year
            components.month = month
            let date = Calendar.current.date(from: components) ?? Date()
            return Self.monthFormatter.string(from: date)
        case .year(let year):
            return String(year)
        }
    }

    private var subtitle: String {
        switch period {
        case .month(let year, _): return String(year)
        case .year: return String(localized: "Year in Review")
        }
    }

    var body: some View {
        NavigationLink {
            WrappedView(initialPeriod: period)
        } label: {
            PixelDiscoverWrappedArt(
                year: year,
                title: title,
                subtitle: subtitle,
                isMonth: title.count > 4
            )
        }
        .buttonStyle(.plain)
    }
}

/// Discover Wrapped section: header with "See all" link and the horizontal Wrapped card row.
struct PixelDiscoverWrappedSection: View {
    let yearlyPlaylists: [WrappedYearlyPlaylist]
    let currentYearCardYear: Int?
    let currentYearMonths: [(year: Int, month: Int)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelDiscoverSectionHeaderRow("Wrapped") {
                NavigationLink {
                    WrappedYearlyListView()
                } label: {
                    PixelDiscoverTextLinkLabel("See all")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 10) {
                    ForEach(yearlyPlaylists) { playlist in
                        PixelDiscoverWrappedYearCard(playlist: playlist)
                    }
                    if let year = currentYearCardYear {
                        PixelDiscoverWrappedCurrentYearCard(year: year)
                    }
                    ForEach(currentYearMonths, id: \.month) { item in
                        PixelDiscoverWrappedRecapMonthCard(period: .month(year: item.year, month: item.month))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
                .padding(.bottom, 10)
            }
        }
        .pixelReadableWidth()
    }
}

// MARK: - Radio cards

/// Pixel radio station card (prototype `.radio-card`): pixelated server cover or dithered
/// blue/teal fallback with antenna, name over a dark gradient. Tapping plays the station.
struct PixelDiscoverRadioCard: View {
    let station: InternetRadioStation

    @Environment(\.appContainer) private var container

    var body: some View {
        let palette = ThemeStore.shared.palette

        Button {
            Task { await play() }
        } label: {
            PixelPanel(padding: 0) {
                ZStack(alignment: .bottomLeading) {
                    artwork(palette: palette)
                        .frame(width: 140, height: 160)
                        .clipped()

                    Text(station.name)
                        .pixelFont(.caption)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.62), radius: 0, x: 2, y: 2)
                        .padding(.top, 24)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.65)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
                .frame(width: 140, height: 160)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play \(station.name)")
    }

    @ViewBuilder
    private func artwork(palette: PixelPalette) -> some View {
        if let coverArt = station.coverArt, !coverArt.isEmpty {
            PixelDiscoverServerCover(coverArtId: coverArt)
                .frame(width: 176, height: 176)
        } else {
            if let fallback = PixelDiscoverArtCache.radioFallbackImage() {
                Image(decorative: fallback, scale: 1)
                    .resizable()
                    .interpolation(.none)
            } else {
                Color(pixelHex: palette.bg2)
            }
        }
    }

    private func play() async {
        guard let container else { return }
        HapticFeedback.medium.trigger()
        do {
            try await container.playerService.playRadio(station)
        } catch {
            Logger.radio.error("PixelDiscoverRadioCard: playRadio failed — \(error)")
        }
    }
}

/// Discover Internet Radio section: header with "See all" link, "Browse Stations" panel when
/// the server has no stations, or the horizontal station cards.
struct PixelDiscoverRadioSection: View {
    let stations: [InternetRadioStation]

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        VStack(alignment: .leading, spacing: 0) {
            PixelDiscoverSectionHeaderRow("Internet Radio") {
                NavigationLink {
                    RadioListView()
                } label: {
                    PixelDiscoverTextLinkLabel("See all")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            if stations.isEmpty {
                NavigationLink {
                    RadioListView()
                } label: {
                    PixelPanel(padding: 0) {
                        HStack(spacing: 12) {
                            PixelDiscoverGlyph(.antenna, size: 32, color: accent)
                            Text("Browse Stations")
                                .pixelFont(.body)
                                .foregroundStyle(text)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            PixelIcon(.chevronRight, size: 24, color: dim)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(stations, id: \.id) { station in
                            PixelDiscoverRadioCard(station: station)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                }
            }
        }
        .pixelReadableWidth()
    }
}

// MARK: - All Fresh Releases row

/// Row of the All Fresh Releases month list (prototype `.fresh-row`): 52-pt pixelated external
/// cover (matched zoom source), title, artist and relative date.
struct PixelDiscoverFreshReleaseRow: View {
    let release: AlbumRecommendation
    var zoomSourceId: String? = nil
    var zoomNamespace: Namespace.ID? = nil

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 10) {
            PixelDiscoverExternalCover(url: release.coverArtURL)
                .frame(width: 52, height: 52)
                .loBitMatchedTransitionSource(id: zoomSourceId, in: zoomNamespace)

            VStack(alignment: .leading, spacing: 1) {
                Text(release.title)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(release.artistName)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let date = release.releaseDate {
                    Text(verbatim: Self.relativeFormatter.localizedString(for: date, relativeTo: Date()))
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }
}
#endif
