// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation

/// Cached 1-pt-scale tile images for the repeating pixel backgrounds (panel checker, screen grid,
/// scanlines). Each tile is built once and reused until its palette changes, so views can request
/// it on every redraw without running a per-cell Canvas loop.
@MainActor
enum PixelTiles {
    private static let fallback = PixelRGB(r: 255, g: 0, b: 255)

    // MARK: - Panel checker

    private static var checkerPalette: PixelPalette?
    private static var checkerImage: CGImage?

    /// 4x4-pt checker tile (`panel`/`bg` 2-pt cells, `panel` at the top-left) matching `PixelPanel`.
    static func checkerTile(for palette: PixelPalette) -> CGImage? {
        if let cachedPalette = checkerPalette, cachedPalette == palette {
            return checkerImage
        }
        let background = PixelRGB(hex: palette.bg) ?? fallback
        let panel = PixelRGB(hex: palette.panel) ?? fallback
        let side = 4
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let color = ((x / 2) + (y / 2)) % 2 == 0 ? panel : background
                write(color, x: x, y: y, width: side, into: &pixels)
            }
        }
        let image = makeImage(width: side, height: side, pixels: pixels)
        checkerPalette = palette
        checkerImage = image
        return image
    }

    // MARK: - Screen grid

    private static var gridPalette: PixelPalette?
    private static var gridImage: CGImage?

    /// 32x32-pt screen-grid tile: `bg` with 2-pt `grid` lines (55% opacity) on the top and left edges.
    static func gridTile(for palette: PixelPalette) -> CGImage? {
        if let cachedPalette = gridPalette, cachedPalette == palette {
            return gridImage
        }
        let background = PixelRGB(hex: palette.bg) ?? fallback
        let line = PixelRGB(hex: palette.grid) ?? fallback
        let side = 32
        let opacity = 0.55
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                var red = Double(background.r)
                var green = Double(background.g)
                var blue = Double(background.b)
                if x < 2 {
                    red = red * (1 - opacity) + Double(line.r) * opacity
                    green = green * (1 - opacity) + Double(line.g) * opacity
                    blue = blue * (1 - opacity) + Double(line.b) * opacity
                }
                if y < 2 {
                    red = red * (1 - opacity) + Double(line.r) * opacity
                    green = green * (1 - opacity) + Double(line.g) * opacity
                    blue = blue * (1 - opacity) + Double(line.b) * opacity
                }
                let color = PixelRGB(r: byte(red), g: byte(green), b: byte(blue))
                write(color, x: x, y: y, width: side, into: &pixels)
            }
        }
        let image = makeImage(width: side, height: side, pixels: pixels)
        gridPalette = palette
        gridImage = image
        return image
    }

    // MARK: - Scanlines

    private static var scanlineImage: CGImage?
    private static var scanlineBuilt = false

    /// 4x4-pt transparent tile with a 2-pt 22%-black scanline along the top edge.
    static func scanlineTile() -> CGImage? {
        if scanlineBuilt {
            return scanlineImage
        }
        let side = 4
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let alpha = byte(0.22 * 255)
        for y in 0..<2 {
            for x in 0..<side {
                let index = (y * side + x) * 4
                pixels[index + 3] = alpha
            }
        }
        let image = makeImage(width: side, height: side, pixels: pixels)
        scanlineImage = image
        scanlineBuilt = true
        return image
    }

    // MARK: - Bitmap helpers

    private static func byte(_ value: Double) -> UInt8 {
        UInt8(max(0, min(255, value.rounded())))
    }

    private static func write(
        _ color: PixelRGB,
        x: Int,
        y: Int,
        width: Int,
        into pixels: inout [UInt8]
    ) {
        let index = (y * width + x) * 4
        pixels[index] = color.r
        pixels[index + 1] = color.g
        pixels[index + 2] = color.b
        pixels[index + 3] = 255
    }

    private static func makeImage(width: Int, height: Int, pixels: [UInt8]) -> CGImage? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        var data = pixels
        return data.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  ) else { return nil }
            return context.makeImage()
        }
    }
}
