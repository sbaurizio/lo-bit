// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import Observation

@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    private(set) var theme: PixelTheme
    var readableFont: Bool {
        didSet {
            UserDefaults.standard.set(readableFont, forKey: Self.readableFontKey)
        }
    }
    var reduceMotion: Bool {
        didSet {
            UserDefaults.standard.set(reduceMotion, forKey: Self.reduceMotionKey)
        }
    }
    var miniPlayerShowsPilot: Bool {
        didSet {
            UserDefaults.standard.set(miniPlayerShowsPilot, forKey: Self.miniPlayerShowsPilotKey)
        }
    }
    /// How album covers are drawn where a view opts in (`PixelatedImage(respectsOriginalCovers:)`).
    var coverStyle: CoverStyle {
        didSet {
            UserDefaults.standard.set(coverStyle.rawValue, forKey: Self.coverStyleKey)
        }
    }
    /// Compatibility view of `coverStyle` for code written before the third style existed.
    var originalCovers: Bool {
        get { coverStyle == .original }
        set { coverStyle = newValue ? .original : .theme }
    }
    /// Selected pilot portrait id ("anna", "none" for no pilot; pack pilots can add more ids).
    var pilotId: String {
        didSet {
            UserDefaults.standard.set(pilotId, forKey: Self.pilotIdKey)
        }
    }
    /// Player layout: true keeps the pilot on the left and the cover on the right; false swaps them.
    var pilotOnLeft: Bool {
        didSet {
            UserDefaults.standard.set(pilotOnLeft, forKey: Self.pilotOnLeftKey)
        }
    }
    /// Cover-first player layout: true gives the large slot to the cover and shows the pilot as a
    /// narrow instrument rail; false keeps the pilot panel as the large element.
    var playerCoverFirst: Bool {
        didSet {
            UserDefaults.standard.set(playerCoverFirst, forKey: Self.playerCoverFirstKey)
        }
    }
    private(set) var installed: [PixelTheme]

    var palette: PixelPalette { theme.palette }

    /// True when a pilot portrait is shown; "none" hides it everywhere.
    var showsPilot: Bool { pilotId != Self.noPilotId }

    /// Human-readable name of the current pilot choice.
    var pilotDisplayName: String {
        switch pilotId {
        case "anna": return "Anna"
        case "susie": return "Susie"
        case "none": return "None"
        default: return pilotId
        }
    }

    static let defaultPilotId = "anna"
    static let noPilotId = "none"

    private static let selectedIDKey = "pixelTheme.selectedID"
    private static let readableFontKey = "pixelTheme.readableFont"
    private static let reduceMotionKey = "pixelTheme.reduceMotion"
    private static let miniPlayerShowsPilotKey = "pixelTheme.miniPlayerShowsPilot"
    private static let originalCoversKey = "pixelTheme.originalCovers"
    private static let coverStyleKey = "pixelTheme.coverStyle"
    private static let pilotIdKey = "pixelTheme.pilotId"
    private static let pilotOnLeftKey = "pixelTheme.pilotOnLeft"
    private static let playerCoverFirstKey = "pixelTheme.playerCoverFirst"

    init() {
        let defaults = UserDefaults.standard
        let packs = ThemePackImporter().installedPackThemes()
            .filter { !PixelTheme.builtInIDs.contains($0.id) }
        let all = PixelTheme.builtIns + packs
        installed = all
        if let storedID = defaults.string(forKey: Self.selectedIDKey),
           let match = all.first(where: { $0.id == storedID }) {
            theme = match
        } else {
            theme = .holographicNight
        }
        readableFont = defaults.bool(forKey: Self.readableFontKey)
        reduceMotion = defaults.bool(forKey: Self.reduceMotionKey)
        miniPlayerShowsPilot = defaults.bool(forKey: Self.miniPlayerShowsPilotKey)
        if let raw = defaults.string(forKey: Self.coverStyleKey), let style = CoverStyle(rawValue: raw) {
            coverStyle = style
        } else {
            // Before the cover style existed there was only the "Original covers" switch.
            coverStyle = defaults.bool(forKey: Self.originalCoversKey) ? .original : .theme
        }
        pilotId = defaults.string(forKey: Self.pilotIdKey) ?? Self.defaultPilotId
        pilotOnLeft = (defaults.object(forKey: Self.pilotOnLeftKey) as? Bool) ?? true
        playerCoverFirst = defaults.bool(forKey: Self.playerCoverFirstKey)
    }

    func select(_ id: String) {
        guard let match = installed.first(where: { $0.id == id }) else { return }
        theme = match
        UserDefaults.standard.set(id, forKey: Self.selectedIDKey)
    }

    /// Adds or replaces an imported pack and applies it.
    func addInstalledTheme(_ newTheme: PixelTheme) {
        guard !newTheme.isBuiltIn else { return }
        installed.removeAll { $0.id == newTheme.id }
        installed.append(newTheme)
        select(newTheme.id)
    }

    /// Forgets a pack whose folder was removed; falls back to the built-in theme if it was in use.
    func removeInstalledTheme(id: String) {
        guard !PixelTheme.builtInIDs.contains(id) else { return }
        installed.removeAll { $0.id == id }
        if theme.id == id {
            select(PixelTheme.holographicNight.id)
        }
    }
}

/// Cover rendering: pixelated in the theme palette (default), pixelated keeping the cover's own
/// colours, or the original image untouched.
nonisolated enum CoverStyle: String, CaseIterable, Sendable {
    case theme
    case pixelOriginal
    case original
}
