// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// The three tabs shown in the iPhone pixel tab bar.
nonisolated enum PixelTab: Hashable, CaseIterable, Sendable {
    case home
    case discover
    case search

    var title: LocalizedStringKey {
        switch self {
        case .home: return "Home"
        case .discover: return "Discover"
        case .search: return "Search"
        }
    }

    var iconName: PixelIconName {
        switch self {
        case .home: return .house
        case .discover: return .sparkles
        case .search: return .search
        }
    }
}

/// Pixel-art tab bar for iPhone (prototype `.tabbar`): three equal columns inside a panel.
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
                PixelIcon(tab.iconName, size: 32, color: color)
                Text(tab.title)
                    .pixelFont(.label)
                    .foregroundStyle(color)
                    .textCase(.uppercase)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
