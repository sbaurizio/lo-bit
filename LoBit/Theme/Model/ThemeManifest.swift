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

    nonisolated struct PilotEntry: Codable, Sendable, Equatable {
        nonisolated struct Frames: Codable, Sendable, Equatable {
            let base: String
            let blink: String?
            let sing: String?
            let glow: String?
        }

        static let frameWidth = 95
        static let frameHeight = 127
        static let maxNameLength = 24
        static let maxSparkles = 8
        static let maxFrameBytes = 256 * 1024

        let id: String
        let name: String
        let frames: Frames
        let sparkles: [[Int]]?
        /// Optional square face crop `[x, y, size]` in sprite pixels for small avatars.
        let face: [Int]?
        static let minFaceSize = 16
    }

    let format: Int
    let id: String
    let name: String
    let author: String
    let version: String
    /// Optional so a pack that declares a `pilot` can omit the palette (pilot-only pack).
    let palette: PixelPalette?
    let font: FontEntry?
    let pilot: PilotEntry?

    init(
        format: Int,
        id: String,
        name: String,
        author: String,
        version: String,
        palette: PixelPalette? = nil,
        font: FontEntry? = nil,
        pilot: PilotEntry? = nil
    ) {
        self.format = format
        self.id = id
        self.name = name
        self.author = author
        self.version = version
        self.palette = palette
        self.font = font
        self.pilot = pilot
    }

    static func decode(_ data: Data) throws -> ThemeManifest {
        let manifest = try JSONDecoder().decode(ThemeManifest.self, from: data)
        try manifest.validate()
        return manifest
    }

    /// The theme described by the manifest, or nil for a pilot-only pack (no palette).
    func makeTheme() -> PixelTheme? {
        guard let palette else { return nil }
        return PixelTheme(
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
        if let palette {
            guard palette.isValid else { throw ThemeManifestError.invalidPalette }
        } else if pilot == nil {
            throw ThemeManifestError.missingPalette
        }
        guard Self.isValidID(id) else { throw ThemeManifestError.invalidID }
        if let font, !Self.isSafeFontPath(font.file) {
            throw ThemeManifestError.unsafePath(font.file)
        }
        if let pilot = pilot {
            try Self.validatePilot(pilot)
        }
    }

    private static func validatePilot(_ pilot: PilotEntry) throws {
        guard isValidID(pilot.id) else { throw ThemeManifestError.invalidPilotID }
        guard !reservedPilotIDs.contains(pilot.id) else {
            throw ThemeManifestError.reservedPilotID(pilot.id)
        }
        guard !pilot.name.isEmpty, pilot.name.count <= PilotEntry.maxNameLength else {
            throw ThemeManifestError.invalidPilotName
        }
        let paths = [pilot.frames.base, pilot.frames.blink, pilot.frames.sing, pilot.frames.glow]
        for path in paths.compactMap({ $0 }) where !isSafePilotPath(path) {
            throw ThemeManifestError.unsafePilotPath(path)
        }
        if let sparkles = pilot.sparkles {
            guard sparkles.count <= PilotEntry.maxSparkles else {
                throw ThemeManifestError.tooManyPilotSparkles
            }
            for point in sparkles {
                guard point.count == 2,
                      point[0] >= 0, point[0] < PilotEntry.frameWidth,
                      point[1] >= 0, point[1] < PilotEntry.frameHeight
                else {
                    throw ThemeManifestError.pilotSparkleOutOfFrame
                }
            }
        }
        if let face = pilot.face {
            guard face.count == 3,
                  face[0] >= 0, face[1] >= 0, face[2] >= PilotEntry.minFaceSize,
                  face[0] + face[2] <= PilotEntry.frameWidth,
                  face[1] + face[2] <= PilotEntry.frameHeight
            else {
                throw ThemeManifestError.invalidPilotFace
            }
        }
    }

    private static let reservedPilotIDs: Set<String> = ["anna", "susie", "none"]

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

    private static func isSafePilotPath(_ path: String) -> Bool {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.contains(".."),
              !path.contains("\\")
        else { return false }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count >= 2, String(components[0]) == "pilot" else { return false }
        guard path.lowercased().hasSuffix(".png") else { return false }
        for component in components.dropFirst() {
            let part = String(component)
            if part.isEmpty || part == "." || part == ".." {
                return false
            }
        }
        let fileName = String(components[components.count - 1])
        return fileName.count > 4
    }
}

nonisolated enum ThemeManifestError: Error, Equatable {
    case unsupportedFormat(Int)
    case missingPalette
    case invalidPalette
    case invalidID
    case unsafePath(String)
    case invalidPilotID
    case invalidPilotName
    case reservedPilotID(String)
    case unsafePilotPath(String)
    case tooManyPilotSparkles
    case pilotSparkleOutOfFrame
    case invalidPilotFace
}
