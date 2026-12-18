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

    static let heroPop = PixelPalette(
        bg: "#0b0a12",
        bg2: "#262131",
        panel: "#262131",
        line: "#4a6aa0",
        hi: "#f9f8f7",
        accent: "#fee602",
        accent2: "#e8394a",
        text: "#f9f8f7",
        dim: "#9db4d8",
        grid: "#1a1726"
    )

    /// Warm plum and amber; also shipped as the example theme pack in theme-packs/examples.
    static let emberDusk = PixelPalette(
        bg: "#1a1218",
        bg2: "#3d2835",
        panel: "#35222e",
        line: "#6e4a5a",
        hi: "#fff1d6",
        accent: "#ffb347",
        accent2: "#ff7a6b",
        text: "#f5e6cf",
        dim: "#d9b08c",
        grid: "#2e1e29"
    )

    /// Dusk plum with sunset peach and pink.
    static let sunsetShore = PixelPalette(
        bg: "#1c1220",
        bg2: "#3c2733",
        panel: "#2e1d2c",
        line: "#7e567e",
        hi: "#fdfade",
        accent: "#ffb183",
        accent2: "#f09fd0",
        text: "#fbe9ef",
        dim: "#c9a2c4",
        grid: "#29192a"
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
