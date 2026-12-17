// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftData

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

    private var displayAlbums: [DownloadedAlbumDisplay] {
        DownloadedAlbumMerger.merge(records: albums, tracks: tracks)
    }

    var body: some View {
        if displayAlbums.isEmpty && playlists.isEmpty {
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
            downloadedListMacOS
            #else
            downloadedListiOS
            #endif
        }
    }

    #if os(macOS)
    private var downloadedListMacOS: some View {
        ScrollViewReader { proxy in
            List {
                if !displayAlbums.isEmpty {
                    Section("Albums") {
                        ForEach(displayAlbums) { display in
                            NavigationLink(value: HomeDestination.downloadedAlbum(display)) {
                                HStack(spacing: LoBitSpacing.m) {
                                    CoverArtCard(id: display.coverArtId ?? display.albumId, size: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(display.name)
                                            .font(.loBitCellTitle)
                                            .lineLimit(1)
                                        if let artist = display.artist {
                                            Text(artist)
                                                .font(.loBitCellSubtitle)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Text("\(display.downloadedTracksCount) tracks")
                                            .font(.loBitCaption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, LoBitSpacing.xs)
                            }
                            .id(display.id)
                        }
                    }
                }

                if !playlists.isEmpty {
                    Section("Playlists") {
                        ForEach(playlists) { playlist in
                            NavigationLink(value: HomeDestination.playlistById(id: playlist.playlistId, name: playlist.name, coverArtId: playlist.coverArtId, hasZoomSource: false)) {
                                HStack(spacing: LoBitSpacing.m) {
                                    CoverArtCard(id: playlist.coverArtId ?? playlist.playlistId, size: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.loBitCellTitle)
                                            .lineLimit(1)
                                        Text("\(playlist.tracksCount) tracks\(playlist.isComplete ? "" : " (incomplete)")")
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

    private func albumSubtitle(_ display: DownloadedAlbumDisplay) -> Text {
        let tracksText = Text("\(display.downloadedTracksCount) tracks")
        if let artist = display.artist, !artist.isEmpty {
            return Text(verbatim: "\(artist) · ") + tracksText
        }
        return tracksText
    }

    private func playlistSubtitle(_ playlist: DownloadedPlaylist) -> Text {
        Text("\(playlist.tracksCount) tracks\(playlist.isComplete ? "" : " (incomplete)")")
    }

    /// Pixel-styled Downloads list: same section headings, rows, destinations and A–Z jump bar as
    /// the legacy list, drawn as checkered panels (prototype `.pbox.list`).
    private var downloadedListiOS: some View {
        let albums = displayAlbums
        let items = playlists
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PixelBigTitle("Downloads")
                    PixelDownloadQueueSection()

                    if !albums.isEmpty {
                        PixelSectionHeader("Albums")
                        PixelPanel(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(albums.enumerated()), id: \.element.id) { index, display in
                                    VStack(spacing: 0) {
                                        // Closure link: this screen can be pushed by a closure link (album/playlist download bar),
                                        // and a value push on top of that would land underneath it.
                                        NavigationLink {
                                            HomeDestinationView(destination: HomeDestination.downloadedAlbum(display))
                                        } label: {
                                            PixelDownloadsRadioDownloadRow(
                                                title: display.name,
                                                subtitle: albumSubtitle(display),
                                                coverArtId: display.coverArtId ?? display.albumId
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .id(display.id)

                                        if index < albums.count - 1 {
                                            PixelDivider()
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }

                    if !items.isEmpty {
                        PixelSectionHeader("Playlists")
                        PixelPanel(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, playlist in
                                    VStack(spacing: 0) {
                                        // Closure link: this screen can be pushed by a closure link (album/playlist download bar),
                                        // and a value push on top of that would land underneath it.
                                        NavigationLink {
                                            HomeDestinationView(destination: HomeDestination.playlistById(id: playlist.playlistId, name: playlist.name, coverArtId: playlist.coverArtId, hasZoomSource: false))
                                        } label: {
                                            PixelDownloadsRadioDownloadRow(
                                                title: playlist.name,
                                                subtitle: playlistSubtitle(playlist),
                                                coverArtId: playlist.coverArtId ?? playlist.playlistId
                                            )
                                        }
                                        .buttonStyle(.plain)

                                        if index < items.count - 1 {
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
                if albums.count >= 20 {
                    PixelAlphabetJumpBar(
                        availableLetters: albums.availableAlphabetLetters(keyPath: \.name),
                        onLetterTap: { letter in
                            if let id = firstAlphabetItemID(forLetter: letter, in: albums, keyPath: \.name) {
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
    #endif
}
