// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

nonisolated struct PixelPalette: Codable, Sendable, Equatable {
    let bg: String
    let bg2: String
    let panel: String
    let line: String
    let hi: String
    let accent: String
    let accent2: String
    let text: String
    let dim: String
    let grid: String

    static let holographicNight = PixelPalette(
        bg: "#080b20",
        bg2: "#1a2463",
        panel: "#1a2463",
        line: "#3348b8",
        hi: "#e6fbff",
        accent: "#3fd9ff",
        accent2: "#ff5ac0",
        text: "#e6fbff",
        dim: "#3fd9ff",
        grid: "#121a4a"
    )

    var isValid: Bool {
        for hex in colors {
            guard hex.count == 7, hex.hasPrefix("#"), PixelRGB(hex: hex) != nil else {
                return false
            }
        }
        return true
    }

    var colors: [String] {
        [bg, bg2, panel, line, hi, accent, accent2, text, dim, grid]
    }
}

nonisolated struct PixelRGB: Sendable, Equatable {
    let r: UInt8
    let g: UInt8
    let b: UInt8

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy({ $0.isHexDigit }) else { return nil }
        let chars = Array(digits)
        guard let red = UInt8(String(chars[0...1]), radix: 16),
              let green = UInt8(String(chars[2...3]), radix: 16),
              let blue = UInt8(String(chars[4...5]), radix: 16)
        else { return nil }
        r = red
        g = green
        b = blue
    }
}

extension Color {
    init(pixelHex: String) {
        if let rgb = PixelRGB(hex: pixelHex) {
            self.init(
                .sRGB,
                red: Double(rgb.r) / 255.0,
                green: Double(rgb.g) / 255.0,
                blue: Double(rgb.b) / 255.0,
                opacity: 1.0
            )
        } else {
            // Invalid tokens fall back to magenta so a bad theme value is obvious.
            self.init(.sRGB, red: 1.0, green: 0.0, blue: 1.0, opacity: 1.0)
        }
    }
}
