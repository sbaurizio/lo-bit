// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import CoreText
import SwiftUI

enum PixelFont {
    private static var registered = false

    static func registerBundledFonts() {
        guard !registered else { return }
        registered = true
        guard let url = Bundle.main.url(forResource: "VT323-Regular", withExtension: "ttf") else {
            return
        }
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    static func font(_ role: PixelTextRole) -> Font {
        let store = ThemeStore.shared
        if store.readableFont {
            return .system(size: role.readableSize)
        }
        let postScriptName = store.theme.fontPostScriptName ?? "VT323-Regular"
        return .custom(postScriptName, fixedSize: role.pixelSize)
    }
}

enum PixelTextRole {
    case title
    case body
    case label
    case caption

    var pixelSize: CGFloat {
        switch self {
        case .title: return 36
        case .body: return 24
        case .label: return 20
        case .caption: return 16
        }
    }

    var readableSize: CGFloat {
        switch self {
        case .title: return 22
        case .body: return 16
        case .label: return 13
        case .caption: return 11
        }
    }
}

extension View {
    func pixelFont(_ role: PixelTextRole) -> some View {
        font(PixelFont.font(role))
    }
}
