// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftData
import SwiftSonic
import OSLog

/// Library-wide "All Songs" list. Pages the whole library (search3's empty-query wildcard) with a live
/// progress count, sorts off-main, and shows a Play/Shuffle-all header, a persisted sort control, and an
/// A–Z jump bar when sorted by title.
struct SongsListView: View {
    @Environment(\.appContainer) private var container
    @State private var viewModel: SongsListViewModel?
    /// Persisted sort — Title by default, plus Artist / Recently Added / Release Date.
    @AppStorage("lo-bit.songSort") private var songSort: SongSort = .title
    @State private var showDownloadWarning = false
    /// Count quoted by the warning — captured at tap time so the dialog can't show a stale number.
    @State private var downloadWarningCount = 0
    #if os(iOS)
    @State private var showSortMenu = false
    @State private var sortMenuAnchor: CGRect = .zero
    /// Local + server-song filter typed in the pixel filter field under the play/shuffle row.
    @State private var pixelFilterQuery = ""
    #endif

    var body: some View {
        Group {
            if let vm = viewModel {
                content(vm)
            } else if container?.serverState.isOnline == false {
                offlineSongsContent
            } else {
                #if os(iOS)
                PixelSongsFavoritesLoadingState()
                #else
                LoadingStateView()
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
        .pixelMenu(
            isPresented: $showSortMenu,
            anchor: .windowTrailingBelow(sortMenuAnchor)
        ) {
            if container?.serverState.isOnline == false {
                PixelOfflineSongsSortMenuPanel(sort: $songSort, isPresented: $showSortMenu)
            } else {
                PixelSongsFavoritesSortMenuPanel(sort: $songSort, isPresented: $showSortMenu)
            }
        }
        #else
        .navigationTitle("Songs")
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                #if os(iOS)
                if container?.serverState.isOnline == false {
                    PixelOfflineSongsSortMenu(
                        sort: $songSort,
                        isPresented: $showSortMenu,
                        anchorFrame: $sortMenuAnchor
                    )
                } else {
                    PixelSongsFavoritesSortMenu(
                        sort: $songSort,
                        isPresented: $showSortMenu,
                        anchorFrame: $sortMenuAnchor
                    )
                }
                #else
                if container?.serverState.isOnline == false {
                    PixelOfflineSongsMacSortMenu(sort: $songSort)
                } else {
                    SongSortMenu(sort: $songSort)
                }
                #endif
            }
            #if os(iOS)
            .loBitSharedBackgroundVisibility(.hidden)
            #endif
        }
        .task(id: container?.serverState.libraryLoadKey) {
            guard let container else { return }
            if viewModel == nil {
                viewModel = SongsListViewModel(
                    libraryService: container.libraryService,
                    downloadService: container.downloadService,
                    toastService: container.toastService,
                    serverState: container.serverState
                )
            }
            guard container.serverState.isOnline else { return }
            await viewModel?.load(sort: songSort)
        }
        .onChange(of: songSort) { _, newSort in
            Task { await viewModel?.changeSort(newSort) }
        }
    }

    @ViewBuilder
    private func content(_ vm: SongsListViewModel) -> some View {
        #if os(iOS)
        pixelContent(vm)
        #else
        if container?.serverState.isOnline == false {
            offlineSongsContent
        } else if vm.isLoading && vm.displaySongs.isEmpty {
            loadingProgress(vm)
        } else if let error = vm.error, vm.displaySongs.isEmpty {
            EmptyStateView(
                systemImage: "exclamationmark.triangle",
                title: "Unable to Load Songs",
                subtitle: LocalizedStringKey(error.displayMessage),
                action: error.retryAction { Task { await vm.load(sort: songSort) } }
            )
        } else if vm.displaySongs.isEmpty {
            EmptyStateView(
                systemImage: "music.note",
                title: "No Songs",
                subtitle: "Your library appears to be empty."
            )
        } else {
            songList(vm)
        }
        #endif
    }

    /// Offline (no network path or unreachable server): the active server's downloaded songs,
    /// whatever the view model still holds. The empty state also covers the moment before the
    /// active server is restored from disk.
    @ViewBuilder
    private var offlineSongsContent: some View {
        if let serverId = container?.serverState.activeServer?.id {
            PixelOfflineSongsContent(serverId: serverId, sort: songSort)
                .id(serverId)
        } else {
            #if os(iOS)
            PixelSongsFavoritesEmptyScreen(
                title: "Songs",
                pixelIcon: .download,
                messageTitle: "No downloaded songs",
                subtitle: "Download albums or playlists to listen offline."
            )
            #else
            EmptyStateView(
                systemImage: "arrow.down.circle",
                title: "No downloaded songs",
                subtitle: "Download albums or playlists to listen offline."
            )
            #endif
        }
    }

    #if os(iOS)
    // MARK: - Pixel screen (iOS)

    @ViewBuilder
    private func pixelContent(_ vm: SongsListViewModel) -> some View {
        if container?.serverState.isOnline == false {
            offlineSongsContent
        } else if vm.isLoading && vm.displaySongs.isEmpty {
            pixelLoadingProgress(vm)
        } else if let error = vm.error, vm.displaySongs.isEmpty {
            PixelSongsFavoritesEmptyScreen(
                title: "Songs",
                systemImage: "exclamationmark.triangle",
                messageTitle: "Unable to Load Songs",
                subtitle: LocalizedStringKey(error.displayMessage),
                action: error.retryAction { Task { await vm.load(sort: songSort) } }
            )
        } else if vm.displaySongs.isEmpty {
            PixelSongsFavoritesEmptyScreen(
                title: "Songs",
                systemImage: "music.note",
                messageTitle: "No Songs",
                subtitle: "Your library appears to be empty."
            )
        } else {
            pixelSongList(vm)
        }
    }

    /// Live count while the library pages in — pixel-styled, same text and numeric transition.
    private func pixelLoadingProgress(_ vm: SongsListViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        return VStack(spacing: LoBitSpacing.m) {
            ProgressView()
                .controlSize(.large)
                .tint(Color(pixelHex: palette.accent))
            Text(vm.loadedCount == 0 ? "Loading songs…" : "\(vm.loadedCount.formatted()) songs loaded…")
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: palette.dim))
                .contentTransition(.numericText())
                .animation(.easeInOut, value: vm.loadedCount)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pixelSongList(_ vm: SongsListViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let allSongs = vm.displaySongs
        let filterQuery = PixelSongFilter.normalizedQuery(pixelFilterQuery)
        let isFiltering = !filterQuery.isEmpty
        let songs = isFiltering ? filteredPixelSongs(vm, query: filterQuery) : allSongs
        return ScrollViewReader { proxy in
            List {
                if vm.didTruncate {
                    Text("Showing the first \(allSongs.count.formatted()) songs.")
                        .pixelFont(.label)
                        .foregroundStyle(Color(pixelHex: palette.dim))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .pixelSongsFavoritesListRow()
                }
                pixelPlayShuffleHeader(vm, songs: allSongs, playbackSongs: songs)
                    .pixelSongsFavoritesListRow()

                PixelSearchField(
                    query: $pixelFilterQuery,
                    placeholder: "Filter songs",
                    accessibilityLabel: "Filter songs"
                )
                .pixelSongsFavoritesListRow()
                .padding(.bottom, 8)

                // The rows' @Query is keyed on the server id, so they wait for the active server
                // rather than being built against a placeholder that matches nothing.
                if let serverId = container?.serverState.activeServer?.id {
                    if isFiltering && songs.isEmpty {
                        if vm.isSearchingLibrary {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(Color(pixelHex: palette.accent))
                                Text("Searching…")
                                    .pixelFont(.label)
                                    .foregroundStyle(Color(pixelHex: palette.dim))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .pixelSongsFavoritesListRow()
                        } else {
                            PixelNoMatchingSongsLine()
                                .pixelSongsFavoritesListRow()
                        }
                    } else {
                        PixelSongsFavoritesSongsRows(
                            songs: songs,
                            serverId: serverId,
                            downloadingIds: vm.downloadingIds,
                            onTap: { play(songs, at: $0) },
                            onDownload: { id in Task { await vm.downloadSong(id: id) } },
                            onRemoveDownload: { id in Task { await vm.removeDownload(id: id) } }
                        )
                    }
                }
            }
            .listStyle(.plain)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollDismissesKeyboard(.immediately)
            .miniPlayerBottomMargin()
            .refreshable { await vm.load(sort: songSort) }
            .bulkDownloadConfirmation(trackCount: downloadWarningCount, isPresented: $showDownloadWarning) {
                Task { await vm.downloadAll() }
            }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                // The A–Z jump bar only makes sense when sorted by title.
                if !isFiltering && songSort == .title && songs.count >= 20 {
                    PixelAlphabetJumpBar(
                        availableLetters: Set(vm.titleLetterIndex.keys),
                        onLetterTap: { letter in
                            if let index = vm.titleLetterIndex[letter] {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    proxy.scrollTo(index, anchor: .top)
                                }
                            }
                        }
                    )
                    .padding(.trailing, 4)
                }
            }
            .task(id: pixelFilterQuery) {
                await vm.searchSongsInLibrary(query: pixelFilterQuery)
            }
        }
    }

    /// Songs shown under the filter: local title/artist/album matches in the current sort order
    /// first, then whole-library server-search matches not already loaded (deduplicated by id).
    private func filteredPixelSongs(_ vm: SongsListViewModel, query: String) -> [DisplayableSong] {
        var result: [DisplayableSong] = []
        var seen = Set<String>()
        for song in vm.displaySongs where PixelSongFilter.matches(song, query: query) {
            if seen.insert(song.id).inserted { result.append(song) }
        }
        for song in vm.searchedSongs where PixelSongFilter.matches(song, query: query) {
            if seen.insert(song.id).inserted { result.append(song) }
        }
        return result
    }

    /// Pixel header (prototype `.songs-actions`): huge title, solid Play and outline Shuffle
    /// capsules (playing the currently filtered list), download-all circle button and the live
    /// download progress underneath.
    private func pixelPlayShuffleHeader(
        _ vm: SongsListViewModel,
        songs: [DisplayableSong],
        playbackSongs: [DisplayableSong]
    ) -> some View {
        let playDisabled = playbackSongs.isEmpty || vm.isDownloadingAll
        let shuffleDisabled = playbackSongs.isEmpty

        return VStack(alignment: .leading, spacing: 0) {
            PixelBigTitle("Songs")

            PixelSongsPlayShuffleBar(
                isPlayEnabled: !playDisabled,
                isShuffleEnabled: !shuffleDisabled,
                onPlay: {
                    HapticFeedback.medium.trigger()
                    Task {
                        guard !playbackSongs.isEmpty else { return }
                        try? await container?.playerService.play(tracks: playbackSongs, startIndex: 0)
                    }
                },
                onShuffle: {
                    HapticFeedback.medium.trigger()
                    Task {
                        guard !playbackSongs.isEmpty else { return }
                        try? await container?.playerService.playShuffled(tracks: playbackSongs)
                    }
                }
            ) {
                pixelDownloadAllButton(vm)
            }
            .padding(.top, 2)
            .padding(.bottom, 8)

            // Progress is counted by a @Query keyed on the server id, so it can only be shown once
            // the active server is known.
            if vm.isDownloadingAll, let serverId = container?.serverState.activeServer?.id {
                PixelSongsFavoritesDownloadProgress(
                    songs: songs,
                    total: songs.count,
                    serverId: serverId
                )
                .padding(.top, 2)
                .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Icon-only "download everything in this list", pixel circle button tinted accent.
    /// Keeps the same re-count, bulk confirmation and accessibility labels as the legacy button.
    private func pixelDownloadAllButton(_ vm: SongsListViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let icon: PixelIconName = vm.pendingDownloadCount < vm.displaySongs.count ? .downloadDone : .download
        let disabled = vm.pendingDownloadCount == 0 || vm.isDownloadingAll

        return PixelSongsFavoritesCircleButton(
            size: 44,
            icon: icon,
            iconSize: 24,
            color: accent,
            isBusy: vm.isDownloadingAll,
            isDisabled: disabled,
            accessibilityLabel: vm.isDownloadingAll ? Text("Downloading all songs") : Text("Download all songs"),
            action: {
                Task {
                    // Re-count against disk on tap: the warning must quote what will actually be
                    // fetched, not a number cached at load time.
                    let remaining = await vm.refreshPendingDownloadCount()
                    guard remaining > 0 else { return }
                    if remaining > BulkDownload.confirmationThreshold {
                        downloadWarningCount = remaining
                        showDownloadWarning = true
                    } else {
                        await vm.downloadAll()
                    }
                }
            }
        )
    }
    #endif

    /// Live count while the library pages in — so a large library shows progress, not a frozen spinner.
    private func loadingProgress(_ vm: SongsListViewModel) -> some View {
        VStack(spacing: LoBitSpacing.m) {
            ProgressView()
            Text(vm.loadedCount == 0 ? "Loading songs…" : "\(vm.loadedCount.formatted()) songs loaded…")
                .font(.loBitBody)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.easeInOut, value: vm.loadedCount)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func songList(_ vm: SongsListViewModel) -> some View {
        let songs = vm.displaySongs
        return ScrollViewReader { proxy in
            List {
                if vm.didTruncate {
                    Text("Showing the first \(songs.count.formatted()) songs.")
                        .font(.loBitCaption)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                playShuffleHeader(vm, songs)
                // The rows' @Query is keyed on the server id, so they wait for the active server
                // rather than being built against a placeholder that matches nothing.
                if let serverId = container?.serverState.activeServer?.id {
                    SongsListRows(
                        songs: songs,
                        serverId: serverId,
                        downloadingIds: vm.downloadingIds,
                        onTap: { play(songs, at: $0) },
                        onDownload: { id in Task { await vm.downloadSong(id: id) } },
                        onRemoveDownload: { id in Task { await vm.removeDownload(id: id) } }
                    )
                }
            }
            .listStyle(.plain)
            .miniPlayerBottomMargin()
            .refreshable { await vm.load(sort: songSort) }
            .bulkDownloadConfirmation(trackCount: downloadWarningCount, isPresented: $showDownloadWarning) {
                Task { await vm.downloadAll() }
            }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                // The A–Z jump bar only makes sense when sorted by title.
                if songSort == .title && songs.count >= 20 {
                    // Letters and targets come precomputed from the view model: scanning the whole
                    // library here ran on every render of a list that can hold 200k songs.
                    AlphabetJumpBar(
                        availableLetters: Set(vm.titleLetterIndex.keys),
                        onLetterTap: { letter in
                            if let index = vm.titleLetterIndex[letter] {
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

    /// Play and Shuffle as two equal capsules, the list's own header rather than a copy of the
    /// album and playlist ones: those take their colours from a cover, and this list has none.
    /// Download-all keeps its icon-only button at the end, in the same accent tint.
    @ViewBuilder
    private func playShuffleHeader(_ vm: SongsListViewModel, _ songs: [DisplayableSong]) -> some View {
        HStack(spacing: LoBitSpacing.m) {
            Button {
                HapticFeedback.medium.trigger()
                Task {
                    guard !songs.isEmpty else { return }
                    try? await container?.playerService.play(tracks: songs, startIndex: 0)
                }
            } label: {
                Label("Play", systemImage: "play.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.loBitCellTitle)
                    // White on the accent fill — `.borderedProminent` would pick its own foreground.
                    .foregroundStyle(Color.loBitAccentText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, LoBitSpacing.xs)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Color.loBitAccent)
            .disabled(songs.isEmpty || vm.isDownloadingAll)

            Button {
                HapticFeedback.medium.trigger()
                Task {
                    guard !songs.isEmpty else { return }
                    let idx = Int.random(in: 0..<songs.count)
                    try? await container?.playerService.play(tracks: songs, startIndex: idx)
                    if container?.playerState.isShuffled != true {
                        await container?.playerService.toggleShuffle()
                    }
                }
            } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .labelStyle(.titleAndIcon)
                    .font(.loBitCellTitle)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, LoBitSpacing.xs)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Color.loBitAccent)
            .disabled(songs.isEmpty)

            downloadAllButton(vm)
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .padding(.vertical, LoBitSpacing.s)

        // Progress is counted by a @Query keyed on the server id, so it can only be shown once
        // the active server is known.
        if vm.isDownloadingAll, let serverId = container?.serverState.activeServer?.id {
            DownloadProgressView(
                songs: songs,
                total: songs.count,
                serverId: serverId,
                secondaryColor: .secondary
            )
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    /// Icon-only "download everything in this list", tinted like the Shuffle capsule next to it:
    /// `arrow.down.circle` when nothing is local and `.dotted` once some of the list is. The
    /// album and playlist views offer a third, destructive state (a trash button wiping the
    /// album's downloads); deleting the whole library from a list header is not the same
    /// affordance, so here a fully-downloaded list simply disables the button.
    /// Icon-only means the accessibility label is all VoiceOver has to go on.
    private func downloadAllButton(_ vm: SongsListViewModel) -> some View {
        Button {
            Task {
                // Re-count against disk on tap: the warning must quote what will actually be
                // fetched, not a number cached at load time.
                let remaining = await vm.refreshPendingDownloadCount()
                guard remaining > 0 else { return }
                if remaining > BulkDownload.confirmationThreshold {
                    downloadWarningCount = remaining
                    showDownloadWarning = true
                } else {
                    await vm.downloadAll()
                }
            }
        } label: {
            Image(systemName: vm.pendingDownloadCount < vm.displaySongs.count
                  ? "arrow.down.circle.dotted"
                  : "arrow.down.circle")
                .font(.loBitCellTitle)
                // Swapped for a spinner in place, so the row doesn't resize mid-batch.
                .opacity(vm.isDownloadingAll ? 0 : 1)
                .overlay { if vm.isDownloadingAll { ProgressView().controlSize(.small) } }
                .padding(.vertical, LoBitSpacing.xs)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(Color.loBitAccent)
        .disabled(vm.pendingDownloadCount == 0 || vm.isDownloadingAll)
        .accessibilityLabel(vm.isDownloadingAll ? Text("Downloading all songs") : Text("Download all songs"))
    }

    private func play(_ songs: [DisplayableSong], at index: Int) {
        Task {
            do {
                try await container?.playerService.play(tracks: songs, startIndex: index)
            } catch {
                Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
            }
        }
    }
}

// MARK: - Live download indicator rows

/// The list's rows, split out so a single `@Query` on `DownloadedTrack` drives every row's
/// downloaded state live. This is the mechanism the album and playlist detail views use; like
/// the playlist one — and unlike the album's, which can key on an album id — a flat library
/// list has nothing to filter on but the server.
private struct SongsListRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let onTap: (Int) -> Void
    let onDownload: (String) -> Void
    let onRemoveDownload: (String) -> Void

    @Query private var downloadedTracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]

    private var favoriteSongIds: Set<String> {
        Set(allFavorites.map(\.id))
    }

    init(
        songs: [DisplayableSong],
        serverId: UUID,
        downloadingIds: Set<String>,
        onTap: @escaping (Int) -> Void,
        onDownload: @escaping (String) -> Void,
        onRemoveDownload: @escaping (String) -> Void
    ) {
        self.songs = songs
        self.downloadingIds = downloadingIds
        self.onTap = onTap
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        let sid = serverId
        _downloadedTracks = Query(filter: #Predicate<DownloadedTrack> { $0.serverId == sid })
    }

    var body: some View {
        // Both sets are built once per body evaluation rather than inside the row closure: this
        // list can hold the whole library, and rebuilding them per row would make it quadratic.
        let downloadedSongIds = Set(downloadedTracks.map(\.songId))
        let favoriteIds = favoriteSongIds
        // Identified by position, not by `Array(songs.enumerated())`: that copied every song into
        // a new array on each render, for a list that can hold the whole library. The positions
        // are also what the A–Z jump bar scrolls to.
        ForEach(songs.indices, id: \.self) { index in
            let song = songs[index]
            let liveDownloaded = downloadedSongIds.contains(song.id)
            let isDownloading = downloadingIds.contains(song.id)
            SongRow(
                song: song.withDownloaded(liveDownloaded),
                index: index + 1,
                showCoverArt: true,
                isFavorite: favoriteIds.contains("song:\(song.id)"),
                onDownload: (liveDownloaded || isDownloading) ? nil : { onDownload(song.id) },
                onRemoveDownload: liveDownloaded ? { onRemoveDownload(song.id) } : nil,
                isDownloading: isDownloading
            )
            .contentShape(Rectangle())
            .onTapGesture { onTap(index) }
            .songSwipeActions(
                song: song.withDownloaded(liveDownloaded),
                onDownload: (liveDownloaded || isDownloading) ? nil : { onDownload(song.id) }
            )
            // No `.id()` on the row: an explicit identity on every List row makes SwiftUI resolve
            // all of them up front instead of lazily, which a 100k+ song library does not survive.
            // The ForEach identity above is what `scrollTo` targets.
        }
    }
}

#if os(iOS)
/// Solid Play + outline Shuffle capsule row shared by the online and offline Songs lists
/// (prototype `.songs-actions`), built from the same pixel button styles as the other pixel screens.
/// Play starts the given list from its first song; Shuffle plays that list shuffled. The optional
/// trailing accessory carries the online list's Download-all circle button.
struct PixelSongsPlayShuffleBar<Accessory: View>: View {
    let isPlayEnabled: Bool
    let isShuffleEnabled: Bool
    let onPlay: () -> Void
    let onShuffle: () -> Void
    private let accessory: Accessory

    init(
        isPlayEnabled: Bool,
        isShuffleEnabled: Bool,
        onPlay: @escaping () -> Void,
        onShuffle: @escaping () -> Void,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.isPlayEnabled = isPlayEnabled
        self.isShuffleEnabled = isShuffleEnabled
        self.onPlay = onPlay
        self.onShuffle = onShuffle
        self.accessory = accessory()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let background = Color(pixelHex: palette.bg)

        return HStack(spacing: 10) {
            Button(action: onPlay) {
                HStack(spacing: 8) {
                    PixelIcon(.play, size: 24, color: background)
                    Text("Play")
                }
            }
            .buttonStyle(PixelSongsFavoritesActionButtonStyle(kind: .solid))
            .disabled(!isPlayEnabled)
            .opacity(isPlayEnabled ? 1 : 0.45)
            .accessibilityLabel(Text("Play"))

            Button(action: onShuffle) {
                HStack(spacing: 8) {
                    PixelIcon(.shuffle, size: 24, color: accent)
                    Text("Shuffle")
                }
            }
            .buttonStyle(PixelSongsFavoritesActionButtonStyle(kind: .outline))
            .disabled(!isShuffleEnabled)
            .opacity(isShuffleEnabled ? 1 : 0.45)
            .accessibilityLabel(Text("Shuffle"))

            accessory
        }
    }
}

extension PixelSongsPlayShuffleBar where Accessory == EmptyView {
    init(
        isPlayEnabled: Bool,
        isShuffleEnabled: Bool,
        onPlay: @escaping () -> Void,
        onShuffle: @escaping () -> Void
    ) {
        self.init(
            isPlayEnabled: isPlayEnabled,
            isShuffleEnabled: isShuffleEnabled,
            onPlay: onPlay,
            onShuffle: onShuffle,
            accessory: { EmptyView() }
        )
    }
}
#endif
