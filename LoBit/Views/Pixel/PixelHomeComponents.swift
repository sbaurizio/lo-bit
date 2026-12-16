// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftData
import SwiftSonic
import SwiftUI

// MARK: - Pinned tile

/// Pinned album/playlist tile for Home (prototype `.tile`): square pixel cover with a pin badge,
/// title underneath. Keeps the matched zoom transition and the collection context menu.
struct PixelHomePinnedTile: View {
    let item: PinnedItem
    let namespace: Namespace.ID

    @Environment(\.appContainer) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    private var homeNavDestination: HomeDestination {
        switch PinnedItemType(rawValue: item.itemType) {
        case .album:
            .albumById(id: item.itemId, name: item.displayName, subtitle: item.displaySubtitle, coverArtId: item.coverArtId, hasZoomSource: true)
        case .playlist:
            .playlistById(id: item.itemId, name: item.displayName, coverArtId: item.coverArtId, hasZoomSource: true)
        case .none:
            .albumById(id: item.itemId, name: item.displayName, subtitle: item.displaySubtitle, coverArtId: item.coverArtId, hasZoomSource: true)
        }
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let text = Color(pixelHex: palette.text)
        let background = Color(pixelHex: palette.bg)

        NavigationLink(value: homeNavDestination) {
            VStack(alignment: .leading, spacing: 4) {
                PixelCoverArt(coverArtId: item.coverArtId ?? item.itemId)
                    .aspectRatio(1, contentMode: .fit)
                    .loBitMatchedTransitionSource(id: item.itemId, in: namespace)
                    .overlay(alignment: .topTrailing) {
                        PixelIcon(.pin, size: 16, color: accent2)
                            .padding(2)
                            .background(background)
                            .padding(4)
                    }
                Text(item.displayName)
                    .pixelFont(.label)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .onAppear {
            Task { coverImage = await artworkImageCache.load(coverArtId: item.coverArtId ?? item.itemId) }
        }
        .lazyCollectionContextMenu(
            itemType: PinnedItemType(rawValue: item.itemType) ?? .album,
            itemId: item.itemId,
            displayName: item.displayName,
            displaySubtitle: item.displaySubtitle,
            coverArtId: item.coverArtId,
            coverImage: coverImage,
            favoriteType: item.itemType == PinnedItemType.album.rawValue ? .album : nil
        ) {
            let itemId = item.itemId
            switch PinnedItemType(rawValue: item.itemType) {
            case .album:
                if container?.serverState.isOnline == true,
                   let detail = try? await container?.libraryService.album(id: itemId) {
                    return detail.song?.map { DisplayableSong(from: $0) } ?? []
                }
                let tracks = (try? modelContext.fetch(
                    FetchDescriptor<DownloadedTrack>(
                        predicate: #Predicate { $0.albumId == itemId }
                    )
                )) ?? []
                return tracks
                    .sorted { ($0.trackNumber ?? Int.max) < ($1.trackNumber ?? Int.max) }
                    .map { DisplayableSong(from: $0) }
            case .playlist:
                if container?.serverState.isOnline == true,
                   let detail = try? await container?.libraryService.playlist(id: itemId) {
                    return (detail.entry ?? []).map { DisplayableSong(from: $0) }
                }
                let playlists = (try? modelContext.fetch(
                    FetchDescriptor<DownloadedPlaylist>(
                        predicate: #Predicate { $0.playlistId == itemId }
                    )
                )) ?? []
                let songIds = playlists.first?.songIds ?? []
                let allTracks = (try? modelContext.fetch(FetchDescriptor<DownloadedTrack>())) ?? []
                let trackBySongId = Dictionary(
                    allTracks.map { ($0.songId, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                return songIds.compactMap { trackBySongId[$0] }.map { DisplayableSong(from: $0) }
            case .none:
                return []
            }
        }
    }
}

// MARK: - Library row

/// One row of the Home Library panel (prototype `.lib-row`): 48 pt high, accent icon, name,
/// trailing chevron.
struct PixelHomeLibraryRow: View {
    let title: LocalizedStringKey
    let icon: PixelIconName

    var body: some View {
        let palette = ThemeStore.shared.palette

        HStack(spacing: 10) {
            PixelIcon(icon, size: 24, color: Color(pixelHex: palette.accent))
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(Color(pixelHex: palette.text))
                .lineLimit(1)
            Spacer(minLength: 0)
            PixelIcon(.chevronRight, size: 24, color: Color(pixelHex: palette.dim))
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - Recently Added card

/// Recently Added album card for Home (prototype `.card`): square pixel cover, title and artist.
/// Keeps the matched zoom transition and the collection context menu.
struct PixelHomeAlbumCard: View {
    let album: AlbumID3
    let namespace: Namespace.ID

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 5) {
            PixelCoverArt(coverArtId: album.coverArt ?? album.id)
                .aspectRatio(1, contentMode: .fit)
                .loBitMatchedTransitionSource(id: album.id, in: namespace)
            VStack(alignment: .leading, spacing: 1) {
                Text(album.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let artist = album.artist {
                    Text(artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .task(id: album.id) {
            coverImage = await artworkImageCache.load(coverArtId: album.coverArt ?? album.id)
        }
        .lazyCollectionContextMenu(
            itemType: .album,
            itemId: album.id,
            displayName: album.name,
            displaySubtitle: album.artist ?? "",
            coverArtId: album.coverArt,
            coverImage: coverImage,
            favoriteType: .album
        ) {
            let detail = try await container?.libraryService.album(id: album.id)
            return (detail?.song ?? []).map { DisplayableSong(from: $0) }
        }
    }
}

// MARK: - Recently Downloaded card

/// Recently Downloaded album/playlist card for Home (prototype `.dl-card`): 104 pt wide, square
/// pixel cover with a download badge, title and subtitle. Keeps the collection context menu.
struct PixelHomeDownloadedCard: View {
    let item: DownloadedItem
    let destination: HomeDestination

    @Environment(\.modelContext) private var modelContext
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let background = Color(pixelHex: palette.bg)

        NavigationLink(value: destination) {
            VStack(alignment: .leading, spacing: 4) {
                PixelCoverArt(coverArtId: item.coverArtId ?? item.itemId)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .bottomTrailing) {
                        PixelIcon(.downloadDone, size: 16, color: accent)
                            .padding(2)
                            .background(background)
                            .padding(4)
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name)
                        .pixelFont(.label)
                        .foregroundStyle(text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(width: 104, alignment: .leading)
        }
        .buttonStyle(.plain)
        .onAppear {
            Task { coverImage = await artworkImageCache.load(coverArtId: item.coverArtId ?? item.itemId) }
        }
        .lazyCollectionContextMenu(
            itemType: item.type == .album ? .album : .playlist,
            itemId: item.itemId,
            displayName: item.name,
            displaySubtitle: item.subtitle,
            coverArtId: item.coverArtId,
            coverImage: coverImage,
            favoriteType: item.type == .album ? .album : nil
        ) {
            switch item.type {
            case .album:
                let aid = item.itemId
                let tracks = (try? modelContext.fetch(
                    FetchDescriptor<DownloadedTrack>(
                        predicate: #Predicate { $0.albumId == aid }
                    )
                )) ?? []
                return tracks
                    .sorted { ($0.trackNumber ?? Int.max) < ($1.trackNumber ?? Int.max) }
                    .map { DisplayableSong(from: $0) }
            case .playlist:
                let pid = item.itemId
                let playlists = (try? modelContext.fetch(
                    FetchDescriptor<DownloadedPlaylist>(
                        predicate: #Predicate { $0.playlistId == pid }
                    )
                )) ?? []
                let songIds = playlists.first?.songIds ?? []
                let allTracks = (try? modelContext.fetch(FetchDescriptor<DownloadedTrack>())) ?? []
                let trackBySongId = Dictionary(
                    allTracks.map { ($0.songId, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                return songIds.compactMap { trackBySongId[$0] }.map { DisplayableSong(from: $0) }
            }
        }
    }
}

// MARK: - DownloadedItem

nonisolated struct DownloadedItem: Identifiable, Sendable {
    nonisolated enum ItemType: Sendable {
        case album
        case playlist
    }
    let id: String
    let itemId: String
    let type: ItemType
    let name: String
    let subtitle: String
    let coverArtId: String?
    let downloadedAt: Date
}
