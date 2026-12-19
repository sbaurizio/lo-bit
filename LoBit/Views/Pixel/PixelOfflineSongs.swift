// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

// MARK: - Offline sort

extension SongSort {
    /// Orderings that make sense on downloaded tracks. Release date is a server-side field that
    /// `DownloadedTrack` never stores, so it falls back to title.
    nonisolated static var pixelOfflineApplicable: [SongSort] {
        [.title, .artist, .recentlyAdded]
    }

    /// The ordering actually applied to the offline list: every sort the local records can drive,
    /// with title as the fallback for server-only orderings.
    nonisolated var pixelOfflineEffective: SongSort {
        self == .releaseDate ? .title : self
    }
}

// MARK: - Snapshot

/// Derived songs and A–Z jump indexes for the offline list. Built only when the SwiftData query
/// results or the active sort change, never on every body evaluation.
private struct PixelOfflineSongsSnapshot {
    let songs: [DisplayableSong]
    let titleLetterIndex: [String: Int]

    static func make(tracks: [DownloadedTrack], sort: SongSort) -> PixelOfflineSongsSnapshot {
        let effectiveSort = sort.pixelOfflineEffective
        let ordered: [DownloadedTrack]
        switch effectiveSort {
        case .title, .releaseDate:
            ordered = tracks.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        case .artist:
            ordered = tracks.sorted {
                let byArtist = ($0.artist ?? "").localizedStandardCompare($1.artist ?? "")
                if byArtist != .orderedSame { return byArtist == .orderedAscending }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        case .recentlyAdded:
            // DownloadedTrack stores no server `created` date; when the file landed on this device
            // is the local equivalent of "recently added".
            ordered = tracks.sorted {
                if $0.downloadedAt != $1.downloadedAt { return $0.downloadedAt > $1.downloadedAt }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }

        let songs = ordered.map { DisplayableSong(from: $0) }
        var titleLetterIndex: [String: Int] = [:]
        titleLetterIndex.reserveCapacity(27)
        for (index, song) in songs.enumerated() {
            let letter = alphabetFirstLetter(of: song.title)
            if titleLetterIndex[letter] == nil { titleLetterIndex[letter] = index }
        }
        return PixelOfflineSongsSnapshot(songs: songs, titleLetterIndex: titleLetterIndex)
    }
}

/// Every field `DisplayableSong(from:)` copies plus `downloadedAt` (used by "Recently Added").
/// Comparing these stamps is a cheap pass; the sort and mapping run only when they change.
private nonisolated struct PixelOfflineSongsTrackStamp: Equatable, Sendable {
    let id: UUID
    let songId: String
    let title: String
    let artist: String?
    let albumId: String?
    let album: String?
    let artistId: String?
    let genre: String?
    let trackNumber: Int?
    let durationSeconds: Int?
    let coverArtId: String?
    let suffix: String?
    let downloadedAt: Date
    let replayGainTrackGain: Double?
    let replayGainTrackPeak: Double?
    let replayGainAlbumGain: Double?
    let replayGainAlbumPeak: Double?
    let replayGainBaseGain: Double?
    let replayGainFallbackGain: Double?
}

private nonisolated struct PixelOfflineSongsSignature: Equatable, Sendable {
    let sort: SongSort
    let tracks: [PixelOfflineSongsTrackStamp]
}

// MARK: - Offline songs content

/// Offline fallback for the Songs screen: the active server's downloaded tracks, rebuilt from
/// `DownloadedTrack` and played through the same local play path as the Downloads screen.
struct PixelOfflineSongsContent: View {
    let serverId: UUID
    let sort: SongSort

    @Environment(\.appContainer) private var container
    @Query private var tracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]
    @State private var cachedSignature: PixelOfflineSongsSignature?
    @State private var cachedSnapshot: PixelOfflineSongsSnapshot?
    #if os(iOS)
    /// Local filter typed in the pixel filter field under the play/shuffle row.
    @State private var pixelFilterQuery = ""
    #endif

    init(serverId: UUID, sort: SongSort) {
        self.serverId = serverId
        self.sort = sort
        let sid = serverId
        _tracks = Query(filter: #Predicate<DownloadedTrack> { track in track.serverId == sid })
    }

    private var signature: PixelOfflineSongsSignature {
        PixelOfflineSongsSignature(
            sort: sort.pixelOfflineEffective,
            tracks: tracks.map { track in
                PixelOfflineSongsTrackStamp(
                    id: track.id,
                    songId: track.songId,
                    title: track.title,
                    artist: track.artist,
                    albumId: track.albumId,
                    album: track.album,
                    artistId: track.artistId,
                    genre: track.genre,
                    trackNumber: track.trackNumber,
                    durationSeconds: track.durationSeconds,
                    coverArtId: track.coverArtId,
                    suffix: track.suffix,
                    downloadedAt: track.downloadedAt,
                    replayGainTrackGain: track.replayGainTrackGain,
                    replayGainTrackPeak: track.replayGainTrackPeak,
                    replayGainAlbumGain: track.replayGainAlbumGain,
                    replayGainAlbumPeak: track.replayGainAlbumPeak,
                    replayGainBaseGain: track.replayGainBaseGain,
                    replayGainFallbackGain: track.replayGainFallbackGain
                )
            }
        )
    }

    var body: some View {
        let currentSignature = signature
        let cached = cachedSignature == currentSignature ? cachedSnapshot : nil
        let snapshot = cached ?? PixelOfflineSongsSnapshot.make(tracks: tracks, sort: sort)
        Group {
            #if os(iOS)
            pixelBody(snapshot)
            #else
            legacyBody(snapshot)
            #endif
        }
        .onChange(of: currentSignature, initial: true) { _, newSignature in
            cachedSignature = newSignature
            cachedSnapshot = PixelOfflineSongsSnapshot.make(tracks: tracks, sort: sort)
        }
    }

    #if os(iOS)
    /// Pixel song list (prototype `.song-row`): same row component as the online Songs list,
    /// laid out lazily with the local A–Z jump index when ordered by title.
    @ViewBuilder
    private func pixelBody(_ snapshot: PixelOfflineSongsSnapshot) -> some View {
        let songs = snapshot.songs
        if songs.isEmpty {
            PixelSongsFavoritesEmptyScreen(
                title: "Songs",
                pixelIcon: .download,
                messageTitle: "No downloaded songs",
                subtitle: "Download albums or playlists to listen offline."
            )
        } else {
            let favoriteIds = Set(allFavorites.map(\.id))
            let filterQuery = PixelSongFilter.normalizedQuery(pixelFilterQuery)
            let isFiltering = !filterQuery.isEmpty
            let displayedSongs = isFiltering
                ? songs.filter { PixelSongFilter.matches($0, query: filterQuery) }
                : songs
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        PixelBigTitle("Songs")
                        PixelSongsPlayShuffleBar(
                            isPlayEnabled: !displayedSongs.isEmpty,
                            isShuffleEnabled: !displayedSongs.isEmpty,
                            onPlay: {
                                HapticFeedback.medium.trigger()
                                Task {
                                    guard !displayedSongs.isEmpty else { return }
                                    try? await container?.playerService.play(tracks: displayedSongs, startIndex: 0)
                                }
                            },
                            onShuffle: {
                                HapticFeedback.medium.trigger()
                                Task {
                                    guard !displayedSongs.isEmpty else { return }
                                    try? await container?.playerService.playShuffled(tracks: displayedSongs)
                                }
                            }
                        )
                        .padding(.bottom, 10)
                        PixelSearchField(
                            query: $pixelFilterQuery,
                            placeholder: "Filter songs",
                            accessibilityLabel: "Filter songs"
                        )
                        .padding(.bottom, 2)
                        PixelSectionHeader("Downloaded Songs")
                        if isFiltering && displayedSongs.isEmpty {
                            PixelNoMatchingSongsLine()
                        } else {
                            ForEach(displayedSongs.indices, id: \.self) { index in
                                let song = displayedSongs[index]
                                VStack(spacing: 0) {
                                    PixelSongsFavoritesSongRow(
                                        song: song,
                                        isFavorite: favoriteIds.contains("song:\(song.id)"),
                                        onDownload: nil,
                                        onRemoveDownload: { removeDownload(song.id) },
                                        isDownloading: false,
                                        onTap: { play(displayedSongs, at: index) }
                                    )
                                    if index < displayedSongs.count - 1 {
                                        PixelDivider()
                                    }
                                }
                                .songSwipeActions(song: song, onDownload: nil, presentation: .scrollView)
                                .id(index)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .pixelReadableWidth()
                }
                .scrollDismissesKeyboard(.immediately)
                .miniPlayerBottomMargin()
                .safeAreaInset(edge: .trailing, spacing: 0) {
                    // Local index built from the downloaded tracks, not the server's library index.
                    if !isFiltering && sort.pixelOfflineEffective == .title && songs.count >= 20 {
                        PixelAlphabetJumpBar(
                            availableLetters: Set(snapshot.titleLetterIndex.keys),
                            onLetterTap: { letter in
                                if let index = snapshot.titleLetterIndex[letter] {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        proxy.scrollTo(index, anchor: .top)
                                    }
                                }
                            }
                        )
                        .padding(.trailing, 4)
                    }
                }
            }
        }
    }
    #else
    /// macOS keeps its current list UI, listing the same downloaded songs from the local query.
    @ViewBuilder
    private func legacyBody(_ snapshot: PixelOfflineSongsSnapshot) -> some View {
        let songs = snapshot.songs
        if songs.isEmpty {
            EmptyStateView(
                systemImage: "arrow.down.circle",
                title: "No downloaded songs",
                subtitle: "Download albums or playlists to listen offline."
            )
        } else {
            let favoriteIds = Set(allFavorites.map(\.id))
            List {
                Section("Downloaded Songs") {
                    ForEach(songs.indices, id: \.self) { index in
                        let song = songs[index]
                        SongRow(
                            song: song,
                            index: index + 1,
                            showCoverArt: true,
                            isFavorite: favoriteIds.contains("song:\(song.id)"),
                            onDownload: nil,
                            onRemoveDownload: { removeDownload(song.id) },
                            isDownloading: false
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { play(songs, at: index) }
                    }
                }
            }
            .listStyle(.plain)
            .miniPlayerBottomMargin()
        }
    }
    #endif

    /// Same play path as the Downloads screen (downloaded album detail): play the local list
    /// starting at the tapped row.
    private func play(_ songs: [DisplayableSong], at index: Int) {
        Task {
            do {
                try await container?.playerService.play(tracks: songs, startIndex: index)
            } catch {
                Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
            }
        }
    }

    private func removeDownload(_ songId: String) {
        let serverId = serverId
        Task {
            do {
                try await container?.downloadService.remove(songId: songId, serverId: serverId)
            } catch {
                Logger.download.error("Offline Songs: removing download of '\(songId, privacy: .public)' failed: \(error, privacy: .public)")
            }
        }
    }
}

#if os(iOS)
// MARK: - Offline sort menu

/// Toolbar sort control used while offline: same look as `PixelSongsFavoritesSortMenu`, limited to
/// the orderings the downloaded records can actually apply.
struct PixelOfflineSongsSortMenu: View {
    @Binding var sort: SongSort
    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let effective = sort.pixelOfflineEffective

        Button {
            isPresented.toggle()
        } label: {
            PixelPanel(padding: 0) {
                HStack(spacing: 6) {
                    PixelIcon(.sort, size: 20, color: accent)
                    Text(verbatim: effective.label)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Sort songs"))
        .accessibilityValue(Text(verbatim: effective.label))
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
    }
}

/// Pixel dropdown panel for the offline sort menu: only the orderings available from
/// `DownloadedTrack` (release date needs server metadata and is hidden).
struct PixelOfflineSongsSortMenuPanel: View {
    @Binding var sort: SongSort
    @Binding var isPresented: Bool

    var body: some View {
        PixelMenuPanel(minWidth: 238) {
            PixelMenuHeader("Sort By")
            ForEach(Array(SongSort.pixelOfflineApplicable.enumerated()), id: \.element) { index, option in
                if index > 0 {
                    PixelDivider()
                }
                PixelMenuRow(
                    verbatim: option.label,
                    icon: PixelMenuIcon.forSystemImage(option.systemImage),
                    isSelected: sort.pixelOfflineEffective == option,
                    showsCheckmark: true
                ) {
                    sort = option
                    isPresented = false
                }
            }
        }
    }
}
#else
// MARK: - Offline sort menu (macOS)

/// macOS keeps its system menu; offline it only offers the orderings the downloads can apply.
struct PixelOfflineSongsMacSortMenu: View {
    @Binding var sort: SongSort

    var body: some View {
        Menu {
            Picker("Sort By", selection: $sort) {
                ForEach(SongSort.pixelOfflineApplicable, id: \.self) { option in
                    Label(option.label, systemImage: option.systemImage)
                        .tag(option)
                }
            }
        } label: {
            Label(sort.pixelOfflineEffective.label, systemImage: "arrow.up.arrow.down")
        }
    }
}
#endif
