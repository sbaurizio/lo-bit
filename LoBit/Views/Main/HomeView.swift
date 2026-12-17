// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftData
import SwiftSonic
#if os(iOS)
import UIKit
#endif

/// Value-based route for the Discover entry in Home's library section (iPhone reaches Discover
/// from Home instead of a tab).
nonisolated struct HomeDiscoverRoute: Hashable {}

struct HomeView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \PinnedItem.sortOrder) private var allPinnedItems: [PinnedItem]
    @Query private var recentDownloadedAlbums: [DownloadedAlbum]
    @Query private var recentDownloadedPlaylists: [DownloadedPlaylist]
    init(scrollToTopToken: Int = 0) {
        self.scrollToTopToken = scrollToTopToken
        var albumDescriptor = FetchDescriptor<DownloadedAlbum>(
            sortBy: [SortDescriptor(\DownloadedAlbum.downloadedAt, order: .reverse)]
        )
        albumDescriptor.fetchLimit = 24
        _recentDownloadedAlbums = Query(albumDescriptor)

        var playlistDescriptor = FetchDescriptor<DownloadedPlaylist>(
            sortBy: [SortDescriptor(\DownloadedPlaylist.downloadedAt, order: .reverse)]
        )
        playlistDescriptor.fetchLimit = 24
        _recentDownloadedPlaylists = Query(playlistDescriptor)
    }

    @Namespace private var pinnedZoomNamespace
    @Namespace private var recentlyAddedZoomNamespace
    @Namespace private var playlistZoomNamespace
    /// Bumped by the tab bar when Home is tapped again at its root: scroll back to the top.
    let scrollToTopToken: Int
    private static let scrollTopID = "home.top"

    @State private var viewModel: HomeViewModel?
    @State private var showCreatePlaylist = false
    @State private var navigateToSettings = false
    @State private var navigateToAllAlbums = false
    #if os(iOS)
    @State private var showGearMenu = false
    #endif
    // Local mutable copy for smooth drag-to-reorder; synced from @Query on count changes.
    @State private var localPinnedItems: [PinnedItem] = []
    @State private var dropTargetId: String?
    private let recentColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    private let pinnedColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var isOnline: Bool { container?.serverState.isOnline == true }

    private var recentDownloadedItems: [DownloadedItem] {
        let albumItems = recentDownloadedAlbums.map {
            DownloadedItem(
                id: "album:\($0.albumId)",
                itemId: $0.albumId,
                type: .album,
                name: $0.name,
                subtitle: $0.artist ?? "",
                coverArtId: $0.coverArtId,
                downloadedAt: $0.downloadedAt
            )
        }
        let playlistItems = recentDownloadedPlaylists.map {
            DownloadedItem(
                id: "playlist:\($0.playlistId)",
                itemId: $0.playlistId,
                type: .playlist,
                name: $0.name,
                subtitle: "",
                coverArtId: $0.coverArtId,
                downloadedAt: $0.downloadedAt
            )
        }
        return (albumItems + playlistItems)
            .sorted { $0.downloadedAt > $1.downloadedAt }
            .prefix(24)
            .map { $0 }
    }

    private var visiblePinnedItems: [PinnedItem] {
        guard container?.serverState.isOnline != true else { return localPinnedItems }
        return localPinnedItems.filter { isAvailableOffline($0) }
    }

    private func isAvailableOffline(_ item: PinnedItem) -> Bool {
        let itemId = item.itemId
        switch PinnedItemType(rawValue: item.itemType) {
        case .album:
            let descriptor = FetchDescriptor<DownloadedAlbum>(
                predicate: #Predicate { $0.albumId == itemId }
            )
            return (try? modelContext.fetch(descriptor).first) != nil
        case .playlist:
            let descriptor = FetchDescriptor<DownloadedPlaylist>(
                predicate: #Predicate { $0.playlistId == itemId }
            )
            return (try? modelContext.fetch(descriptor).first) != nil
        case .none:
            return false
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            scrollContent
                .onChange(of: scrollToTopToken) { _, _ in
                    // Settings and All Albums are pushed with isPresented, not through the tab's
                    // path, so the Home tab re-tap must close them here before scrolling.
                    if navigateToSettings || navigateToAllAlbums {
                        navigateToSettings = false
                        navigateToAllAlbums = false
                        return
                    }
                    withAnimation(.easeOut(duration: 0.3)) {
                        proxy.scrollTo(Self.scrollTopID, anchor: .top)
                    }
                }
        }
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: sectionSpacing) {
                #if os(iOS)
                titleRow
                if !visiblePinnedItems.isEmpty {
                    pinnedSection
                }
                if horizontalSizeClass != .regular {
                    librarySection
                }
                #endif
                #if os(macOS)
                macOSCarousels
                #else
                recentlySection
                #endif
            }
            .padding(.horizontal, LoBitSpacing.l)
            .padding(.top, LoBitSpacing.m)
            .padding(.bottom, LoBitSpacing.xl)
            .id(Self.scrollTopID)
        }
        #if os(iOS)
        .pixelScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
        #endif
        .miniPlayerBottomMargin()
        .navigationTitle("Home")
        .sheet(isPresented: $showCreatePlaylist) { CreatePlaylistSheet { _ in } }
        .navigationDestination(isPresented: $navigateToSettings) { SettingsView() }
        #if os(macOS)
        .navigationDestination(isPresented: $navigateToAllAlbums) { AlbumsListView() }
        #endif
        #if os(iOS)
        .navigationDestination(for: HomeDestination.self) { destination in
            HomeDestinationView(
                destination: destination,
                pinnedZoomNamespace: pinnedZoomNamespace,
                recentlyAddedZoomNamespace: recentlyAddedZoomNamespace,
                playlistZoomNamespace: playlistZoomNamespace
            )
        }
        .navigationDestination(for: HomeDiscoverRoute.self) { _ in
            // Discover was a tab root with a hidden bar and no title, so restore the pushed-screen
            // chrome (visible inline bar, pixel back button) when it is pushed from Home.
            DiscoverView()
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
                .pixelBackButton()
        }
        #endif
        .onAppear { localPinnedItems = allPinnedItems }
        .onChange(of: allPinnedItems.count) { _, _ in localPinnedItems = allPinnedItems }
        .task(id: container?.serverState.libraryLoadKey) {
            guard let svc = container?.libraryService else { return }
            if viewModel == nil { viewModel = HomeViewModel(libraryService: svc) }
            guard container?.serverState.isOnline == true else { return }
            await viewModel?.load()
        }
    }

    private var sectionSpacing: CGFloat {
        #if os(iOS)
        0
        #else
        LoBitSpacing.xl
        #endif
    }

    #if os(iOS)
    // MARK: - Title row

    private var titleRow: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)

        return HStack(spacing: 8) {
            PixelBigTitle("Home")
            // Renders nothing unless the server exposes more than one library.
            MusicFolderScopePicker()
            // iPad only: on iPhone Settings is a pixel tab and New Playlist lives in Playlists.
            if UIDevice.current.userInterfaceIdiom == .pad {
                Button {
                    showGearMenu.toggle()
                } label: {
                    PixelIcon(.gear, size: 32, color: accent2)
                        .frame(width: 40, height: 40)
                        .pixelPanel(padding: 0)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More options")
                .pixelMenu(isPresented: $showGearMenu, anchor: .host(edge: .trailing)) {
                    PixelMenuPanel(minWidth: 224) {
                        PixelMenuRow("New Playlist", icon: .glyph(.plus), isEnabled: isOnline) {
                            showGearMenu = false
                            showCreatePlaylist = true
                        }
                        PixelDivider()
                        PixelMenuRow("Settings", icon: .pixel(.gear)) {
                            showGearMenu = false
                            navigateToSettings = true
                        }
                    }
                }
            }
        }
        // Keep the dropdowns of this top row above the sections that scroll beneath it.
        .zIndex(1)
    }
    #endif

    // MARK: - macOS carousels

    #if os(macOS)
    @ViewBuilder
    private var macOSCarousels: some View {
        VStack(alignment: .leading, spacing: 32) {
            if isOnline {
                smartShuffleCard
            }
            if let vm = viewModel {
                if vm.isLoading && vm.recentAlbums.isEmpty && vm.recentlyPlayed.isEmpty && vm.mostPlayed.isEmpty {
                    ProgressView("Loading your library...")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                } else if let error = vm.error, vm.recentAlbums.isEmpty {
                    EmptyStateView(
                        systemImage: "exclamationmark.triangle",
                        title: "Unable to Load",
                        subtitle: LocalizedStringKey(error.displayMessage),
                        action: error.retryAction { Task { await vm.load() } }
                    )
                } else if !vm.isLoading && vm.recentAlbums.isEmpty && vm.recentlyPlayed.isEmpty && vm.mostPlayed.isEmpty {
                    EmptyStateView(
                        systemImage: "music.note.list",
                        title: "No music yet",
                        subtitle: "Add some music to your server to get started"
                    )
                } else {
                    VStack(alignment: .leading, spacing: 32) {
                        if !vm.recentAlbums.isEmpty {
                            CarouselSection(title: "Recently Added", onSeeAll: {
                                #if os(macOS)
                                NotificationCenter.default.post(name: .loBitSelectAlbums, object: nil)
                                #else
                                navigateToAllAlbums = true
                                #endif
                            }) {
                                ForEach(vm.recentAlbums) { album in
                                    CarouselAlbumCard(album: album)
                                }
                            }
                        }
                        if !vm.recentlyPlayed.isEmpty {
                            CarouselSection(title: "Recently Played") {
                                ForEach(vm.recentlyPlayed) { album in
                                    CarouselAlbumCard(album: album)
                                }
                            }
                        }
                        if !vm.mostPlayed.isEmpty {
                            CarouselSection(title: "Most Played") {
                                ForEach(vm.mostPlayed) { album in
                                    CarouselAlbumCard(album: album)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private var isSmartShuffleActive: Bool { container?.playerState.isSmartShuffleActive == true }

    private var smartShuffleCard: some View {
        Button {
            Task { await SmartShuffleControl.toggle(container) }
        } label: {
            HStack(spacing: LoBitSpacing.s) {
                Image(systemName: isSmartShuffleActive ? "sparkles" : "shuffle.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.loBitAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isSmartShuffleActive ? "Exit Smart Shuffle" : "Smart Shuffle")
                        .font(.loBitCellTitle)
                    Text("A random mix from your library")
                        .font(.loBitCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: isSmartShuffleActive ? "stop.fill" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.loBitAccent)
            }
            .padding(LoBitSpacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.loBitAccent.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
            .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
    #endif

    // MARK: - Pinned section

    private var pinnedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Pinned")
            LazyVGrid(columns: pinnedColumns, spacing: 10) {
                ForEach(visiblePinnedItems) { item in
                    PixelHomePinnedTile(item: item, namespace: pinnedZoomNamespace)
                        .scaleEffect(dropTargetId == item.id ? 1.05 : 1.0)
                        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: dropTargetId)
                        .draggable(item.id)
                        .dropDestination(for: String.self) { droppedIds, _ in
                            guard let sourceId = droppedIds.first,
                                  sourceId != item.id,
                                  let sourceIdx = localPinnedItems.firstIndex(where: { $0.id == sourceId }),
                                  let destIdx = localPinnedItems.firstIndex(where: { $0.id == item.id })
                            else { return false }
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                localPinnedItems.move(
                                    fromOffsets: IndexSet(integer: sourceIdx),
                                    toOffset: destIdx > sourceIdx ? destIdx + 1 : destIdx
                                )
                            }
                            container?.pinService.reorder(items: localPinnedItems)
                            return true
                        } isTargeted: { targeted in
                            dropTargetId = targeted ? item.id : nil
                        }
                }
            }
        }
    }

    // MARK: - Library section

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Library")
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    #if os(iOS)
                    // iPhone only: Discover is still a system sidebar tab on iPad.
                    if UIDevice.current.userInterfaceIdiom != .pad {
                        NavigationLink(value: HomeDiscoverRoute()) {
                            PixelHomeLibraryRow(title: "Discover", icon: .sparkles)
                        }
                        .buttonStyle(.plain)
                        PixelDivider()
                    }
                    #endif
                    NavigationLink(value: HomeDestination.libraryPlaylists) {
                        PixelHomeLibraryRow(title: "Playlists", icon: .playlist)
                    }
                    .buttonStyle(.plain)
                    PixelDivider()
                    NavigationLink(value: HomeDestination.libraryAlbums) {
                        PixelHomeLibraryRow(title: "Albums", icon: .album)
                    }
                    .buttonStyle(.plain)
                    PixelDivider()
                    NavigationLink(value: HomeDestination.libraryArtists) {
                        PixelHomeLibraryRow(title: "Artists", icon: .mic)
                    }
                    .buttonStyle(.plain)
                    PixelDivider()
                    NavigationLink(value: HomeDestination.librarySongs) {
                        PixelHomeLibraryRow(title: "Songs", icon: .note)
                    }
                    .buttonStyle(.plain)
                    PixelDivider()
                    NavigationLink(value: HomeDestination.libraryFavorites) {
                        PixelHomeLibraryRow(title: "Favorites", icon: .star)
                    }
                    .buttonStyle(.plain)
                    PixelDivider()
                    NavigationLink(value: HomeDestination.libraryDownloads) {
                        PixelHomeLibraryRow(title: "Downloads", icon: .download)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Recently section (online = Recently Added, offline = Recently Downloaded)

    @ViewBuilder
    private var recentlySection: some View {
        if isOnline {
            if let vm = viewModel, !vm.recentAlbums.isEmpty || vm.isLoading {
                VStack(alignment: .leading, spacing: 0) {
                    PixelSectionHeader("Recently Added")
                    if vm.isLoading && vm.recentAlbums.isEmpty {
                        LazyVGrid(columns: recentColumns, spacing: 12) {
                            ForEach(0..<6, id: \.self) { _ in SkeletonAlbumCard() }
                        }
                    } else {
                        LazyVGrid(columns: recentColumns, spacing: 12) {
                            ForEach(vm.recentAlbums) { album in
                                NavigationLink(value: HomeDestination.album(album)) {
                                    PixelHomeAlbumCard(album: album, namespace: recentlyAddedZoomNamespace)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                PixelSectionHeader("Recently Downloaded")
                if recentDownloadedItems.isEmpty {
                    EmptyStateView(
                        systemImage: "arrow.down.circle",
                        title: "No downloads yet",
                        subtitle: "Albums and playlists you download will appear here"
                    )
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            ForEach(recentDownloadedItems) { item in
                                let dest: HomeDestination = item.type == .album
                                    ? .albumById(id: item.itemId, name: item.name, subtitle: item.subtitle, coverArtId: item.coverArtId, hasZoomSource: false)
                                    : .playlistById(id: item.itemId, name: item.name, coverArtId: item.coverArtId, hasZoomSource: false)
                                PixelHomeDownloadedCard(item: item, destination: dest)
                            }
                        }
                        .padding(.bottom, 8)
                    }
                }
            }
        }
    }
}
