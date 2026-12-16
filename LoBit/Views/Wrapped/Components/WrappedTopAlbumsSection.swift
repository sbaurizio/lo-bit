// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct WrappedTopAlbumsSection: View {
    let albums: [TopAlbumEntry]

    #if os(macOS)
    private let columns = [
        GridItem(.flexible(), spacing: LoBitSpacing.m),
        GridItem(.flexible(), spacing: LoBitSpacing.m),
        GridItem(.flexible(), spacing: LoBitSpacing.m)
    ]
    #else
    private let columns = [
        GridItem(.flexible(), spacing: LoBitSpacing.m),
        GridItem(.flexible(), spacing: LoBitSpacing.m)
    ]
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            Text("Top Albums")
                .font(.loBitSectionTitle)
            if albums.isEmpty {
                emptyLabel("No album data for this period.")
            } else {
                LazyVGrid(columns: columns, spacing: LoBitSpacing.m) {
                    ForEach(albums.prefix(6)) { album in
                        NavigationLink {
                            #if os(macOS)
                            AlbumDetailMacOS(albumId: album.albumId, albumName: album.title, coverArtId: album.albumId)
                            #else
                            AlbumDetailView(albumId: album.albumId, albumName: album.title, coverArtId: album.albumId)
                            #endif
                        } label: {
                            albumCard(album)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func albumCard(_ album: TopAlbumEntry) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        CoverArtView(id: album.albumId, size: 220, tier: .hero)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
                    .loBitCoverStyle(cornerRadius: LoBitCornerRadius.standard)
                rankBadge(album.rank)
                    .padding(LoBitSpacing.xs)
            }
            Text(album.title)
                .font(.loBitCellTitle)
                .lineLimit(1)
            Text(album.artistName)
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func medalColor(for rank: Int) -> Color {
        switch rank {
        case 1: return WrappedYearPalette.medalGold
        case 2: return WrappedYearPalette.medalSilver
        case 3: return WrappedYearPalette.medalBronze
        default: return LoBitColors.accent
        }
    }

    private func rankBadge(_ rank: Int) -> some View {
        let isMedal = rank <= 3
        return Text("#\(rank)")
            .font(.loBitCaption2)
            .fontWeight(.bold)
            .foregroundStyle(isMedal ? Color.black : Color.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                if isMedal {
                    Capsule().fill(medalColor(for: rank))
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
    }

    private func emptyLabel(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.loBitCaption)
            .foregroundStyle(.secondary)
    }
}
