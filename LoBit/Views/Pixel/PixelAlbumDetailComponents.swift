// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

/// Live-download-aware pixel track rows for the album detail screen (prototype `.track-row`):
/// track number, title, artist when it differs from the album artist, favorite/download cues and
/// duration. Keeps the live `DownloadedTrack` / favorite queries and callbacks of `AlbumSongRows`,
/// but renders the pixel row instead of the shared `SongRow`.
struct PixelAlbumSongRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let albumArtist: String?
    let onTap: (Int) -> Void
    let onDownload: ((String) -> Void)?
    let onRemoveDownload: ((String) -> Void)?
    let onAddToPlaylist: ((DisplayableSong) -> Void)?

    @Query private var downloadedTracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]

    private var favoriteSongIds: Set<String> {
        Set(allFavorites.map(\.id))
    }

    init(
        songs: [DisplayableSong],
        albumId: String,
        serverId: UUID,
        downloadingIds: Set<String> = [],
        albumArtist: String? = nil,
        onTap: @escaping (Int) -> Void,
        onDownload: ((String) -> Void)? = nil,
        onRemoveDownload: ((String) -> Void)? = nil,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil
    ) {
        self.songs = songs
        self.downloadingIds = downloadingIds
        self.albumArtist = albumArtist
        self.onTap = onTap
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.onAddToPlaylist = onAddToPlaylist
        let aid = albumId
        let sid = serverId
        _downloadedTracks = Query(
            filter: #Predicate<DownloadedTrack> { track in
                track.albumId == aid && track.serverId == sid
            }
        )
    }

    private var downloadedSongIds: Set<String> {
        Set(downloadedTracks.map(\.songId))
    }

    private func showsArtist(_ song: DisplayableSong, albumArtist: String?) -> Bool {
        guard let artist = song.artist?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty else {
            return false
        }
        guard let albumArtist = albumArtist?.trimmingCharacters(in: .whitespacesAndNewlines), !albumArtist.isEmpty else {
            return true
        }
        return artist.caseInsensitiveCompare(albumArtist) != .orderedSame
    }

    var body: some View {
        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
            let liveDownloaded = downloadedSongIds.contains(song.id)
            let liveSong = song.withDownloaded(liveDownloaded)
            let isDownloading = downloadingIds.contains(song.id)
            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading) ? nil : onDownload.map { action in { action(song.id) } }
            let removeAction: (() -> Void)? = liveDownloaded ? onRemoveDownload.map { action in { action(song.id) } } : nil
            VStack(spacing: 0) {
                PixelAlbumTrackRow(
                    song: liveSong,
                    index: index + 1,
                    showArtist: showsArtist(song, albumArtist: albumArtist),
                    isFavorite: favoriteSongIds.contains("song:\(song.id)"),
                    onDownload: downloadAction,
                    onRemoveDownload: removeAction,
                    isDownloading: isDownloading,
                    onAddToPlaylist: onAddToPlaylist,
                    onTap: { onTap(index) }
                )
                .padding(.horizontal, LoBitSpacing.l)
                .songSwipeActions(song: liveSong, onDownload: downloadAction, presentation: .scrollView)
                if index < songs.count - 1 {
                    PixelDivider()
                        .padding(.horizontal, LoBitSpacing.l)
                }
            }
        }
    }
}

/// One pixel-art album track row (prototype `.track-row`): 28-pt number, title, optional artist
/// when it differs from the album artist, favorite/download cues and duration. Carries the same
/// context menu as the shared `SongRow` and routes the row tap through a plain Button.
struct PixelAlbumTrackRow: View {
    let song: DisplayableSong
    let index: Int
    var showArtist: Bool = true
    var isFavorite: Bool = false
    let onDownload: (() -> Void)?
    let onRemoveDownload: (() -> Void)?
    var isDownloading: Bool = false
    var onAddToPlaylist: ((DisplayableSong) -> Void)? = nil
    let onTap: () -> Void

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    init(
        song: DisplayableSong,
        index: Int,
        showArtist: Bool = true,
        isFavorite: Bool = false,
        onDownload: (() -> Void)? = nil,
        onRemoveDownload: (() -> Void)? = nil,
        isDownloading: Bool = false,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.song = song
        self.index = index
        self.showArtist = showArtist
        self.isFavorite = isFavorite
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.isDownloading = isDownloading
        self.onAddToPlaylist = onAddToPlaylist
        self.onTap = onTap
    }

    private var isOnline: Bool { container?.serverState.isOnline == true }
    private var isCurrentTrack: Bool { container?.playerState.currentTrack?.id == song.id }

    var body: some View {
        Button(action: onTap) {
            rowContent
        }
        .buttonStyle(.plain)
        .task(id: song.id) {
            coverImage = await artworkImageCache.load(coverArtId: song.coverArtId ?? song.id)
        }
        .contextMenu {
            Button {
                Task {
                    do {
                        try await container?.playerService.play(tracks: [song], startIndex: 0)
                    } catch {
                        Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
                    }
                }
            } label: {
                Label("Play", systemImage: "play.fill")
            }

            Button {
                Task { await container?.playerService.playNext(song) }
            } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }

            Button {
                Task { await container?.playerService.addToQueue(song) }
            } label: {
                Label("Add to Queue", systemImage: "text.append")
            }

            Button {
                startInstantMix(from: .song(id: song.id), using: container, startingWith: song)
            } label: {
                Label("Instant Mix", systemImage: instantMixSymbol)
            }

            Divider()

            SongShareButton(song: song)

            Divider()

            Button {
                onAddToPlaylist?(song)
            } label: {
                Label("Add to Playlist...", systemImage: "music.note.list")
            }
            .disabled(!isOnline)

            if !song.isDownloaded && !isDownloading, let action = onDownload {
                Button(action: action) {
                    Label("Download", systemImage: "arrow.down.circle")
                }
            }

            if song.isDownloaded, let action = onRemoveDownload {
                Button(role: .destructive, action: action) {
                    Label("Remove Download", systemImage: "trash")
                }
            }

            Divider()

            Button {
                let fav = isFavorite
                Task {
                    if fav {
                        try? await container?.favoritesService.unstar(itemType: .song, itemId: song.id)
                    } else {
                        try? await container?.favoritesService.star(itemType: .song, itemId: song.id)
                    }
                }
            } label: {
                Label(
                    isFavorite ? "Remove from Favorites" : "Add to Favorites",
                    systemImage: isFavorite ? "star.slash" : "star"
                )
            }
            .disabled(!isOnline)
        } preview: {
            SongContextPreview(coverImage: coverImage, song: song)
        }
    }

    private var rowContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        return HStack(spacing: 8) {
            Text(verbatim: "\(song.trackNumber ?? index)")
                .pixelFont(.label)
                .foregroundStyle(dim)
                .monospacedDigit()
                .frame(width: 28, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: song.title)
                    .pixelFont(.body)
                    .foregroundStyle(isCurrentTrack ? accent2 : text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if showArtist, let artist = song.artist, !artist.isEmpty {
                    Text(verbatim: artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if isFavorite {
                    PixelIcon(.heart, size: 16, color: accent2)
                        .accessibilityLabel("Favorite")
                }

                if song.isDownloaded {
                    PixelIcon(.downloadDone, size: 16, color: dim)
                } else if isDownloading {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 16, height: 16)
                        .tint(accent)
                }

                if song.duration > 0 {
                    Text(Duration.seconds(song.duration).formatted(.time(pattern: .minuteSecond)))
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 2)
        .frame(minHeight: 48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
