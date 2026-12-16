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
    private(set) var installed: [PixelTheme]

    var palette: PixelPalette { theme.palette }

    private static let selectedIDKey = "pixelTheme.selectedID"
    private static let readableFontKey = "pixelTheme.readableFont"
    private static let reduceMotionKey = "pixelTheme.reduceMotion"
    private static let miniPlayerShowsPilotKey = "pixelTheme.miniPlayerShowsPilot"

    init() {
        let defaults = UserDefaults.standard
        let builtIn: [PixelTheme] = [.holographicNight]
        installed = builtIn
        if let storedID = defaults.string(forKey: Self.selectedIDKey),
           let match = builtIn.first(where: { $0.id == storedID }) {
            theme = match
        } else {
            theme = .holographicNight
        }
        readableFont = defaults.bool(forKey: Self.readableFontKey)
        reduceMotion = defaults.bool(forKey: Self.reduceMotionKey)
        miniPlayerShowsPilot = defaults.bool(forKey: Self.miniPlayerShowsPilotKey)
    }

    func select(_ id: String) {
        guard let match = installed.first(where: { $0.id == id }) else { return }
        theme = match
        UserDefaults.standard.set(id, forKey: Self.selectedIDKey)
    }
}
