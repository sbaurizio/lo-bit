// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI

/// Builds the pilot sprite frames from the generated pixel data. No app dependencies.
nonisolated enum PilotSpriteRenderer {
    static func image(blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        let width = AnnaPilotData.width
        let height = AnnaPilotData.height
        guard width > 0, height > 0, AnnaPilotData.rows.count >= height else { return nil }

        var lookup: [Character: Int] = [:]
        for (index, character) in AnnaPilotData.alphabet.enumerated() {
            lookup[character] = index
        }

        var indices = [Int](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = Array(AnnaPilotData.rows[y])
            let count = min(width, row.count)
            for x in 0..<count {
                indices[y * width + x] = lookup[row[x]] ?? 0
            }
        }

        if blink {
            apply(AnnaPilotData.blinkPatch, to: &indices, width: width, height: height)
        }
        if sing {
            apply(AnnaPilotData.singPatch, to: &indices, width: width, height: height)
        }

        let glowPalette = AnnaPilotData.glowColors
        let palette = AnnaPilotData.palette
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let index = indices[y * width + x]
                let hex: UInt32
                if glow,
                   x >= AnnaPilotData.glowMinX,
                   x <= AnnaPilotData.glowMaxX,
                   y >= AnnaPilotData.glowMinY,
                   y <= AnnaPilotData.glowMaxY,
                   let glowHex = glowPalette[index] {
                    hex = glowHex
                } else if index >= 0, index < palette.count {
                    hex = palette[index]
                } else {
                    hex = 0x000000
                }
                let offset = (y * width + x) * 4
                bytes[offset] = UInt8((hex >> 16) & 0xFF)
                bytes[offset + 1] = UInt8((hex >> 8) & 0xFF)
                bytes[offset + 2] = UInt8(hex & 0xFF)
                bytes[offset + 3] = 255
            }
        }

        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(
            rawValue: CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
        )
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    private static func apply(
        _ patch: [PilotPixel],
        to indices: inout [Int],
        width: Int,
        height: Int
    ) {
        for pixel in patch where pixel.x >= 0 && pixel.x < width && pixel.y >= 0 && pixel.y < height {
            indices[pixel.y * width + pixel.x] = pixel.index
        }
    }
}

/// Caches the eight sprite combinations (blink, sing, glow) on the main actor.
@MainActor
enum PilotSpriteCache {
    private static var images: [Int: CGImage] = [:]

    static func image(blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        let key = (blink ? 4 : 0) + (sing ? 2 : 0) + (glow ? 1 : 0)
        if let cached = images[key] {
            return cached
        }
        guard let rendered = PilotSpriteRenderer.image(blink: blink, sing: sing, glow: glow) else {
            return nil
        }
        images[key] = rendered
        return rendered
    }
}

/// Animated pixel-art portrait of the pilot, with sparkles when motion is allowed.
struct PilotPortrait: View {
    private let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    init(isActive: Bool) {
        self.isActive = isActive
    }

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let live = isActive && motionAllowed
        let sparkleColor = Color(pixelHex: "#e6fbff")
        let sparkleAccent = Color(pixelHex: "#ff5ac0")

        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
            let blink = motionAllowed && (isActive ? tick % 14 == 0 : tick % 16 == 0)
            let sing = live && tick % 4 == 1
            let glow = live && tick % 2 == 1

            portraitImage(blink: blink, sing: sing, glow: glow)
                .overlay {
                    if motionAllowed {
                        Canvas { context, size in
                            let cell = size.width / CGFloat(AnnaPilotData.width)
                            for (index, sparkle) in AnnaPilotData.sparkles.enumerated() {
                                let p = (tick + index * 2) % 6
                                let phase = p < 2 ? 2 : (p < 4 ? 1 : 0)
                                guard phase >= 1 else { continue }
                                let center = CGRect(
                                    x: CGFloat(sparkle.x) * cell,
                                    y: CGFloat(sparkle.y) * cell,
                                    width: cell,
                                    height: cell
                                )
                                context.fill(Path(center), with: .color(sparkleColor))
                                if phase == 2 {
                                    let neighbours: [(Int, Int)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]
                                    for (dx, dy) in neighbours {
                                        let rect = CGRect(
                                            x: CGFloat(sparkle.x + dx) * cell,
                                            y: CGFloat(sparkle.y + dy) * cell,
                                            width: cell,
                                            height: cell
                                        )
                                        context.fill(Path(rect), with: .color(sparkleAccent))
                                    }
                                }
                            }
                        }
                    }
                }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func portraitImage(blink: Bool, sing: Bool, glow: Bool) -> some View {
        if let image = PilotSpriteCache.image(blink: blink, sing: sing, glow: glow) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .aspectRatio(95.0 / 127.0, contentMode: .fit)
        } else {
            Color.clear
                .aspectRatio(95.0 / 127.0, contentMode: .fit)
        }
    }
}
