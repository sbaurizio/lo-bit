// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftSonic
import SwiftData
import OSLog

// MARK: - Mode

enum AlbumDetailMode: Sendable {
    case full           // show all album songs (default — online catalog browsing)
    case downloadedOnly // show only downloaded tracks (Downloads/Offline contexts for purely-partial albums)
}

struct AlbumDetailView: View {
    private let albumId: String
    private let initialName: String
    private let coverArtId: String?
    private let initialDominantColor: Color
    private let initialCoverImage: PlatformImage?
    private let zoomSourceId: String?
    private let zoomNamespace: Namespace.ID?
    private let mode: AlbumDetailMode

    init(album: AlbumID3, zoomSourceId: String? = nil, zoomNamespace: Namespace.ID? = nil, coverArtId: String? = nil, initialDominantColor: Color = .clear, initialCoverImage: PlatformImage? = nil, mode: AlbumDetailMode = .full) {
        albumId = album.id
        initialName = album.name
        self.coverArtId = coverArtId
        self.initialDominantColor = initialDominantColor
        self.initialCoverImage = initialCoverImage
        let cid = "album:\(album.id)"
        let aid = album.id
        _albumFavoriteMatches = Query(filter: #Predicate<FavoriteRecord> { $0.id == cid })
        _downloadedAlbumTracks = Query(filter: #Predicate<DownloadedTrack> { $0.albumId == aid })
        self.zoomSourceId = zoomSourceId
        self.zoomNamespace = zoomNamespace
        self.mode = mode
        _dominantColor = State(initialValue: initialDominantColor)
    }

    init(albumId: String, albumName: String, zoomSourceId: String? = nil, zoomNamespace: Namespace.ID? = nil, coverArtId: String? = nil, initialDominantColor: Color = .clear, initialCoverImage: PlatformImage? = nil, mode: AlbumDetailMode = .full) {
        self.albumId = albumId
        self.initialName = albumName
        self.coverArtId = coverArtId
        self.initialDominantColor = initialDominantColor
        self.initialCoverImage = initialCoverImage
        let cid = "album:\(albumId)"
        let aid = albumId
        _albumFavoriteMatches = Query(filter: #Predicate<FavoriteRecord> { $0.id == cid })
        _downloadedAlbumTracks = Query(filter: #Predicate<DownloadedTrack> { $0.albumId == aid })
        self.zoomSourceId = zoomSourceId
        self.zoomNamespace = zoomNamespace
        self.mode = mode
        _dominantColor = State(initialValue: initialDominantColor)
    }

    @Environment(\.appContainer) private var container
    @Environment(DominantColorExtractor.self) private var colorExtractor
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var viewModel: AlbumDetailViewModel?
    @State private var dominantColor: Color = .clear
    @State private var showDeleteAlert = false
    @State private var songToAddToPlaylist: DisplayableSong?
    @State private var showThemeColorPicker = false
    @State private var pendingDownloadRequest: AlbumDownloadRequest?
    @State private var isAlbumPinned = false
    @State private var showPinLimitAlert = false
    @State private var showAlbumMoreMenu = false
    @State private var albumMoreMenuAnchor: CGRect = .zero
    #if os(iOS)
    /// Keeps one swiped track row open at a time.
    @State private var swipeGroup = SwipeRevealGroup()
    #endif
    /// The cover full-frame. Presented with the app's zoom transition, so it grows out of the
    /// hero rather than fading in over it.
    @State private var isCoverExpanded = false
    @Namespace private var coverZoom
    @Query private var albumFavoriteMatches: [FavoriteRecord]
    @Query private var downloadedAlbumTracks: [DownloadedTrack]

    private var isAlbumFavorite: Bool { !albumFavoriteMatches.isEmpty }
    private var downloadedCount: Int { downloadedAlbumTracks.count }
    private var isOnline: Bool { container?.serverState.isOnline == true }
    /// Cover id the album theme is keyed on — the colour override is stored under the same id so it takes effect.
    private var albumCoverId: String { viewModel?.coverArtId ?? coverArtId ?? albumId }
    /// Every cover id the override must cover so it's resolved from ANY surface: the album cover + each song's
    /// own cover id (these can differ from the album's while pointing at the same artwork — e.g. the full player).
    private var albumThemeIds: [String] {
        [albumCoverId] + (viewModel?.songs.compactMap { $0.coverArtId } ?? [])
    }
    /// Drops the manual override and falls back to the colour extracted from the cover.
    private func resetThemeColor() {
        colorExtractor.setColorOverride(nil, forIds: albumThemeIds)
        dominantColor = colorExtractor.cachedColor(for: albumCoverId) ?? dominantColor
    }
    /// The skeleton stands in for content we do not have yet — never for content we do.
    /// `displaySongs()` already falls back to the downloaded copy, and a load can stay in flight
    /// for a minute on a connection that resolves but never answers, so checking it first is what
    /// keeps a downloaded album readable the whole time.
    private func isLoadingSkeleton(_ songs: [DisplayableSong]) -> Bool {
        guard songs.isEmpty else { return false }
        return viewModel == nil || (viewModel?.isLoading == true && viewModel?.songs.isEmpty == true)
    }

    private var effectiveInitialImage: PlatformImage? {
        initialCoverImage ?? artworkImageCache.cachedImage(for: coverArtId ?? albumId)
    }

    // MARK: - Song filtering

    private var offlineFallbackSongs: [DisplayableSong] {
        downloadedAlbumTracks
            .sorted { ($0.trackNumber ?? Int.max) < ($1.trackNumber ?? Int.max) }
            .map { DisplayableSong(from: $0) }
    }

    private func filteredSongs(_ vmSongs: [DisplayableSong]) -> [DisplayableSong] {
        switch mode {
        case .full:
            return vmSongs
        case .downloadedOnly:
            let downloadedIds = Set(downloadedAlbumTracks.map(\.songId))
            return vmSongs.filter { downloadedIds.contains($0.id) }
        }
    }

    private func displaySongs() -> [DisplayableSong] {
        switch mode {
        case .downloadedOnly:
            if let vm = viewModel, vm.error == nil, !vm.songs.isEmpty {
                return filteredSongs(vm.songs)
            }
            return offlineFallbackSongs
        case .full:
            // Prefer the VM's catalog list, but back-stop with downloaded tracks whenever
            // the VM produced nothing — whether it errored OR returned an empty-success
            // payload (captive proxy / Cloudflare-WARP). This is the view-level safety net
            // that keeps a downloaded album readable through normal nav, not just Downloads.
            if let vm = viewModel, !vm.songs.isEmpty {
                return vm.songs
            }
            return offlineFallbackSongs
        }
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)

        return ScrollView {
            LazyVStack(spacing: 0) {
                let songs = displaySongs()
                albumHeader(vm: viewModel, songs: songs)
                    .frame(maxWidth: .infinity)

                if isLoadingSkeleton(songs) {
                    skeletonRows
                } else if let vm = viewModel {
                    if songs.isEmpty {
                        if mode == .downloadedOnly {
                            EmptyStateView(
                                systemImage: "arrow.down.circle.slash",
                                title: "No Downloaded Tracks",
                                subtitle: "No tracks from this album have been downloaded."
                            )
                        } else if let error = vm.error {
                            EmptyStateView(
                                systemImage: "exclamationmark.triangle",
                                title: "Unable to Load Album",
                                subtitle: LocalizedStringKey(error.displayMessage),
                                action: error.retryAction { Task { await vm.load() } }
                            )
                        } else {
                            EmptyStateView(
                                systemImage: "music.note",
                                title: "No Tracks",
                                subtitle: "This album doesn't have any tracks yet."
                            )
                        }
                    } else if let serverId = container?.serverState.activeServer?.id {
                        PixelAlbumSongRows(
                            songs: songs,
                            albumId: albumId,
                            serverId: serverId,
                            downloadingIds: vm.downloadingIds,
                            albumArtist: vm.artistName,
                            onTap: { index in
                                Task {
                                    do {
                                        try await container?.playerService.play(tracks: songs, startIndex: index)
                                    } catch {
                                        Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
                                    }
                                }
                            },
                            onDownload: (mode == .downloadedOnly || vm.isOffline || vm.isDownloadingAlbum) ? nil : { songId in
                                Task { await vm.downloadSong(id: songId) }
                            },
                            onRemoveDownload: { songId in
                                Task { try? await container?.downloadService.remove(songId: songId, serverId: serverId) }
                            },
                            onAddToPlaylist: { song in songToAddToPlaylist = song }
                        )
                    } else {
                        // No active server yet — it is still being restored from disk. The rows'
                        // two @Query predicates are keyed on the server id, so show the skeleton
                        // rather than build them on an id that matches nothing.
                        skeletonRows
                    }
                }
            }
        }
        .refreshable { await viewModel?.load() }
        .miniPlayerBottomMargin(bleedsToBottom: true)
        // No soft blur under the nav bar.
        .loBitHideTopScrollEdgeEffect()
        .pixelScreenBackground()
        .pixelConfirmationDialog(
            "Remove downloaded album?",
            isPresented: $showDeleteAlert,
            message: "The audio files will be deleted from this device.",
            confirmTitle: "Remove",
            isDestructive: true,
            onConfirm: { Task { await viewModel?.deleteDownload() } }
        )
        .pixelConfirmationDialog(
            "Pin Limit Reached",
            isPresented: $showPinLimitAlert,
            message: LocalizedStringKey(PinError.limitReached.errorDescription ?? ""),
            confirmTitle: "OK",
            isDestructive: false,
            onConfirm: {},
            cancelTitle: nil
        )
        .pixelMenu(
            isPresented: $showAlbumMoreMenu,
            anchor: .frame(albumMoreMenuAnchor, edge: .trailing)
        ) {
            PixelAlbumMoreMenuPanel(
                instantMixEnabled: !displaySongs().isEmpty && isOnline,
                showsReset: colorExtractor.colorOverride(for: albumCoverId) != nil,
                isPresented: $showAlbumMoreMenu,
                onInstantMix: {
                    HapticFeedback.medium.trigger()
                    startInstantMix(from: .album(id: albumId), using: container)
                },
                onThemeColour: {
                    showThemeColorPicker = true
                },
                onReset: {
                    resetThemeColor()
                }
            )
        }
        .sheet(item: $songToAddToPlaylist) { song in
            AddToPlaylistSheet(song: song)
        }
        .sheet(item: $pendingDownloadRequest) { request in
            downloadFormatSheet(for: request)
        }
        .loBitContentWidth()
        .environment(\.loBitPlayingAccent, Color(pixelHex: palette.accent2))
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .pixelBackButton()
        .loBitFullScreenCover(isPresented: $isCoverExpanded) {
            ExpandedCoverOverlay(
                coverArtId: albumCoverId,
                title: displayTitle(viewModel),
                backgroundColor: Color(pixelHex: palette.bg),
                contentColor: text,
                initialImage: effectiveInitialImage,
                onClose: { isCoverExpanded = false }
            )
            .loBitZoomTransition(sourceID: coverZoomID, in: coverZoom)
        }
        .loBitColorPicker(
            isPresented: $showThemeColorPicker,
            selection: Binding(
                get: { colorExtractor.cachedColor(for: albumCoverId) ?? dominantColor },
                set: { newColor in
                    colorExtractor.setColorOverride(newColor, forIds: albumThemeIds)
                    dominantColor = newColor
                }
            ),
            title: String(localized: "Theme colour")
        )
        #if os(iOS)
        .environment(swipeGroup)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: palette.accent))
        #endif
        // Keyed on connectivity so the list re-loads from the right source when
        // NWPathMonitor flips isOnline — same pattern as AlbumDetailMacOS and
        // PlaylistDetailView.
        .task(id: container?.serverState.isOnline) {
            guard let c = container else { return }
            if viewModel == nil {
                viewModel = AlbumDetailViewModel(
                    albumId: albumId,
                    libraryService: c.libraryService,
                    downloadService: c.downloadService,
                    toastService: c.toastService,
                    serverState: c.serverState
                )
            }
            await viewModel?.load()
        }
        .task(id: viewModel?.coverArtId) {
            guard let artId = viewModel?.coverArtId else { return }

            let cached = colorExtractor.dominantColor(for: artId, image: nil)
            if cached != .clear {
                dominantColor = cached
                return
            }

            await loadDominantColor(coverArtId: artId)
        }
        .onAppear {
            isAlbumPinned = container?.pinService.isPinned(itemType: .album, itemId: albumId) == true
        }
        .loBitZoomTransition(sourceID: zoomSourceId, in: zoomNamespace)
    }

    // MARK: - Skeleton rows

    @ViewBuilder
    private var skeletonRows: some View {
        ForEach(0..<5, id: \.self) { _ in
            HStack(spacing: LoBitSpacing.m) {
                SkeletonBlock(width: 20, height: 20, cornerRadius: 4)
                VStack(alignment: .leading, spacing: 6) {
                    SkeletonBlock(width: 200, height: 16, cornerRadius: 4)
                    SkeletonBlock(width: 140, height: 12, cornerRadius: 4)
                }
                Spacer()
            }
            .padding(.vertical, LoBitSpacing.xs)
            .padding(.horizontal, LoBitSpacing.l)
        }
    }

    // MARK: - Color loading

    private func loadDominantColor(coverArtId: String) async {
        guard let image = await container?.artworkImageCache.load(coverArtId: coverArtId) else { return }
        let color = colorExtractor.dominantColor(for: coverArtId, image: image)
        withAnimation(.easeIn(duration: 0.2)) {
            dominantColor = color
        }
    }

    // MARK: - Download state

    private func downloadState(for vm: AlbumDetailViewModel) -> AlbumDownloadState {
        let total = vm.songs.count
        guard total > 0 else { return .notDownloaded }
        let downloaded = vm.songs.filter { $0.isDownloaded }.count
        if downloaded == 0 { return .notDownloaded }
        if downloaded == total { return .fullyDownloaded }
        return .partiallyDownloaded
    }

    // MARK: - Cover

    /// Ties the hero to the presented cover for the zoom transition.
    private var coverZoomID: String { "expanded-cover-\(albumCoverId)" }

    private func expandCover() {
        HapticFeedback.light.trigger()
        isCoverExpanded = true
    }

    // MARK: - Header

    /// `??` only catches a nil view model, not one that exists and has not loaded a name yet —
    /// which is most of the window this screen spends waiting on a server. The name navigation
    /// already handed us is better than an empty line.
    private func displayTitle(_ vm: AlbumDetailViewModel?) -> String {
        guard let name = vm?.albumName, !name.isEmpty else { return initialName }
        return name
    }

    private func albumMetaText(vm: AlbumDetailViewModel, songs: [DisplayableSong]) -> String {
        var parts: [String] = []
        if let year = vm.year {
            parts.append(String(year))
        }
        let count = songs.count
        if count > 0 {
            parts.append(String(localized: "\(count) tracks"))
        }
        let duration: TimeInterval = songs.reduce(0) { $0 + $1.duration }
        if duration > 0 {
            parts.append(duration.wrappedCompactLabel())
        }
        return parts.joined(separator: " · ")
    }

    private func albumHeader(vm: AlbumDetailViewModel?, songs: [DisplayableSong]) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)

        return VStack(spacing: 0) {
            Button {
                expandCover()
            } label: {
                PixelCoverArt(coverArtId: vm?.coverArtId ?? coverArtId ?? albumId, tier: .grid)
                    .frame(width: 240, height: 240)
                    .pixelBrackets()
                    .loBitMatchedTransitionSource(id: coverZoomID, in: coverZoom)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Album cover")
            .padding(.top, 8)

            PixelBigTitle(verbatim: displayTitle(vm))
                .padding(.horizontal, LoBitSpacing.l)

            Group {
                if vm == nil {
                    SkeletonBlock(width: 140, height: 18, cornerRadius: 4)
                } else if let artist = vm?.artistName {
                    if let artistId = vm?.artistId, vm?.isOffline != true {
                        NavigationLink(value: HomeDestination.artist(ArtistID3(id: artistId, name: artist))) {
                            Text(artist)
                                .pixelFont(.body)
                                .foregroundStyle(accent)
                                .underline()
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(artist)
                            .pixelFont(.body)
                            .foregroundStyle(accent)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, LoBitSpacing.l)

            if vm == nil {
                SkeletonBlock(width: 100, height: 14, cornerRadius: 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, LoBitSpacing.l)
                    .padding(.top, 6)
            } else if let vm {
                let meta = albumMetaText(vm: vm, songs: songs)
                if !meta.isEmpty {
                    Text(verbatim: meta)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, LoBitSpacing.l)
                        .padding(.top, 6)
                }
            }

            actionsRow(songs: songs, vm: vm)

            if mode == .full, let vm, vm.isDownloadingAlbum {
                #if os(iOS)
                // Destination closure instead of NavigationLink(value:) because the Search, Discover
                // and player-sheet stacks that can show this screen do not register a destination
                // for HomeDestination.libraryDownloads; this pushes the same screen in every stack.
                NavigationLink {
                    HomeDestinationView(destination: .libraryDownloads)
                } label: {
                    downloadProgress(vm: vm)
                        .padding(.horizontal, LoBitSpacing.l)
                        .padding(.top, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                #else
                downloadProgress(vm: vm)
                    .padding(.horizontal, LoBitSpacing.l)
                    .padding(.top, 8)
                    .frame(minHeight: 44)
                #endif
            }
        }
    }

    private func downloadProgress(vm: AlbumDetailViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let total = vm.songs.count
        let downloaded = downloadedCount
        let fraction = total > 0 ? Double(downloaded) / Double(total) : 0

        return VStack(spacing: LoBitSpacing.xs) {
            PixelSegmentBar(value: fraction, segments: 20, height: 16)
            HStack(spacing: 8) {
                Text("Downloading \(downloaded)/\(total) tracks")
                    .pixelFont(.label)
                    .foregroundStyle(Color(pixelHex: palette.dim))
                #if os(iOS)
                Spacer(minLength: 0)
                PixelDownloadQueueLinkHint()
                #endif
            }
        }
        #if os(iOS)
        .pixelPanel(padding: 10)
        #endif
    }

    // MARK: - Actions

    private func actionsRow(songs: [DisplayableSong], vm: AlbumDetailViewModel?) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent2 = Color(pixelHex: palette.accent2)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                playButton(songs: songs, vm: vm)
                shuffleButton(songs: songs, vm: vm)
                actionIcons(songs: songs, vm: vm, text: text, accent2: accent2)
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    playButton(songs: songs, vm: vm)
                    shuffleButton(songs: songs, vm: vm)
                }
                actionIcons(songs: songs, vm: vm, text: text, accent2: accent2)
            }
        }
        .padding(.horizontal, LoBitSpacing.l)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func playButton(songs: [DisplayableSong], vm: AlbumDetailViewModel?) -> some View {
        Button {
            HapticFeedback.medium.trigger()
            Task {
                guard !songs.isEmpty else { return }
                try? await container?.playerService.play(tracks: songs, startIndex: 0)
            }
        } label: {
            Text("Play")
        }
        .buttonStyle(.pixel)
        .disabled(songs.isEmpty || (mode == .full && vm?.isDownloadingAlbum == true))
    }

    private func shuffleButton(songs: [DisplayableSong], vm: AlbumDetailViewModel?) -> some View {
        Button {
            HapticFeedback.medium.trigger()
            Task {
                guard !songs.isEmpty else { return }
                try? await container?.playerService.playShuffled(tracks: songs)
            }
        } label: {
            Text("Shuffle")
        }
        .buttonStyle(.pixelSecondary)
        .disabled(songs.isEmpty)
        .opacity(vm == nil ? 0.4 : 1)
    }

    private func actionIcons(songs: [DisplayableSong], vm: AlbumDetailViewModel?, text: Color, accent2: Color) -> some View {
        HStack(spacing: 2) {
            downloadActionButton(songs: songs, vm: vm, text: text)
            favouriteButton(text: text, accent2: accent2)
            pinButton(text: text, accent2: accent2)
            moreMenu(text: text)
        }
    }

    private func actionIcon(_ name: PixelIconName, color: Color) -> some View {
        PixelIcon(name, size: 32, color: color)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func downloadActionButton(songs: [DisplayableSong], vm: AlbumDetailViewModel?, text: Color) -> some View {
        if mode == .downloadedOnly {
            let activeServerId = container?.serverState.activeServer?.id
            Button {
                guard let activeServerId else { return }
                HapticFeedback.heavy.trigger()
                let tracks = downloadedAlbumTracks
                Task {
                    for track in tracks {
                        try? await container?.downloadService.remove(songId: track.songId, serverId: activeServerId)
                    }
                }
            } label: {
                actionIcon(.downloadDone, color: text)
            }
            .buttonStyle(.plain)
            .disabled(activeServerId == nil)
            .opacity(activeServerId == nil ? 0.4 : 1)
            .accessibilityLabel("Remove all downloads")
        } else if vm?.isOffline != true {
            if let vm {
                if vm.isDownloadingAlbum {
                    Button {
                        Task { await vm.cancelAlbumDownload() }
                    } label: {
                        actionIcon(.close, color: text)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel download")
                } else {
                    switch downloadState(for: vm) {
                    case .notDownloaded:
                        Button {
                            pendingDownloadRequest = .album
                        } label: {
                            actionIcon(.download, color: text)
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.songs.isEmpty)
                        .opacity(vm.songs.isEmpty ? 0.4 : 1)
                        .accessibilityLabel("Download album")
                    case .partiallyDownloaded:
                        Button {
                            pendingDownloadRequest = .missing
                        } label: {
                            actionIcon(.download, color: text)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Download missing tracks")
                    case .fullyDownloaded:
                        Button {
                            HapticFeedback.heavy.trigger()
                            showDeleteAlert = true
                        } label: {
                            actionIcon(.downloadDone, color: text)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove downloaded album")
                    }
                }
            } else {
                Button { } label: {
                    actionIcon(.download, color: text)
                }
                .buttonStyle(.plain)
                .disabled(true)
                .opacity(0.4)
                .accessibilityLabel("Download album")
            }
        }
    }

    private func favouriteButton(text: Color, accent2: Color) -> some View {
        Button {
            HapticFeedback.light.trigger()
            Task {
                if isAlbumFavorite {
                    try? await container?.favoritesService.unstar(itemType: .album, itemId: albumId)
                } else {
                    try? await container?.favoritesService.star(itemType: .album, itemId: albumId)
                }
            }
        } label: {
            actionIcon(.heart, color: isAlbumFavorite ? accent2 : text)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isAlbumFavorite)
        }
        .buttonStyle(.plain)
        .disabled(!isOnline)
        .opacity(isOnline ? 1 : 0.4)
        .accessibilityLabel(isAlbumFavorite ? "Remove from Favorites" : "Add to Favorites")
    }

    private func pinButton(text: Color, accent2: Color) -> some View {
        Button {
            togglePin()
        } label: {
            actionIcon(.pin, color: isAlbumPinned ? accent2 : text)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isAlbumPinned ? "Unpin from Home" : "Pin to Home")
    }

    private func togglePin() {
        if isAlbumPinned {
            HapticFeedback.light.trigger()
            container?.pinService.unpin(itemType: .album, itemId: albumId)
            isAlbumPinned = false
        } else {
            guard let serverId = container?.serverState.activeServer?.id,
                  let pinService = container?.pinService else { return }
            do {
                try pinService.pin(
                    itemType: .album,
                    itemId: albumId,
                    displayName: displayTitle(viewModel),
                    displaySubtitle: viewModel?.artistName ?? "",
                    coverArtId: viewModel?.coverArtId ?? coverArtId,
                    serverId: serverId
                )
                HapticFeedback.success.trigger()
                container?.toastService.showConfirmation("Pinned to Home")
                isAlbumPinned = true
            } catch PinError.limitReached {
                HapticFeedback.warning.trigger()
                showPinLimitAlert = true
            } catch {
                Logger.pin.error("AlbumDetailView: pin failed — \(error)")
            }
        }
    }

    private func moreMenu(text: Color) -> some View {
        #if os(iOS)
        Button {
            showAlbumMoreMenu.toggle()
        } label: {
            actionIcon(.more, color: text)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More options")
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            albumMoreMenuAnchor = frame
        }
        #else
        Menu {
            Button("Instant Mix", systemImage: instantMixSymbol) {
                HapticFeedback.medium.trigger()
                startInstantMix(from: .album(id: albumId), using: container)
            }
            .disabled(displaySongs().isEmpty || !isOnline)
            Divider()
            // A ColorPicker cannot live inside a Menu — menu content is limited to buttons and
            // pickers — so this opens the system picker directly, over an undimmed screen so the
            // eyedropper samples the cover's real colours. "Reset to cover colour" sits next to it.
            Button("Theme colour", systemImage: "paintpalette") {
                showThemeColorPicker = true
            }
            if colorExtractor.colorOverride(for: albumCoverId) != nil {
                Button("Reset to cover colour", systemImage: "arrow.uturn.backward") {
                    resetThemeColor()
                }
            }
        } label: {
            actionIcon(.more, color: text)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More options")
        #endif
    }

    // MARK: - Download format sheet

    @ViewBuilder
    private func downloadFormatSheet(for request: AlbumDownloadRequest) -> some View {
        let initialFormat = container?.cacheSettings.downloadFormat ?? CacheSettings.defaultDownloadFormat
        let sheet = PixelDownloadFormatSheet(
            albumName: displayTitle(viewModel),
            trackCount: displaySongs().count,
            initialFormat: initialFormat
        ) { format in
            if let c = container {
                c.cacheSettings.downloadFormat = format
            }
            guard let vm = viewModel else { return }
            switch request {
            case .album:
                Task { await vm.downloadAlbum() }
            case .missing:
                Task { await vm.downloadMissingTracks() }
            }
        }
        #if os(iOS)
        sheet
            .presentationDetents([.medium])
        #else
        sheet
        #endif
    }
}

/// Pixel dropdown panel for the album "…" menu (prototype 12 phone 3): Instant Mix, a divider,
/// Theme colour (launches the system colour picker) and Reset to cover colour when overriding.
private struct PixelAlbumMoreMenuPanel: View {
    let instantMixEnabled: Bool
    let showsReset: Bool
    @Binding var isPresented: Bool
    let onInstantMix: () -> Void
    let onThemeColour: () -> Void
    let onReset: () -> Void

    var body: some View {
        PixelMenuPanel(minWidth: 224) {
            PixelMenuRow(
                "Instant Mix",
                icon: .pixel(.sparkles),
                isEnabled: instantMixEnabled
            ) {
                isPresented = false
                onInstantMix()
            }
            PixelDivider()
            PixelMenuRow("Theme colour", icon: .pixel(.palette)) {
                isPresented = false
                onThemeColour()
            }
            if showsReset {
                PixelDivider()
                PixelMenuRow("Reset to cover colour", icon: .glyph(.undo)) {
                    isPresented = false
                    onReset()
                }
            }
        }
    }
}

// MARK: - Download request

private nonisolated enum AlbumDownloadRequest: String, Identifiable, Sendable {
    case album
    case missing

    var id: String { rawValue }
}

// MARK: - Download state

private nonisolated enum AlbumDownloadState {
    case notDownloaded
    case partiallyDownloaded
    case fullyDownloaded
}

// MARK: - Live download indicator rows

/// Sub-view that observes DownloadedTrack changes live via @Query,
/// overriding the isDownloaded flag per row without requiring a VM reload.
struct AlbumSongRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let titleColor: Color
    let secondaryColor: Color
    let onTap: (Int) -> Void
    let onDownload: ((String) -> Void)?
    let onRemoveDownload: ((String) -> Void)?
    let onAddToPlaylist: ((DisplayableSong) -> Void)?

    @Query private var downloadedTracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]

    private var favoriteSongIds: Set<String> {
        Set(allFavorites.map(\.id))
    }

    init(songs: [DisplayableSong], albumId: String, serverId: UUID, downloadingIds: Set<String> = [], titleColor: Color = .primary, secondaryColor: Color = .secondary, onTap: @escaping (Int) -> Void, onDownload: ((String) -> Void)? = nil, onRemoveDownload: ((String) -> Void)? = nil, onAddToPlaylist: ((DisplayableSong) -> Void)? = nil) {
        self.songs = songs
        self.downloadingIds = downloadingIds
        self.titleColor = titleColor
        self.secondaryColor = secondaryColor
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

    var body: some View {
        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
            let liveDownloaded = downloadedSongIds.contains(song.id)
            let liveSong = song.withDownloaded(liveDownloaded)
            let isDownloading = downloadingIds.contains(song.id)
            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading) ? nil : onDownload.map { action in { action(song.id) } }
            let removeAction: (() -> Void)? = liveDownloaded ? onRemoveDownload.map { action in { action(song.id) } } : nil
            #if os(macOS)
            SongRow(song: liveSong, index: index + 1, isFavorite: favoriteSongIds.contains("song:\(song.id)"), titleColor: titleColor, secondaryColor: secondaryColor, onDownload: downloadAction, onRemoveDownload: removeAction, isDownloading: isDownloading, onAddToPlaylist: onAddToPlaylist)
                .padding(.horizontal, LoBitSpacing.l)
                .onTapGesture { onTap(index) }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            #else
            VStack(spacing: 0) {
                SongRow(song: liveSong, index: index + 1, isFavorite: favoriteSongIds.contains("song:\(song.id)"), titleColor: titleColor, secondaryColor: secondaryColor, onDownload: downloadAction, onRemoveDownload: removeAction, isDownloading: isDownloading, onAddToPlaylist: onAddToPlaylist)
                    .padding(.horizontal, LoBitSpacing.l)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap(index) }
                    // The tracklist is a LazyVStack, where `.swipeActions` does nothing — hence the
                    // scroll-view presentation. Applied after the padding so the buttons run edge to edge.
                    .songSwipeActions(song: liveSong, onDownload: downloadAction, presentation: .scrollView)
                if index < songs.count - 1 {
                    Divider()
                        .padding(.leading, LoBitSpacing.l)
                }
            }
            #endif
        }
    }
}
