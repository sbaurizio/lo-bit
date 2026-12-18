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

    /// Downscales to the same square pixel grid as `pixelate`, averaging the source pixels with a
    /// box filter, reduces the result to at most `maxColors` of the cover's own colours with
    /// median cut (no dither), and returns a `size` x `size` image ready to be scaled up with
    /// nearest-neighbour interpolation.
    static func pixelateOriginal(_ image: CGImage, size: Int = 48, maxColors: Int = 32) -> CGImage? {
        guard size > 0,
              maxColors > 0,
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
        guard let cropped = image.cropping(to: cropRect),
              cropped.width > 0,
              cropped.height > 0
        else { return nil }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue

        let sourceWidth = cropped.width
        let sourceHeight = cropped.height
        let sourceBytesPerRow = sourceWidth * 4
        var sourcePixels = [UInt8](repeating: 0, count: sourceBytesPerRow * sourceHeight)
        let drewSource = sourcePixels.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: sourceWidth,
                      height: sourceHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: sourceBytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  )
            else { return false }
            context.draw(
                cropped,
                in: CGRect(x: 0, y: 0, width: CGFloat(sourceWidth), height: CGFloat(sourceHeight))
            )
            return true
        }
        guard drewSource else { return nil }

        let bytesPerRow = size * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * size)
        sourcePixels.withUnsafeBufferPointer { source in
            pixels.withUnsafeMutableBufferPointer { destination in
                let sourceW = Double(sourceWidth)
                let sourceH = Double(sourceHeight)
                let targetSide = Double(size)
                for y in 0..<size {
                    let yStart = Double(y) * sourceH / targetSide
                    let yEnd = Double(y + 1) * sourceH / targetSide
                    let syStart = max(0, min(sourceHeight, Int(yStart.rounded(.down))))
                    let syEnd = max(syStart, min(sourceHeight, Int(yEnd.rounded(.up))))
                    for x in 0..<size {
                        let xStart = Double(x) * sourceW / targetSide
                        let xEnd = Double(x + 1) * sourceW / targetSide
                        let sxStart = max(0, min(sourceWidth, Int(xStart.rounded(.down))))
                        let sxEnd = max(sxStart, min(sourceWidth, Int(xEnd.rounded(.up))))
                        var red = 0.0
                        var green = 0.0
                        var blue = 0.0
                        var alpha = 0.0
                        var weight = 0.0
                        for sy in syStart..<syEnd {
                            let vertical = min(yEnd, Double(sy + 1)) - max(yStart, Double(sy))
                            if vertical <= 0 { continue }
                            let row = sy * sourceWidth
                            for sx in sxStart..<sxEnd {
                                let horizontal = min(xEnd, Double(sx + 1)) - max(xStart, Double(sx))
                                if horizontal <= 0 { continue }
                                let sampleWeight = horizontal * vertical
                                let index = (row + sx) * 4
                                red += Double(source[index]) * sampleWeight
                                green += Double(source[index + 1]) * sampleWeight
                                blue += Double(source[index + 2]) * sampleWeight
                                alpha += Double(source[index + 3]) * sampleWeight
                                weight += sampleWeight
                            }
                        }
                        let targetIndex = y * bytesPerRow + x * 4
                        if weight > 0 {
                            destination[targetIndex] = UInt8(clamping: Int((red / weight).rounded()))
                            destination[targetIndex + 1] = UInt8(clamping: Int((green / weight).rounded()))
                            destination[targetIndex + 2] = UInt8(clamping: Int((blue / weight).rounded()))
                            destination[targetIndex + 3] = UInt8(clamping: Int((alpha / weight).rounded()))
                        } else {
                            destination[targetIndex] = 0
                            destination[targetIndex + 1] = 0
                            destination[targetIndex + 2] = 0
                            destination[targetIndex + 3] = 255
                        }
                    }
                }
            }
        }

        let palette = PixelOriginalPalette.palette(from: pixels, maxColors: maxColors)
        guard !palette.isEmpty else { return nil }
        var output = [UInt8](repeating: 0, count: pixels.count)
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Int(pixels[index])
            let green = Int(pixels[index + 1])
            let blue = Int(pixels[index + 2])
            let alpha = Int(pixels[index + 3])
            var best = palette[0]
            var bestDistance = Int.max
            for color in palette {
                let dr = red - color.r
                let dg = green - color.g
                let db = blue - color.b
                let da = alpha - color.a
                let distance = dr * dr + dg * dg + db * db + da * da
                if distance < bestDistance {
                    bestDistance = distance
                    best = color
                }
            }
            output[index] = UInt8(clamping: best.r)
            output[index + 1] = UInt8(clamping: best.g)
            output[index + 2] = UInt8(clamping: best.b)
            output[index + 3] = UInt8(clamping: best.a)
        }

        return output.withUnsafeMutableBytes { rawBuffer -> CGImage? in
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
            return context.makeImage()
        }
    }
}

/// Median-cut palette builder for original-colour pixel covers: builds at most `maxColors`
/// palette entries out of the cover's own pixels, without dithering.
private nonisolated enum PixelOriginalPalette {
    nonisolated struct Color: Sendable {
        let r: Int
        let g: Int
        let b: Int
        let a: Int
    }

    static func palette(from pixels: [UInt8], maxColors: Int) -> [Color] {
        let sampleCount = pixels.count / 4
        guard sampleCount > 0, maxColors > 0 else { return [] }

        var samples: [Color] = []
        samples.reserveCapacity(sampleCount)
        for index in stride(from: 0, to: sampleCount * 4, by: 4) {
            samples.append(
                Color(
                    r: Int(pixels[index]),
                    g: Int(pixels[index + 1]),
                    b: Int(pixels[index + 2]),
                    a: Int(pixels[index + 3])
                )
            )
        }

        var boxes: [[Color]] = [samples]
        while boxes.count < maxColors {
            var splitIndex = -1
            var bestRange = 0
            var bestChannel = 0
            for (index, box) in boxes.enumerated() {
                guard box.count > 1 else { continue }
                let ranges = channelRanges(of: box)
                let maxRange = ranges.max() ?? 0
                if maxRange > bestRange {
                    bestRange = maxRange
                    splitIndex = index
                    bestChannel = ranges.firstIndex(of: maxRange) ?? 0
                }
            }
            guard splitIndex >= 0 else { break }

            var box = boxes[splitIndex]
            box.sort {
                channelValue(of: $0, channel: bestChannel) < channelValue(of: $1, channel: bestChannel)
            }
            let middle = box.count / 2
            let left = Array(box[..<middle])
            let right = Array(box[middle...])
            boxes.remove(at: splitIndex)
            if !left.isEmpty { boxes.append(left) }
            if !right.isEmpty { boxes.append(right) }
        }

        return boxes.compactMap { box -> Color? in
            let count = box.count
            guard count > 0 else { return nil }
            var sumR = 0
            var sumG = 0
            var sumB = 0
            var sumA = 0
            for color in box {
                sumR += color.r
                sumG += color.g
                sumB += color.b
                sumA += color.a
            }
            return Color(
                r: (sumR + count / 2) / count,
                g: (sumG + count / 2) / count,
                b: (sumB + count / 2) / count,
                a: (sumA + count / 2) / count
            )
        }
    }

    private static func channelRanges(of box: [Color]) -> [Int] {
        guard let first = box.first else { return [0, 0, 0, 0] }
        var minR = first.r
        var maxR = first.r
        var minG = first.g
        var maxG = first.g
        var minB = first.b
        var maxB = first.b
        var minA = first.a
        var maxA = first.a
        for color in box.dropFirst() {
            minR = min(minR, color.r)
            maxR = max(maxR, color.r)
            minG = min(minG, color.g)
            maxG = max(maxG, color.g)
            minB = min(minB, color.b)
            maxB = max(maxB, color.b)
            minA = min(minA, color.a)
            maxA = max(maxA, color.a)
        }
        return [maxR - minR, maxG - minG, maxB - minB, maxA - minA]
    }

    private static func channelValue(of color: Color, channel: Int) -> Int {
        switch channel {
        case 0: return color.r
        case 1: return color.g
        case 2: return color.b
        default: return color.a
        }
    }
}

/// In-memory cache of processed covers, keyed by the source image identity, target size, palette
/// colors and render mode (theme palette or pixel original colours). Rows that scroll out and
/// back in reuse the rendered result instead of re-quantizing the cover; `NSCache` evicts entries
/// automatically under memory pressure.
nonisolated final class PixelatedImageCache: @unchecked Sendable {
    static let shared = PixelatedImageCache()

    private let cache = NSCache<PixelatedImageCacheKey, PixelatedImageCacheEntry>()

    private init() {
        cache.countLimit = 512
    }

    func image(for source: CGImage, size: Int, colors: [String], mode: String) -> CGImage? {
        let key = PixelatedImageCacheKey(imageID: ObjectIdentifier(source), size: size, colors: colors, mode: mode)
        guard let entry = cache.object(forKey: key), entry.source === source else { return nil }
        return entry.image
    }

    func store(_ image: CGImage, for source: CGImage, size: Int, colors: [String], mode: String) {
        let key = PixelatedImageCacheKey(imageID: ObjectIdentifier(source), size: size, colors: colors, mode: mode)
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
    let mode: String

    init(imageID: ObjectIdentifier, size: Int, colors: [String], mode: String) {
        self.imageID = imageID
        self.size = size
        self.colors = colors
        self.mode = mode
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? PixelatedImageCacheKey else { return false }
        return imageID == other.imageID
            && size == other.size
            && colors == other.colors
            && mode == other.mode
    }

    override var hash: Int {
        var hasher = Hasher()
        hasher.combine(imageID)
        hasher.combine(size)
        hasher.combine(colors)
        hasher.combine(mode)
        return hasher.finalize()
    }
}

struct PixelatedImage: View {
    nonisolated struct RenderKey: Hashable, Sendable {
        let imageID: ObjectIdentifier?
        let colors: [String]
        let size: Int
        let mode: String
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
        let style: CoverStyle = respectsOriginalCovers ? ThemeStore.shared.coverStyle : .theme
        let showsOriginal = style == .original
        let key = RenderKey(
            imageID: cgImage.map { ObjectIdentifier($0) },
            colors: style == .theme ? palette.colors : [],
            size: size,
            mode: style.rawValue
        )
        let cached = cgImage.flatMap { sourceImage in
            PixelatedImageCache.shared.image(
                for: sourceImage,
                size: key.size,
                colors: key.colors,
                mode: key.mode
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
            guard key.mode != CoverStyle.original.rawValue else { return }
            if PixelatedImageCache.shared.image(
                for: sourceImage,
                size: key.size,
                colors: key.colors,
                mode: key.mode
            ) != nil {
                return
            }
            let colors = key.colors.compactMap { PixelRGB(hex: $0) }
            let targetSize = size
            let mode = key.mode
            let result = await Task.detached(priority: .userInitiated) {
                if mode == CoverStyle.pixelOriginal.rawValue {
                    return PixelQuantizer.pixelateOriginal(sourceImage, size: targetSize, maxColors: 32)
                }
                return PixelQuantizer.pixelate(sourceImage, size: targetSize, palette: colors)
            }.value
            guard !Task.isCancelled else { return }
            if let result {
                PixelatedImageCache.shared.store(
                    result,
                    for: sourceImage,
                    size: key.size,
                    colors: key.colors,
                    mode: key.mode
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
