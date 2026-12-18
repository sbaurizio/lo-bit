// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LoBit

// MARK: - Archive helpers (stored ZIP entries only)

private let validPaletteJSON: [String: String] = [
    "bg": "#080b20",
    "bg2": "#1a2463",
    "panel": "#1a2463",
    "line": "#3348b8",
    "hi": "#e6fbff",
    "accent": "#3fd9ff",
    "accent2": "#ff5ac0",
    "text": "#e6fbff",
    "dim": "#3fd9ff",
    "grid": "#121a4a"
]

// Mirrors theme-packs/examples/ember-dusk/theme.json (test bundles do not see repo files).
private let emberDuskManifestData = Data("""
{
  "format": 1,
  "id": "ember-dusk-example",
  "name": "Ember Dusk (example)",
  "author": "Lo-Bit",
  "version": "1.0",
  "palette": {
    "bg": "#1a1218",
    "bg2": "#3d2835",
    "panel": "#35222e",
    "line": "#6e4a5a",
    "hi": "#fff1d6",
    "accent": "#ffb347",
    "accent2": "#ff7a6b",
    "text": "#f5e6cf",
    "dim": "#d9b08c",
    "grid": "#2e1e29"
  }
}
""".utf8)

private func manifestJSON(
    format: Int = 1,
    id: String = "test-pack",
    palette: [String: String]? = validPaletteJSON,
    font: [String: String]? = nil,
    pilot: [String: Any]? = nil
) throws -> Data {
    var object: [String: Any] = [
        "format": format,
        "id": id,
        "name": "Test Pack",
        "author": "Tester",
        "version": "1.0"
    ]
    if let palette {
        object["palette"] = palette
    }
    if let font {
        object["font"] = font
    }
    if let pilot {
        object["pilot"] = pilot
    }
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
}

private struct PilotImageTestError: Error {}

/// Builds a PNG of the given size and alpha via CoreGraphics + ImageIO.
private func makePNG(
    width: Int = ThemeManifest.PilotEntry.frameWidth,
    height: Int = ThemeManifest.PilotEntry.frameHeight,
    alpha: UInt8 = 255
) throws -> Data {
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    for offset in stride(from: 0, to: pixels.count, by: 4) {
        let premultiplied = UInt8((Int(0x3F) * Int(alpha)) / 255)
        pixels[offset] = premultiplied
        pixels[offset + 1] = UInt8((Int(0xD9) * Int(alpha)) / 255)
        pixels[offset + 2] = UInt8((Int(0xFF) * Int(alpha)) / 255)
        pixels[offset + 3] = alpha
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else {
        throw PilotImageTestError()
    }
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(
        rawValue: CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
    )
    guard let image = CGImage(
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
    ) else {
        throw PilotImageTestError()
    }
    guard let output = CFDataCreateMutable(kCFAllocatorDefault, 0),
          let destination = CGImageDestinationCreateWithData(
              output,
              UTType.png.identifier as CFString,
              1,
              nil
          )
    else {
        throw PilotImageTestError()
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw PilotImageTestError()
    }
    return output as Data
}

private func packError(
    manifest: Data,
    extraEntries: [(String, Data)] = []
) -> ThemePackError? {
    let archive = makeStoredZip(entries: [("theme.json", manifest)] + extraEntries)
    do {
        _ = try ThemePackImporter().validate(data: archive)
        return nil
    } catch let error as ThemePackError {
        return error
    } catch {
        return nil
    }
}

private extension Data {
    mutating func appendUInt16LE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}

private func crc32(_ data: Data) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in data {
        var value = (crc ^ UInt32(byte)) & 0xFF
        for _ in 0..<8 {
            if (value & 1) == 1 {
                value = 0xEDB8_8320 ^ (value >> 1)
            } else {
                value >>= 1
            }
        }
        crc = (crc >> 8) ^ value
    }
    return crc ^ 0xFFFF_FFFF
}

/// Builds a small in-memory ZIP archive with stored (uncompressed) entries.
private func makeStoredZip(entries: [(String, Data)]) -> Data {
    var archive = Data()
    var centralDirectory = Data()

    for entry in entries {
        let name = Data(entry.0.utf8)
        let payload = entry.1
        let checksum = crc32(payload)
        let localHeaderOffset = UInt32(archive.count)

        archive.appendUInt32LE(0x0403_4B50) // local file header signature
        archive.appendUInt16LE(20)          // version needed
        archive.appendUInt16LE(0)           // general purpose flags
        archive.appendUInt16LE(0)           // method: stored
        archive.appendUInt16LE(0)           // mod time
        archive.appendUInt16LE(0)           // mod date
        archive.appendUInt32LE(checksum)
        archive.appendUInt32LE(UInt32(payload.count))
        archive.appendUInt32LE(UInt32(payload.count))
        archive.appendUInt16LE(UInt16(name.count))
        archive.appendUInt16LE(0)           // extra length
        archive.append(name)
        archive.append(payload)

        centralDirectory.appendUInt32LE(0x0201_4B50) // central directory header
        centralDirectory.appendUInt16LE(20)          // version made by
        centralDirectory.appendUInt16LE(20)          // version needed
        centralDirectory.appendUInt16LE(0)           // flags
        centralDirectory.appendUInt16LE(0)           // method: stored
        centralDirectory.appendUInt16LE(0)           // mod time
        centralDirectory.appendUInt16LE(0)           // mod date
        centralDirectory.appendUInt32LE(checksum)
        centralDirectory.appendUInt32LE(UInt32(payload.count))
        centralDirectory.appendUInt32LE(UInt32(payload.count))
        centralDirectory.appendUInt16LE(UInt16(name.count))
        centralDirectory.appendUInt16LE(0)           // extra length
        centralDirectory.appendUInt16LE(0)           // comment length
        centralDirectory.appendUInt16LE(0)           // disk number start
        centralDirectory.appendUInt16LE(0)           // internal attributes
        centralDirectory.appendUInt32LE(0)           // external attributes
        centralDirectory.appendUInt32LE(localHeaderOffset)
        centralDirectory.append(name)
    }

    let centralDirectoryOffset = UInt32(archive.count)
    archive.append(centralDirectory)

    archive.appendUInt32LE(0x0605_4B50) // end of central directory
    archive.appendUInt16LE(0)           // this disk
    archive.appendUInt16LE(0)           // central directory disk
    archive.appendUInt16LE(UInt16(entries.count))
    archive.appendUInt16LE(UInt16(entries.count))
    archive.appendUInt32LE(UInt32(centralDirectory.count))
    archive.appendUInt32LE(centralDirectoryOffset)
    archive.appendUInt16LE(0)           // comment length
    return archive
}

// MARK: - Tests

@Suite("ThemePackImporter — validation")
struct ThemePackImporterTests {

    @Test("Valid stored archive decodes the manifest")
    func validArchiveDecodesManifest() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON())
        ])
        let manifest = try ThemePackImporter().validate(data: archive)
        #expect(manifest.format == 1)
        #expect(manifest.id == "test-pack")
        #expect(manifest.name == "Test Pack")
        let palette = try #require(manifest.palette)
        #expect(palette == .holographicNight)
    }

    @Test("Missing palette token is rejected")
    func missingPaletteTokenIsRejected() throws {
        var palette = validPaletteJSON
        _ = palette.removeValue(forKey: "accent2")
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(palette: palette))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected missing palette token error")
        } catch let error as ThemePackError {
            #expect(error == .missingPaletteToken("accent2"))
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Unsupported format is rejected")
    func unsupportedFormatIsRejected() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(format: 2))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected unsupported format error")
        } catch let error as ThemePackError {
            #expect(error == .unsupportedFormat(2))
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Invalid palette colour is rejected")
    func invalidPaletteColourIsRejected() throws {
        var palette = validPaletteJSON
        palette["accent"] = "not-a-colour"
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(palette: palette))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected invalid palette error")
        } catch let error as ThemePackError {
            #expect(error == .invalidPalette)
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Entry with parent-directory traversal is rejected")
    func entryPathTraversalIsRejected() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON()),
            ("../escape.txt", Data("boom".utf8))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected unsafe entry path error")
        } catch let error as ThemePackError {
            #expect(error == .unsafeEntryPath("../escape.txt"))
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Entry with absolute path is rejected")
    func entryAbsolutePathIsRejected() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON()),
            ("/escape.txt", Data("boom".utf8))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected unsafe entry path error")
        } catch let error as ThemePackError {
            #expect(error == .unsafeEntryPath("/escape.txt"))
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Manifest font path traversal is rejected")
    func manifestFontPathTraversalIsRejected() throws {
        let archive = makeStoredZip(entries: [
            (
                "theme.json",
                try manifestJSON(font: [
                    "file": "fonts/../../evil.ttf",
                    "postScriptName": "Evil-Regular"
                ])
            )
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected unsafe manifest path error")
        } catch let error as ThemePackError {
            #expect(error == .unsafePath("fonts/../../evil.ttf"))
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Archive without theme.json is rejected")
    func missingManifestIsRejected() throws {
        let archive = makeStoredZip(entries: [
            ("fonts/Test.ttf", Data([0x00, 0x01, 0x00, 0x00]))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected missing manifest error")
        } catch let error as ThemePackError {
            #expect(error == .missingManifest)
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Example pack ember-dusk validates through the importer")
    func exampleEmberDuskPackValidates() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", emberDuskManifestData)
        ])
        let manifest = try ThemePackImporter().validate(data: archive)
        #expect(manifest.format == 1)
        #expect(manifest.id == "ember-dusk-example")
        #expect(manifest.name == "Ember Dusk (example)")
        #expect(manifest.author == "Lo-Bit")
        #expect(manifest.version == "1.0")
        #expect(manifest.font == nil)
        let palette = try #require(manifest.palette)
        #expect(palette == PixelPalette(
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
        ))
        let theme = try #require(manifest.makeTheme())
        #expect(theme.id == "ember-dusk-example")
        #expect(theme.name == "Ember Dusk (example)")
        #expect(theme.author == "Lo-Bit")
        #expect(theme.version == "1.0")
        #expect(theme.isBuiltIn == false)
        #expect(theme.fontPostScriptName == nil)
    }

    // MARK: - Pilot-only packs

    @Test("Manifest without palette but with a pilot decodes as a pilot-only pack")
    func manifestWithoutPaletteWithPilotDecodes() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let manifest = try ThemeManifest.decode(try manifestJSON(palette: nil, pilot: pilot))
        #expect(manifest.palette == nil)
        #expect(manifest.pilot?.id == "kai")
        #expect(manifest.makeTheme() == nil)
    }

    @Test("Pack without palette and without pilot keeps the missing palette field error")
    func packWithoutPaletteAndPilotIsRejected() throws {
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(palette: nil))
        ])
        do {
            _ = try ThemePackImporter().validate(data: archive)
            Issue.record("Expected missing palette error")
        } catch let error as ThemePackError {
            #expect(error == .invalidManifest("missing field palette"))
            #expect(error.localizedDescription == "theme.json is not valid: missing field palette")
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
    }

    @Test("Pilot-only pack validates through the importer")
    func pilotOnlyPackValidates() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(palette: nil, pilot: pilot)),
            ("pilot/base.png", try makePNG())
        ])
        let manifest = try ThemePackImporter().validate(data: archive)
        #expect(manifest.id == "test-pack")
        #expect(manifest.palette == nil)
        #expect(manifest.pilot?.id == "kai")
        #expect(manifest.pilot?.name == "Kai")
        #expect(manifest.makeTheme() == nil)
    }

    @Test("Pilot-only pack is skipped by installedPackThemes and its pilot is listed")
    func installedPackThemesSkipsPilotOnlyPack() throws {
        let id = "pilot-only-test-pack"
        let pilot: [String: Any] = [
            "id": "solo",
            "name": "Solo",
            "frames": ["base": "pilot/base.png"]
        ]
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(id: id, palette: nil, pilot: pilot)),
            ("pilot/base.png", try makePNG())
        ])
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(id).lobitpilot")
        try archive.write(to: url)
        let importer = ThemePackImporter()
        defer {
            try? importer.remove(id: id)
            try? FileManager.default.removeItem(at: url)
        }

        let theme = try importer.importPack(from: url)
        #expect(theme == nil)
        #expect(importer.installedPackThemes().contains(where: { $0.id == id }) == false)
        #expect(importer.installedPackPilots().contains(where: {
            $0.themeID == id && $0.pilotID == "solo" && $0.displayName == "Solo"
        }))
    }

    @Test("Pilot import rejects a pack without a pilot without installing it")
    func pilotImportRejectsPackWithoutPilot() throws {
        let id = "no-pilot-test-pack"
        let archive = makeStoredZip(entries: [
            ("theme.json", try manifestJSON(id: id))
        ])
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(id).lobittheme")
        try archive.write(to: url)
        let importer = ThemePackImporter()
        defer {
            try? importer.remove(id: id)
            try? FileManager.default.removeItem(at: url)
        }

        do {
            _ = try importer.importPilotPack(from: url)
            Issue.record("Expected missing pilot error")
        } catch let error as ThemePackError {
            #expect(error == .missingPilot)
            #expect(error.localizedDescription == "This pack has no pilot.")
        } catch {
            Issue.record("Expected ThemePackError, got \(error)")
        }
        #expect(importer.installedPackThemes().contains(where: { $0.id == id }) == false)
    }

    // MARK: - Pilot packs

    @Test("Valid pack with a pilot and all frames is accepted")
    func validPilotPackIsAccepted() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": [
                "base": "pilot/base.png",
                "blink": "pilot/blink.png",
                "sing": "pilot/sing.png",
                "glow": "pilot/glow.png"
            ],
            "sparkles": [[6, 18], [86, 24], [0, 0], [94, 126]]
        ]
        let entries: [(String, Data)] = [
            ("theme.json", try manifestJSON(pilot: pilot)),
            ("pilot/base.png", try makePNG()),
            ("pilot/blink.png", try makePNG()),
            ("pilot/sing.png", try makePNG()),
            ("pilot/glow.png", try makePNG())
        ]
        let manifest = try ThemePackImporter().validate(data: makeStoredZip(entries: entries))
        #expect(manifest.pilot?.id == "kai")
        #expect(manifest.pilot?.name == "Kai")
        #expect(manifest.pilot?.frames.base == "pilot/base.png")
        #expect(manifest.pilot?.frames.blink == "pilot/blink.png")
        #expect(manifest.pilot?.frames.sing == "pilot/sing.png")
        #expect(manifest.pilot?.frames.glow == "pilot/glow.png")
        #expect(manifest.pilot?.sparkles == [[6, 18], [86, 24], [0, 0], [94, 126]])
    }

    @Test("Pilot with only a base frame and no sparkles is accepted")
    func minimalPilotIsAccepted() throws {
        let pilot: [String: Any] = [
            "id": "solo",
            "name": "Solo",
            "frames": ["base": "pilot/base.png"]
        ]
        let manifest = try ThemePackImporter().validate(data: makeStoredZip(entries: [
            ("theme.json", try manifestJSON(pilot: pilot)),
            ("pilot/base.png", try makePNG())
        ]))
        #expect(manifest.pilot?.id == "solo")
        #expect(manifest.pilot?.frames.blink == nil)
        #expect(manifest.pilot?.frames.sing == nil)
        #expect(manifest.pilot?.frames.glow == nil)
        #expect(manifest.pilot?.sparkles == nil)
    }

    @Test("Pilot frame with the wrong size is rejected")
    func pilotFrameWrongSizeIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", try makePNG(width: 94, height: 127))]
        )
        #expect(error == .pilotFrameWrongSize("pilot/base.png"))
    }

    @Test("Pilot missing its base frame is rejected")
    func pilotMissingBaseFrameIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let error = packError(manifest: try manifestJSON(pilot: pilot))
        #expect(error == .missingPilotBaseFrame)
    }

    @Test("Pilot missing an optional frame is rejected")
    func pilotMissingOptionalFrameIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png", "blink": "pilot/blink.png"]
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", try makePNG())]
        )
        #expect(error == .missingPilotFrame("pilot/blink.png"))
    }

    @Test("Pilot frame that is not opaque is rejected")
    func pilotFrameNotOpaqueIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", try makePNG(alpha: 254))]
        )
        #expect(error == .pilotFrameNotOpaque("pilot/base.png"))
    }

    @Test("Pilot frame that is not a PNG is rejected")
    func pilotFrameNotPNGIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", Data("not a png".utf8))]
        )
        #expect(error == .pilotFrameNotPNG("pilot/base.png"))
    }

    @Test("Pilot frame above 256 KB is rejected")
    func pilotFrameTooLargeIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        var oversized = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        oversized.append(Data(repeating: 0, count: ThemePackImporter.maxPilotFrameBytes))
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", oversized)]
        )
        #expect(error == .pilotFrameTooLarge("pilot/base.png"))
    }

    @Test("Pilot unsafe frame path is rejected")
    func pilotUnsafePathIsRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/../evil.png"]
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", try makePNG())]
        )
        #expect(error == .unsafePilotPath("pilot/../evil.png"))
    }

    @Test("Reserved pilot ids are rejected")
    func reservedPilotIDsAreRejected() throws {
        for reserved in ["anna", "susie", "none"] {
            let pilot: [String: Any] = [
                "id": reserved,
                "name": "Copycat",
                "frames": ["base": "pilot/base.png"]
            ]
            let error = packError(
                manifest: try manifestJSON(pilot: pilot),
                extraEntries: [("pilot/base.png", try makePNG())]
            )
            #expect(error == .reservedPilotID(reserved))
        }
    }

    @Test("Invalid pilot id and name are rejected")
    func invalidPilotIDAndNameAreRejected() throws {
        let badID: [String: Any] = [
            "id": "Kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"]
        ]
        #expect(
            packError(
                manifest: try manifestJSON(pilot: badID),
                extraEntries: [("pilot/base.png", try makePNG())]
            ) == .invalidPilotID
        )
        let emptyName: [String: Any] = [
            "id": "kai",
            "name": "",
            "frames": ["base": "pilot/base.png"]
        ]
        #expect(
            packError(
                manifest: try manifestJSON(pilot: emptyName),
                extraEntries: [("pilot/base.png", try makePNG())]
            ) == .invalidPilotName
        )
        let longName: [String: Any] = [
            "id": "kai",
            "name": String(repeating: "a", count: 25),
            "frames": ["base": "pilot/base.png"]
        ]
        #expect(
            packError(
                manifest: try manifestJSON(pilot: longName),
                extraEntries: [("pilot/base.png", try makePNG())]
            ) == .invalidPilotName
        )
    }

    @Test("Too many pilot sparkles are rejected")
    func tooManyPilotSparklesAreRejected() throws {
        let pilot: [String: Any] = [
            "id": "kai",
            "name": "Kai",
            "frames": ["base": "pilot/base.png"],
            "sparkles": Array(repeating: [6, 18], count: 9)
        ]
        let error = packError(
            manifest: try manifestJSON(pilot: pilot),
            extraEntries: [("pilot/base.png", try makePNG())]
        )
        #expect(error == .tooManyPilotSparkles)
    }

    @Test("Pilot sparkles outside the frame are rejected")
    func pilotSparklesOutOfFrameAreRejected() throws {
        for point in [[-1, 0], [95, 0], [0, -1], [0, 127]] {
            let pilot: [String: Any] = [
                "id": "kai",
                "name": "Kai",
                "frames": ["base": "pilot/base.png"],
                "sparkles": [point]
            ]
            let error = packError(
                manifest: try manifestJSON(pilot: pilot),
                extraEntries: [("pilot/base.png", try makePNG())]
            )
            #expect(error == .pilotSparkleOutOfFrame)
        }
    }
}
