// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation

nonisolated struct ThemeManifest: Codable, Sendable, Equatable {
    nonisolated struct FontEntry: Codable, Sendable, Equatable {
        let file: String
        let postScriptName: String
    }

    let format: Int
    let id: String
    let name: String
    let author: String
    let version: String
    let palette: PixelPalette
    let font: FontEntry?

    init(
        format: Int,
        id: String,
        name: String,
        author: String,
        version: String,
        palette: PixelPalette,
        font: FontEntry? = nil
    ) {
        self.format = format
        self.id = id
        self.name = name
        self.author = author
        self.version = version
        self.palette = palette
        self.font = font
    }

    static func decode(_ data: Data) throws -> ThemeManifest {
        let manifest = try JSONDecoder().decode(ThemeManifest.self, from: data)
        try manifest.validate()
        return manifest
    }

    func makeTheme() -> PixelTheme {
        PixelTheme(
            id: id,
            name: name,
            author: author,
            version: version,
            palette: palette,
            fontPostScriptName: font?.postScriptName,
            isBuiltIn: false
        )
    }

    private func validate() throws {
        guard format == 1 else { throw ThemeManifestError.unsupportedFormat(format) }
        guard palette.isValid else { throw ThemeManifestError.invalidPalette }
        guard Self.isValidID(id) else { throw ThemeManifestError.invalidID }
        if let font, !Self.isSafeFontPath(font.file) {
            throw ThemeManifestError.unsafePath(font.file)
        }
    }

    private static func isValidID(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= 40 else { return false }
        for scalar in id.unicodeScalars {
            switch scalar.value {
            case 0x61...0x7A, 0x30...0x39, 0x2D:
                continue
            default:
                return false
            }
        }
        return true
    }

    private static func isSafeFontPath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains(".."),
              !path.contains("\\")
        else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count >= 2, String(components[0]) == "fonts" else { return false }
        for component in components.dropFirst() {
            let part = String(component)
            if part.isEmpty || part == "." || part == ".." {
                return false
            }
        }
        return true
    }
}

nonisolated enum ThemeManifestError: Error, Equatable {
    case unsupportedFormat(Int)
    case invalidPalette
    case invalidID
    case unsafePath(String)
}
