// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI

nonisolated enum PixelQuantizer {
    private static let bayer = [
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5]
    ]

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
                    let threshold = (Double(Self.bayer[y % 4][x % 4]) / 16.0 - 0.5) * 56.0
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

/// In-memory cache of palette-dithered covers, keyed by the source image identity, target size
/// and palette colors. Rows that scroll out and back in reuse the quantized result instead of
/// re-dithering the cover; `NSCache` evicts entries automatically under memory pressure.
nonisolated final class PixelatedImageCache: @unchecked Sendable {
    static let shared = PixelatedImageCache()

    private let cache = NSCache<PixelatedImageCacheKey, PixelatedImageCacheEntry>()

    private init() {
        cache.countLimit = 512
    }

    func image(for source: CGImage, size: Int, colors: [String]) -> CGImage? {
        let key = PixelatedImageCacheKey(imageID: ObjectIdentifier(source), size: size, colors: colors)
        guard let entry = cache.object(forKey: key), entry.source === source else { return nil }
        return entry.image
    }

    func store(_ image: CGImage, for source: CGImage, size: Int, colors: [String]) {
        let key = PixelatedImageCacheKey(imageID: ObjectIdentifier(source), size: size, colors: colors)
        cache.setObject(PixelatedImageCacheEntry(image, source: source), forKey: key)
    }
}

private nonisolated final class PixelatedImageCacheEntry {
    let image: CGImage
    /// Weak back-reference used to verify that the key's address still belongs to the same
    /// source image (addresses can be reused after a cover is evicted).
    weak var source: CGImage?

    init(_ image: CGImage, source: CGImage) {
        self.image = image
        self.source = source
    }
}

private nonisolated final class PixelatedImageCacheKey: NSObject {
    let imageID: ObjectIdentifier
    let size: Int
    let colors: [String]

    init(imageID: ObjectIdentifier, size: Int, colors: [String]) {
        self.imageID = imageID
        self.size = size
        self.colors = colors
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? PixelatedImageCacheKey else { return false }
        return imageID == other.imageID && size == other.size && colors == other.colors
    }

    override var hash: Int {
        var hasher = Hasher()
        hasher.combine(imageID)
        hasher.combine(size)
        hasher.combine(colors)
        return hasher.finalize()
    }
}

struct PixelatedImage: View {
    nonisolated struct RenderKey: Hashable, Sendable {
        let imageID: ObjectIdentifier?
        let colors: [String]
        let size: Int
    }

    private let cgImage: CGImage?
    private let size: Int
    private let respectsOriginalCovers: Bool
    @State private var pixelated: CGImage?
    @State private var pixelatedKey: RenderKey?
    @State private var pixelatedSource: CGImage?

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
        let cached = cgImage.flatMap { sourceImage in
            PixelatedImageCache.shared.image(
                for: sourceImage,
                size: key.size,
                colors: key.colors
            )
        }
        let rendered = renderedImage(cached: cached, key: key)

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
            } else if let rendered {
                Image(decorative: rendered, scale: 1)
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
                pixelatedKey = nil
                pixelatedSource = nil
                return
            }
            if PixelatedImageCache.shared.image(
                for: sourceImage,
                size: key.size,
                colors: key.colors
            ) != nil {
                return
            }
            let colors = palette.colors.compactMap { PixelRGB(hex: $0) }
            let targetSize = size
            let result = await Task.detached(priority: .userInitiated) {
                PixelQuantizer.pixelate(sourceImage, size: targetSize, palette: colors)
            }.value
            guard !Task.isCancelled else { return }
            if let result {
                PixelatedImageCache.shared.store(
                    result,
                    for: sourceImage,
                    size: key.size,
                    colors: key.colors
                )
            }
            pixelated = result
            pixelatedKey = key
            pixelatedSource = sourceImage
        }
    }

    private func renderedImage(cached: CGImage?, key: RenderKey) -> CGImage? {
        if let cached { return cached }
        guard let source = cgImage,
              let cachedSource = pixelatedSource,
              cachedSource === source,
              pixelatedKey == key
        else { return nil }
        return pixelated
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
