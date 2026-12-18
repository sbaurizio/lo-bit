// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Testing
import Foundation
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
    palette: [String: String] = validPaletteJSON,
    font: [String: String]? = nil
) throws -> Data {
    var object: [String: Any] = [
        "format": format,
        "id": id,
        "name": "Test Pack",
        "author": "Tester",
        "version": "1.0",
        "palette": palette
    ]
    if let font {
        object["font"] = font
    }
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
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
        #expect(manifest.palette == .holographicNight)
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
        #expect(manifest.palette == PixelPalette(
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
        let theme = manifest.makeTheme()
        #expect(theme.id == "ember-dusk-example")
        #expect(theme.name == "Ember Dusk (example)")
        #expect(theme.author == "Lo-Bit")
        #expect(theme.version == "1.0")
        #expect(theme.isBuiltIn == false)
        #expect(theme.fontPostScriptName == nil)
    }
}
