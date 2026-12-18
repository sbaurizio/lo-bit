// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// The four tabs shown in the iPhone pixel tab bar.
nonisolated enum PixelTab: Hashable, CaseIterable, Sendable {
    case home
    case playlists
    case search
    case settings

    var title: LocalizedStringKey {
        switch self {
        case .home: return "Home"
        case .playlists: return "Playlists"
        case .search: return "Search"
        case .settings: return "Settings"
        }
    }

    var iconName: PixelIconName {
        switch self {
        case .home: return .house
        case .playlists: return .playlist
        case .search: return .search
        case .settings: return .gear
        }
    }
}

/// Pixel-art tab bar for iPhone (prototype `.tabbar`): four equal columns inside a panel.
struct PixelTabBar: View {
    @Binding var selection: PixelTab

    var body: some View {
        PixelPanel(padding: 0) {
            HStack(spacing: 0) {
                ForEach(PixelTab.allCases, id: \.self) { tab in
                    tabButton(tab)
                }
            }
            .frame(height: 62)
        }
    }

    private func tabButton(_ tab: PixelTab) -> some View {
        let palette = ThemeStore.shared.palette
        let isSelected = selection == tab
        let color = Color(pixelHex: isSelected ? palette.accent2 : palette.dim)

        return Button {
            selection = tab
        } label: {
            VStack(spacing: 2) {
                PixelIcon(tab.iconName, size: 24, color: color)
                Text(tab.title)
                    .pixelFont(.caption)
                    .foregroundStyle(color)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
