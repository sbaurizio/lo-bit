// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import Testing
@testable import LoBit

private func makeTestCGImage(red: UInt8, green: UInt8, blue: UInt8) -> CGImage? {
    let width = ThemeManifest.PilotEntry.frameWidth
    let height = ThemeManifest.PilotEntry.frameHeight
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for offset in stride(from: 0, to: bytes.count, by: 4) {
        bytes[offset] = red
        bytes[offset + 1] = green
        bytes[offset + 2] = blue
        bytes[offset + 3] = 255
    }
    guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(
        rawValue: CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
    )
    return CGImage(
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
    )
}

@Suite("PilotCatalog — sprites and catalog", .serialized)
struct PilotCatalogTests {
    @Test("Both built-in sprites decode to 95x127 with valid palette indices")
    func spritesDecode() throws {
        for pilot in PilotCatalog.builtIns {
            let sprite = try #require(pilot.sprite)
            #expect(sprite.width == 95)
            #expect(sprite.height == 127)
            #expect(sprite.alphabet.count == 32)
            #expect(sprite.palette.count == 32)
            #expect(sprite.rows.count == sprite.height)
            #expect(sprite.rows.allSatisfy { $0.count == sprite.width })

            let alphabet = Set(sprite.alphabet)
            let rowsUseKnownCharacters = sprite.rows.allSatisfy { row in
                row.allSatisfy { character in alphabet.contains(character) }
            }
            #expect(rowsUseKnownCharacters)

            let indices = try #require(sprite.pixelIndices)
            #expect(indices.count == sprite.width * sprite.height)
            #expect(indices.allSatisfy { $0 >= 0 && $0 < sprite.palette.count })
        }
    }

    @Test("Animation patches stay inside the sprite bounds")
    func patchesInsideBounds() throws {
        for pilot in PilotCatalog.builtIns {
            let sprite = try #require(pilot.sprite)
            for patch in [sprite.blinkPatch, sprite.singPatch] {
                #expect(!patch.isEmpty)
                for pixel in patch {
                    #expect(pixel.x >= 0 && pixel.x < sprite.width)
                    #expect(pixel.y >= 0 && pixel.y < sprite.height)
                    #expect(pixel.index >= 0 && pixel.index < sprite.palette.count)
                }
            }
            #expect(sprite.sparkles.count == 5)
            for sparkle in sprite.sparkles {
                #expect(sparkle.x >= 0 && sparkle.x < sprite.width)
                #expect(sparkle.y >= 0 && sparkle.y < sprite.height)
            }
            #expect(sprite.glowMinX >= 0 && sprite.glowMinX <= sprite.glowMaxX)
            #expect(sprite.glowMaxX < sprite.width)
            #expect(sprite.glowMinY >= 0 && sprite.glowMinY <= sprite.glowMaxY)
            #expect(sprite.glowMaxY < sprite.height)
            #expect(!sprite.glowColors.isEmpty)
            for (index, hex) in sprite.glowColors {
                #expect(index >= 0 && index < sprite.palette.count)
                #expect(hex <= 0xFFFFFF)
            }
        }
    }

    @Test("Catalog exposes Anna and Susie with their ids and display names")
    func catalogIDsAndNames() {
        #expect(PilotCatalog.builtIns.map(\.id) == ["anna", "susie"])
        #expect(PilotCatalog.anna.id == "anna")
        #expect(PilotCatalog.anna.displayName == "Anna")
        #expect(PilotCatalog.susie.id == "susie")
        #expect(PilotCatalog.susie.displayName == "Susie")
        #expect(PilotCatalog.pilot(id: "anna").id == "anna")
        #expect(PilotCatalog.pilot(id: "susie").id == "susie")
        #expect(PilotCatalog.displayName(for: "anna") == "Anna")
        #expect(PilotCatalog.displayName(for: "susie") == "Susie")
    }

    @Test("Unknown pilot ids fall back to Anna")
    func unknownIDFallsBackToAnna() {
        let fallback = PilotCatalog.pilot(id: "unknown-pilot")
        #expect(fallback.id == "anna")
        #expect(fallback.displayName == "Anna")
        #expect(fallback == PilotCatalog.anna)
        #expect(PilotCatalog.pilot(id: "none").id == "anna")
        #expect(PilotCatalog.displayName(for: "unknown-pilot") == "Anna")
    }

    @Test("Pack pilots join the catalog and render their frames directly")
    func packPilotJoinsCatalog() throws {
        let base = try #require(makeTestCGImage(red: 255, green: 0, blue: 0))
        let blink = try #require(makeTestCGImage(red: 0, green: 255, blue: 0))
        let sing = try #require(makeTestCGImage(red: 0, green: 0, blue: 255))
        let glow = try #require(makeTestCGImage(red: 255, green: 255, blue: 0))
        let frames = PilotPackFrames(base: base, blink: blink, sing: sing, glow: glow)
        let pack = InstalledPackPilot(
            themeID: "test-pack",
            themeName: "Test Pack",
            pilotID: "kai",
            displayName: "Kai",
            frames: frames,
            sparkles: [PilotPixel(x: 6, y: 18, index: 0)]
        )
        let partial = InstalledPackPilot(
            themeID: "partial-pack",
            themeName: "Partial Pack",
            pilotID: "solo",
            displayName: "Solo",
            frames: PilotPackFrames(base: base, blink: nil, sing: nil, glow: nil),
            sparkles: []
        )
        PilotCatalog.setInstalledPackPilots([pack, partial])
        defer { PilotCatalog.setPackPilots([]) }

        let packID = "pack:test-pack:kai"
        #expect(PilotCatalog.all.map(\.id) == ["anna", "susie", packID, "pack:partial-pack:solo"])
        let pilot = PilotCatalog.pilot(id: packID)
        #expect(pilot.id == packID)
        #expect(pilot.displayName == "Kai")
        #expect(pilot.frames != nil)
        #expect(pilot.sprite == nil)
        #expect(pilot.themeID == "test-pack")
        #expect(pilot.themeName == "Test Pack")
        #expect(pilot.sparkles == [PilotPixel(x: 6, y: 18, index: 0)])
        #expect(pilot.width == 95)
        #expect(pilot.height == 127)
        #expect(PilotCatalog.displayName(for: packID) == "Kai")
        #expect(PilotCatalog.packPilotName(forThemeID: "test-pack") == "Kai")
        #expect(PilotCatalog.packPilotName(forThemeID: "missing-pack") == nil)

        let baseImage = try #require(
            PilotSpriteCache.image(pilotId: packID, blink: false, sing: false, glow: false)
        )
        let blinkImage = try #require(
            PilotSpriteCache.image(pilotId: packID, blink: true, sing: false, glow: false)
        )
        let singImage = try #require(
            PilotSpriteCache.image(pilotId: packID, blink: false, sing: true, glow: false)
        )
        let glowImage = try #require(
            PilotSpriteCache.image(pilotId: packID, blink: false, sing: false, glow: true)
        )
        let singGlowImage = try #require(
            PilotSpriteCache.image(pilotId: packID, blink: true, sing: true, glow: true)
        )
        #expect(baseImage === base)
        #expect(blinkImage === blink)
        #expect(singImage === sing)
        #expect(glowImage === glow)
        #expect(singGlowImage === sing)

        let partialID = "pack:partial-pack:solo"
        let partialFallback = try #require(
            PilotSpriteCache.image(pilotId: partialID, blink: true, sing: true, glow: true)
        )
        #expect(partialFallback === base)

        let glowOnly = InstalledPackPilot(
            themeID: "glow-pack",
            themeName: "Glow Pack",
            pilotID: "lumen",
            displayName: "Lumen",
            frames: PilotPackFrames(base: base, blink: nil, sing: nil, glow: glow),
            sparkles: []
        )
        PilotCatalog.setInstalledPackPilots([pack, partial, glowOnly])
        let glowOnlyImage = try #require(
            PilotSpriteCache.image(pilotId: "pack:glow-pack:lumen", blink: false, sing: true, glow: true)
        )
        #expect(glowOnlyImage === glow)

        PilotCatalog.setPackPilots([])
        #expect(PilotCatalog.all.map(\.id) == ["anna", "susie"])
        #expect(PilotCatalog.pilot(id: packID) == PilotCatalog.anna)
        #expect(PilotCatalog.displayName(for: packID) == "Anna")
        #expect(PilotCatalog.packPilotName(forThemeID: "test-pack") == nil)
    }

    @Test("Stored pack pilot falls back to Anna when its pack is gone")
    func storedPackPilotFallsBackToAnna() {
        let available: Set<String> = ["anna", "susie"]
        #expect(ThemeStore.resolvedPilotID(stored: "pack:gone:kai", availablePilotIDs: available) == "anna")
        #expect(ThemeStore.resolvedPilotID(stored: "pack:test-pack:kai", availablePilotIDs: available.union(["pack:test-pack:kai"])) == "pack:test-pack:kai")
        #expect(ThemeStore.resolvedPilotID(stored: "susie", availablePilotIDs: available) == "susie")
        #expect(ThemeStore.resolvedPilotID(stored: "none", availablePilotIDs: available) == "none")
        #expect(ThemeStore.resolvedPilotID(stored: nil, availablePilotIDs: available) == "anna")
    }

    @Test("Pilot sings defaults to true when the preference is absent")
    func pilotSingsDefaultsToTrue() {
        let key = "pixelTheme.pilotSings"
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: key)
        let previousPilots = PilotCatalog.packPilots
        defaults.removeObject(forKey: key)
        defer {
            if let previous {
                defaults.set(previous, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
            PilotCatalog.setPackPilots(previousPilots)
        }

        let store = ThemeStore()
        #expect(store.pilotSings == true)
    }
}
