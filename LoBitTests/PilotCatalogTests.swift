// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Testing
@testable import LoBit

@Suite("PilotCatalog — sprites and catalog")
struct PilotCatalogTests {
    @Test("Both built-in sprites decode to 95x127 with valid palette indices")
    func spritesDecode() throws {
        for pilot in PilotCatalog.all {
            let sprite = pilot.sprite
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
    func patchesInsideBounds() {
        for pilot in PilotCatalog.all {
            let sprite = pilot.sprite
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
        #expect(PilotCatalog.all.map(\.id) == ["anna", "susie"])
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
}
