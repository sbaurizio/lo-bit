// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation

nonisolated struct PixelTheme: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let author: String
    let version: String
    let palette: PixelPalette
    let fontPostScriptName: String?
    let isBuiltIn: Bool

    init(
        id: String,
        name: String,
        author: String,
        version: String,
        palette: PixelPalette,
        fontPostScriptName: String? = nil,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.author = author
        self.version = version
        self.palette = palette
        self.fontPostScriptName = fontPostScriptName
        self.isBuiltIn = isBuiltIn
    }

    static let holographicNight = PixelTheme(
        id: "holographic-night",
        name: "Holographic Night",
        author: "Lo-Bit",
        version: "1",
        palette: .holographicNight,
        fontPostScriptName: nil,
        isBuiltIn: true
    )

    static let heroPop = PixelTheme(
        id: "hero-pop",
        name: "Hero Pop",
        author: "Lo-Bit",
        version: "1",
        palette: .heroPop,
        fontPostScriptName: nil,
        isBuiltIn: true
    )

    static let emberDusk = PixelTheme(
        id: "ember-dusk",
        name: "Ember Dusk",
        author: "Lo-Bit",
        version: "1",
        palette: .emberDusk,
        fontPostScriptName: nil,
        isBuiltIn: true
    )

    static let sunsetShore = PixelTheme(
        id: "sunset-shore",
        name: "Sunset Shore",
        author: "Lo-Bit",
        version: "1",
        palette: .sunsetShore,
        fontPostScriptName: nil,
        isBuiltIn: true
    )

    /// Every theme that ships inside the app, in display order. Their ids are reserved:
    /// theme packs cannot use them, and they cannot be removed.
    static let builtIns: [PixelTheme] = [.holographicNight, .heroPop, .emberDusk, .sunsetShore]
    static let builtInIDs: Set<String> = Set(builtIns.map(\.id))
}
