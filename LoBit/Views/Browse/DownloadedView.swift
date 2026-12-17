// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftData
import CoreGraphics

struct DownloadedView: View {
    @Environment(\.appContainer) private var container

    var body: some View {
        Group {
            if let serverId = container?.serverState.activeServer?.id {
                DownloadedContent(serverId: serverId)
            } else {
                #if os(iOS)
                pixelNoServerState
                #else
                EmptyStateView(
                    systemImage: "arrow.down.circle",
                    title: "No Server",
                    subtitle: "Connect to a server to manage downloads."
                )
                #endif
            }
        }
        #if os(iOS)
        .loBitContentWidth()
        .navigationTitle("")
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .pixelScreenBackground()
        .pixelBackButton()
        #else
        .loBitContentWidth()
        .navigationTitle("Downloads")
        #endif
    }

    #if os(iOS)
    /// Pixel-styled "No Server" state matching the legacy `EmptyStateView` content.
    private var pixelNoServerState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Downloads")
                PixelDownloadsRadioEmptyState(
                    icon: .download,
                    title: "No Server",
                    subtitle: "Connect to a server to manage downloads."
                )
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .miniPlayerBottomMargin()
    }
    #endif
}

// MARK: - Content

private struct DownloadedContent: View {
    let serverId: UUID
    @Query private var albums: [DownloadedAlbum]
    @Query private var playlists: [DownloadedPlaylist]
    @Query private var tracks: [DownloadedTrack]
    @State private var cachedSnapshot: DownloadedContentSnapshot?
    @State private var cachedSignature: DownloadedContentSignature?

    init(serverId: UUID) {
        self.serverId = serverId
        let sid = serverId
        _albums = Query(
            filter: #Predicate<DownloadedAlbum> { album in album.serverId == sid },
            sort: [SortDescriptor(\DownloadedAlbum.name)]
        )
        _playlists = Query(
            filter: #Predicate<DownloadedPlaylist> { playlist in playlist.serverId == sid },
            sort: [SortDescriptor(\DownloadedPlaylist.name)]
        )
        _tracks = Query(filter: #Predicate<DownloadedTrack> { track in track.serverId == sid })
    }

    /// Values that can change what the screen shows. Reading them is a cheap pass over the query
    /// results; the merge and row preparation run only when this signature changes.
    private var contentSignature: DownloadedContentSignature {
        DownloadedContentSignature(
            albums: albums.map {
                DownloadedAlbumStamp(
                    id: $0.id,
                    albumId: $0.albumId,
                    serverId: $0.serverId,
                    name: $0.name,
                    artist: $0.artist,
                    coverArtId: $0.coverArtId,
                    totalTracksCount: $0.totalTracksCount
                )
            },
            playlists: playlists.map {
                DownloadedPlaylistStamp(
                    id: $0.id,
                    playlistId: $0.playlistId,
                    serverId: $0.serverId,
                    name: $0.name,
                    coverArtId: $0.coverArtId,
                    tracksCount: $0.tracksCount,
                    totalTracksCount: $0.totalTracksCount
                )
            },
            tracks: tracks.map {
                DownloadedTrackStamp(
                    id: $0.id,
                    albumId: $0.albumId,
                    serverId: $0.serverId,
                    album: $0.album,
                    artist: $0.artist,
                    coverArtId: $0.coverArtId
                )
            }
        )
    }

    var body: some View {
        let signature = contentSignature
        let cached = cachedSignature == signature ? cachedSnapshot : nil
        let snapshot = cached
            ?? DownloadedContentSnapshot.make(albums: albums, playlists: playlists, tracks: tracks)
        Group {
            if snapshot.albumRows.isEmpty && snapshot.playlists.isEmpty {
                #if os(iOS)
                pixelEmptyState
                #else
                EmptyStateView(
                    systemImage: "arrow.down.circle",
                    title: "Nothing downloaded",
                    subtitle: "Albums and playlists you download will be available here, even offline."
                )
                #endif
            } else {
                #if os(macOS)
                downloadedListMacOS(snapshot)
                #else
                downloadedListiOS(snapshot)
                #endif
            }
        }
        .onChange(of: signature, initial: true) { _, newSignature in
            cachedSignature = newSignature
            cachedSnapshot = DownloadedContentSnapshot.make(albums: albums, playlists: playlists, tracks: tracks)
        }
    }

    #if os(macOS)
    private func downloadedListMacOS(_ snapshot: DownloadedContentSnapshot) -> some View {
        ScrollViewReader { proxy in
            List {
                if !snapshot.albumRows.isEmpty {
                    Section("Albums") {
                        ForEach(snapshot.albumRows, id: \.id) { row in
                            NavigationLink(value: HomeDestination.downloadedAlbum(row.display)) {
                                HStack(spacing: LoBitSpacing.m) {
                                    CoverArtCard(id: row.display.coverArtId ?? row.display.albumId, size: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.display.name)
                                            .font(.loBitCellTitle)
                                            .lineLimit(1)
                                        if let artist = row.display.artist {
                                            Text(artist)
                                                .font(.loBitCellSubtitle)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Text("\(row.display.downloadedTracksCount) tracks")
                                            .font(.loBitCaption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, LoBitSpacing.xs)
                            }
                            .id(row.id)
                        }
                    }
                }

                if !snapshot.playlists.isEmpty {
                    Section("Playlists") {
                        ForEach(snapshot.playlists, id: \.id) { playlist in
                            NavigationLink(value: HomeDestination.playlistById(id: playlist.playlistId, name: playlist.name, coverArtId: playlist.coverArtId, hasZoomSource: false)) {
                                HStack(spacing: LoBitSpacing.m) {
                                    CoverArtCard(id: playlist.coverArtId ?? playlist.playlistId, size: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.loBitCellTitle)
                                            .lineLimit(1)
                                        playlist.subtitle
                                            .font(.loBitCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, LoBitSpacing.xs)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
    #endif

    #if os(iOS)
    /// Pixel-styled "Nothing downloaded" state matching the legacy `EmptyStateView` content.
    private var pixelEmptyState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Downloads")
                PixelDownloadQueueSection()
                PixelDownloadsRadioEmptyState(
                    icon: .download,
                    title: "Nothing downloaded",
                    subtitle: "Albums and playlists you download will be available here, even offline."
                )
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .miniPlayerBottomMargin()
    }

    /// Pixel-styled Downloads list: same section headings, rows, destinations and A–Z jump bar as
    /// the legacy list, drawn as checkered panels (prototype `.pbox.list`).
    private func downloadedListiOS(_ snapshot: DownloadedContentSnapshot) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PixelBigTitle("Downloads")
                    PixelDownloadQueueSection()

                    if !snapshot.albumRows.isEmpty {
                        PixelSectionHeader("Albums")
                        PixelDownloadsListPanel {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(snapshot.albumRows.enumerated()), id: \.element.id) { index, row in
                                    VStack(spacing: 0) {
                                        // Closure link: this screen can be pushed by a closure link (album/playlist download bar),
                                        // and a value push on top of that would land underneath it.
                                        NavigationLink {
                                            HomeDestinationView(destination: HomeDestination.downloadedAlbum(row.display))
                                        } label: {
                                            PixelDownloadsRadioDownloadRow(
                                                title: row.display.name,
                                                subtitle: row.subtitle,
                                                subtitleIdentity: row.subtitleIdentity,
                                                coverArtId: row.coverArtId
                                            )
                                            .equatable()
                                        }
                                        .buttonStyle(.plain)
                                        .id(row.id)

                                        if index < snapshot.albumRows.count - 1 {
                                            PixelDivider()
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    if !snapshot.playlists.isEmpty {
                        PixelSectionHeader("Playlists")
                        PixelDownloadsListPanel {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(snapshot.playlists.enumerated()), id: \.element.id) { index, playlist in
                                    VStack(spacing: 0) {
                                        // Closure link: this screen can be pushed by a closure link (album/playlist download bar),
                                        // and a value push on top of that would land underneath it.
                                        NavigationLink {
                                            HomeDestinationView(destination: HomeDestination.playlistById(id: playlist.playlistId, name: playlist.name, coverArtId: playlist.coverArtId, hasZoomSource: false))
                                        } label: {
                                            PixelDownloadsRadioDownloadRow(
                                                title: playlist.name,
                                                subtitle: playlist.subtitle,
                                                subtitleIdentity: playlist.subtitleIdentity,
                                                coverArtId: playlist.coverArtId ?? playlist.playlistId
                                            )
                                            .equatable()
                                        }
                                        .buttonStyle(.plain)

                                        if index < snapshot.playlists.count - 1 {
                                            PixelDivider()
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .miniPlayerBottomMargin()
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if snapshot.albumRows.count >= 20 {
                    PixelAlphabetJumpBar(
                        availableLetters: snapshot.albumLetters,
                        onLetterTap: { letter in
                            if let id = snapshot.albumFirstIDByLetter[letter] {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    proxy.scrollTo(id, anchor: .top)
                                }
                            }
                        }
                    )
                    .padding(.trailing, 4)
                }
            }
        }
    }

    /// Checkered list panel with the same look as `PixelPanel`, tiled from a 4x4 image so a long
    /// Downloads list stays cheap to draw while scrolling.
    private struct PixelDownloadsListPanel<Content: View>: View {
        private let content: Content

        init(@ViewBuilder content: () -> Content) {
            self.content = content()
        }

        var body: some View {
            let palette = ThemeStore.shared.palette
            let backgroundColor = Color(pixelHex: palette.bg)
            let tileImage = Self.tileImage(palette: palette).map { Image(decorative: $0, scale: 1) }

            content
                .background {
                    Canvas { context, size in
                        let rect = Path(CGRect(origin: .zero, size: size))
                        if let tileImage {
                            context.fill(rect, with: .tiledImage(tileImage))
                        } else {
                            context.fill(rect, with: .color(backgroundColor))
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlay {
                    PixelClippedRectangle()
                        .stroke(Color(pixelHex: palette.line), lineWidth: 2)
                        .padding(1)
                        .allowsHitTesting(false)
                }
                .clipShape(PixelClippedRectangle())
        }

        private static func tileImage(palette: PixelPalette) -> CGImage? {
            guard let background = PixelRGB(hex: palette.bg),
                  let panel = PixelRGB(hex: palette.panel) else { return nil }

            let side = 4
            var pixels = [UInt8](repeating: 0, count: side * side * 4)
            for y in 0..<side {
                for x in 0..<side {
                    let cell = ((x / 2) + (y / 2)) % 2 == 0 ? panel : background
                    let index = (y * side + x) * 4
                    pixels[index] = cell.r
                    pixels[index + 1] = cell.g
                    pixels[index + 2] = cell.b
                    pixels[index + 3] = 255
                }
            }

            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
            return pixels.withUnsafeMutableBytes { rawBuffer -> CGImage? in
                guard let baseAddress = rawBuffer.baseAddress,
                      let context = CGContext(
                          data: baseAddress,
                          width: side,
                          height: side,
                          bitsPerComponent: 8,
                          bytesPerRow: side * 4,
                          space: colorSpace,
                          bitmapInfo: bitmapInfo
                      ) else { return nil }
                return context.makeImage()
            }
        }
    }
    #endif
}

// MARK: - Derived data cache

private nonisolated struct DownloadedAlbumStamp: Equatable, Sendable {
    let id: UUID
    let albumId: String
    let serverId: UUID
    let name: String
    let artist: String?
    let coverArtId: String?
    let totalTracksCount: Int
}

private nonisolated struct DownloadedPlaylistStamp: Equatable, Sendable {
    let id: UUID
    let playlistId: String
    let serverId: UUID
    let name: String
    let coverArtId: String?
    let tracksCount: Int
    let totalTracksCount: Int
}

private nonisolated struct DownloadedTrackStamp: Equatable, Sendable {
    let id: UUID
    let albumId: String?
    let serverId: UUID
    let album: String?
    let artist: String?
    let coverArtId: String?
}

private nonisolated struct DownloadedContentSignature: Equatable, Sendable {
    let albums: [DownloadedAlbumStamp]
    let playlists: [DownloadedPlaylistStamp]
    let tracks: [DownloadedTrackStamp]
}

private nonisolated struct DownloadedAlbumTrackKey: Hashable, Sendable {
    let albumId: String
    let serverId: UUID
}

private struct DownloadedAlbumRowData {
    let id: String
    let display: DownloadedAlbumDisplay
    let coverArtId: String
    let subtitle: Text
    let subtitleIdentity: String
}

private struct DownloadedPlaylistRowData {
    let id: UUID
    let playlistId: String
    let name: String
    let coverArtId: String?
    let subtitle: Text
    let subtitleIdentity: String
}

/// Derived albums, playlist rows, precomputed subtitles and jump-bar indexes. Built only when
/// the SwiftData query results change, not on every body evaluation.
private struct DownloadedContentSnapshot {
    let albumRows: [DownloadedAlbumRowData]
    let playlists: [DownloadedPlaylistRowData]
    let albumLetters: Set<String>
    let albumFirstIDByLetter: [String: String]

    static func make(
        albums: [DownloadedAlbum],
        playlists: [DownloadedPlaylist],
        tracks: [DownloadedTrack]
    ) -> DownloadedContentSnapshot {
        let displays = mergeAlbums(records: albums, tracks: tracks)
        var albumRows: [DownloadedAlbumRowData] = []
        albumRows.reserveCapacity(displays.count)
        var albumLetters: Set<String> = []
        var firstIDByLetter: [String: String] = [:]

        for display in displays {
            let subtitle = albumSubtitle(display)
            let artist = display.artist ?? ""
            albumRows.append(
                DownloadedAlbumRowData(
                    id: display.id,
                    display: display,
                    coverArtId: display.coverArtId ?? display.albumId,
                    subtitle: subtitle,
                    subtitleIdentity: "\(artist)|\(display.downloadedTracksCount)"
                )
            )
            let letter = alphabetFirstLetter(of: display.name)
            albumLetters.insert(letter)
            if firstIDByLetter[letter] == nil {
                firstIDByLetter[letter] = display.id
            }
        }

        let playlistRows = playlists.map { playlist -> DownloadedPlaylistRowData in
            let isComplete = playlist.isComplete
            return DownloadedPlaylistRowData(
                id: playlist.id,
                playlistId: playlist.playlistId,
                name: playlist.name,
                coverArtId: playlist.coverArtId,
                subtitle: Text("\(playlist.tracksCount) tracks\(isComplete ? "" : " (incomplete)")"),
                subtitleIdentity: "\(playlist.tracksCount)|\(isComplete)"
            )
        }

        return DownloadedContentSnapshot(
            albumRows: albumRows,
            playlists: playlistRows,
            albumLetters: albumLetters,
            albumFirstIDByLetter: firstIDByLetter
        )
    }

    private static func albumSubtitle(_ display: DownloadedAlbumDisplay) -> Text {
        let tracksText = Text("\(display.downloadedTracksCount) tracks")
        if let artist = display.artist, !artist.isEmpty {
            return Text(verbatim: "\(artist) · ") + tracksText
        }
        return tracksText
    }

    /// Same projection as `DownloadedAlbumMerger.merge(records:tracks:)`, in one pass over the
    /// tracks instead of filtering all tracks for every album record.
    private static func mergeAlbums(
        records: [DownloadedAlbum],
        tracks: [DownloadedTrack]
    ) -> [DownloadedAlbumDisplay] {
        var trackCounts: [DownloadedAlbumTrackKey: Int] = [:]
        var partialAlbums: [String: (first: DownloadedTrack, count: Int)] = [:]

        for track in tracks {
            guard let albumId = track.albumId else { continue }
            trackCounts[DownloadedAlbumTrackKey(albumId: albumId, serverId: track.serverId), default: 0] += 1
            if var existing = partialAlbums[albumId] {
                existing.count += 1
                partialAlbums[albumId] = existing
            } else {
                partialAlbums[albumId] = (first: track, count: 1)
            }
        }

        var byAlbumId: [String: DownloadedAlbumDisplay] = [:]
        for record in records {
            let trackCount = trackCounts[DownloadedAlbumTrackKey(albumId: record.albumId, serverId: record.serverId)] ?? 0
            byAlbumId[record.albumId] = DownloadedAlbumDisplay(
                id: record.albumId,
                albumId: record.albumId,
                serverId: record.serverId,
                name: record.name,
                artist: record.artist,
                coverArtId: record.coverArtId,
                downloadedTracksCount: trackCount,
                totalTracksCount: record.totalTracksCount,
                hasFullDownloadIntent: true
            )
        }

        for (albumId, group) in partialAlbums where byAlbumId[albumId] == nil {
            let first = group.first
            byAlbumId[albumId] = DownloadedAlbumDisplay(
                id: albumId,
                albumId: albumId,
                serverId: first.serverId,
                name: first.album ?? "Unknown Album",
                artist: first.artist,
                coverArtId: first.coverArtId,
                downloadedTracksCount: group.count,
                totalTracksCount: nil,
                hasFullDownloadIntent: false
            )
        }

        return byAlbumId.values.sorted { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}
