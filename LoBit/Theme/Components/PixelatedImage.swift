// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

nonisolated enum PixelQuantizer {
    static func pixelate(_ image: CGImage, size: Int = 48, palette: [PixelRGB]) -> CGImage? {
        guard size > 0,
              !palette.isEmpty,
              image.width > 0,
              image.height > 0
        else { return nil }

        let side = min(image.width, image.height)
        let cropRect = CGRect(
            x: CGFloat((image.width - side) / 2),
            y: CGFloat((image.height - side) / 2),
            width: CGFloat(side),
            height: CGFloat(side)
        )
        guard let cropped = image.cropping(to: cropRect) else { return nil }

        let bytesPerRow = size * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * size)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        let bayer = [
            [0, 8, 2, 10],
            [12, 4, 14, 6],
            [3, 11, 1, 9],
            [15, 7, 13, 5]
        ]

        return pixels.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: size,
                      height: size,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  )
            else { return nil }

            context.interpolationQuality = .high
            let targetRect = CGRect(x: 0, y: 0, width: CGFloat(size), height: CGFloat(size))
            context.draw(cropped, in: targetRect)

            let data = baseAddress.assumingMemoryBound(to: UInt8.self)
            for y in 0..<size {
                for x in 0..<size {
                    let index = y * bytesPerRow + x * 4
                    let threshold = (Double(bayer[y % 4][x % 4]) / 16.0 - 0.5) * 56.0
                    let red = Double(data[index]) + threshold
                    let green = Double(data[index + 1]) + threshold
                    let blue = Double(data[index + 2]) + threshold

                    var best = palette[0]
                    var bestDistance = Double.greatestFiniteMagnitude
                    for color in palette {
                        let dr = red - Double(color.r)
                        let dg = green - Double(color.g)
                        let db = blue - Double(color.b)
                        let distance = dr * dr + dg * dg + db * db
                        if distance < bestDistance {
                            bestDistance = distance
                            best = color
                        }
                    }

                    data[index] = best.r
                    data[index + 1] = best.g
                    data[index + 2] = best.b
                    data[index + 3] = 255
                }
            }
            return context.makeImage()
        }
    }
}

struct PixelatedImage: View {
    nonisolated struct RenderKey: Hashable {
        let imageID: ObjectIdentifier?
        let colors: [String]
        let size: Int
    }

    private let cgImage: CGImage?
    private let size: Int
    private let respectsOriginalCovers: Bool
    @State private var pixelated: CGImage?

    init(cgImage: CGImage?, size: Int = 48, respectsOriginalCovers: Bool = false) {
        self.cgImage = cgImage
        self.size = size
        self.respectsOriginalCovers = respectsOriginalCovers
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let showsOriginal = respectsOriginalCovers && ThemeStore.shared.originalCovers
        let key = RenderKey(
            imageID: cgImage.map { ObjectIdentifier($0) },
            colors: palette.colors,
            size: size
        )

        Group {
            if showsOriginal {
                if let cgImage {
                    Image(decorative: Self.centerCroppedSquare(cgImage), scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(1, contentMode: .fit)
                } else {
                    Color(pixelHex: palette.bg2)
                        .aspectRatio(1, contentMode: .fit)
                }
            } else if let pixelated {
                Image(decorative: pixelated, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .aspectRatio(1, contentMode: .fit)
            } else {
                Color(pixelHex: palette.bg2)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .task(id: key) {
            guard let sourceImage = cgImage else {
                pixelated = nil
                return
            }
            let colors = palette.colors.compactMap { PixelRGB(hex: $0) }
            let targetSize = size
            let result = await Task.detached(priority: .userInitiated) {
                PixelQuantizer.pixelate(sourceImage, size: targetSize, palette: colors)
            }.value
            guard !Task.isCancelled else { return }
            pixelated = result
        }
    }

    /// Center-crops a non-square source to square so the unfiltered cover keeps the same framing as
    /// the square `PixelQuantizer` output.
    private static func centerCroppedSquare(_ image: CGImage) -> CGImage {
        let side = min(image.width, image.height)
        guard side > 0 else { return image }
        let cropRect = CGRect(
            x: CGFloat((image.width - side) / 2),
            y: CGFloat((image.height - side) / 2),
            width: CGFloat(side),
            height: CGFloat(side)
        )
        return image.cropping(to: cropRect) ?? image
    }
}
