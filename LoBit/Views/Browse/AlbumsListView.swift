// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftData
import SwiftSonic
import OSLog

struct AlbumsListView: View {
    @Environment(\.appContainer) private var container
    @State private var viewModel: AlbumListViewModel?
    #if os(iOS)
    @State private var showSortMenu = false
    @State private var sortMenuAnchor: CGRect = .zero
    #endif
    /// Shared album ordering, persisted and reused by the artist discography too.
    @AppStorage("lo-bit.albumSort") private var albumSort: AlbumSort = .recentlyAdded
    /// Honor saved choices; otherwise use a grid when the window has room for one.
    #if os(macOS)
    @AppStorage("lo-bit.albumListGrid") private var gridLayout = true
    #else
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("lo-bit.albumListGrid") private var gridPreference: Bool?

    private var gridLayout: Bool {
        get { gridPreference ?? (horizontalSizeClass == .regular) }
        nonmutating set { gridPreference = newValue }
    }
    #endif

    /// Albums in the user's chosen order (client-side, so switching sort never re-fetches).
    private func sortedAlbums(_ vm: AlbumListViewModel) -> [AlbumID3] { albumSort.sorted(vm.albums) }

    var body: some View {
        Group {
            if let vm = viewModel {
                content(vm)
            } else {
                #if os(iOS)
                AlbumsPixelLoadingState()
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
            PixelAlbumSortMenuPanel(sort: $albumSort, isPresented: $showSortMenu)
        }
        #else
        .navigationTitle("Albums")
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                #if os(iOS)
                HStack(spacing: 2) {
                    PixelAlbumSortMenu(
                        sort: $albumSort,
                        isPresented: $showSortMenu,
                        anchorFrame: $sortMenuAnchor
                    )
                    Button {
                        gridLayout.toggle()
                    } label: {
                        PixelIcon(
                            gridLayout ? .listView : .gridView,
                            size: 24,
                            color: Color(pixelHex: ThemeStore.shared.palette.text)
                        )
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(gridLayout ? "List view" : "Grid view")
                }
                #else
                HStack(spacing: 2) {
                    AlbumSortMenu(sort: $albumSort)
                    Button {
                        gridLayout.toggle()
                    } label: {
                        Image(systemName: gridLayout ? "list.bullet" : "square.grid.2x2")
                    }
                    .accessibilityLabel(gridLayout ? "List view" : "Grid view")
                }
                #endif
            }
            #if os(iOS)
            .loBitSharedBackgroundVisibility(.hidden)
            #endif
        }
        .task(id: container?.serverState.libraryLoadKey) {
            Logger.boot.notice("🟢 AlbumsListView task fired — activeServer=\(String(describing: container?.serverState.activeServer?.baseURL), privacy: .public) isOnline=\(String(describing: container?.serverState.isOnline), privacy: .public)")
            guard let svc = container?.libraryService else {
                Logger.boot.error("🔴 AlbumsListView: container?.libraryService is nil — skipping")
                return
            }
            if viewModel == nil { viewModel = AlbumListViewModel(libraryService: svc) }
            guard container?.serverState.isOnline == true else {
                Logger.boot.notice("🟡 AlbumsListView: isOnline=false — skipping load")
                return
            }
            await viewModel?.load()
        }
    }

    @ViewBuilder
    private func content(_ vm: AlbumListViewModel) -> some View {
        if vm.isLoading && vm.albums.isEmpty {
            #if os(iOS)
            AlbumsPixelLoadingState()
            #else
            LoadingStateView()
            #endif
        } else if container?.serverState.isOnline == false && vm.albums.isEmpty {
            if let serverId = container?.serverState.activeServer?.id {
                OfflineAlbumsContent(serverId: serverId)
            } else {
                #if os(iOS)
                PixelAlbumEmptyState(
                    systemImage: "wifi.slash",
                    title: "You're Offline",
                    subtitle: "Connect to your server to browse albums."
                )
                #else
                EmptyStateView(
                    systemImage: "wifi.slash",
                    title: "You're Offline",
                    subtitle: "Connect to your server to browse albums."
                )
                #endif
            }
        } else if let error = vm.error, vm.albums.isEmpty {
            #if os(iOS)
            PixelAlbumEmptyState(
                systemImage: "exclamationmark.triangle",
                title: "Unable to Load Albums",
                subtitle: LocalizedStringKey(error.displayMessage),
                action: error.retryAction { Task { await vm.load() } }
            )
            #else
            EmptyStateView(
                systemImage: "exclamationmark.triangle",
                title: "Unable to Load Albums",
                subtitle: LocalizedStringKey(error.displayMessage),
                action: error.retryAction { Task { await vm.load() } }
            )
            #endif
        } else if vm.albums.isEmpty {
            #if os(iOS)
            PixelAlbumEmptyState(
                systemImage: "square.stack",
                title: "No Albums",
                subtitle: "Your library appears to be empty."
            )
            #else
            EmptyStateView(
                systemImage: "square.stack",
                title: "No Albums",
                subtitle: "Your library appears to be empty."
            )
            #endif
        } else if gridLayout {
            albumsGrid(vm)
        } else {
            albumsList(vm)
        }
    }

    /// List of AlbumRow (with the A–Z jump bar on iOS when sorted by name or artist).
    @ViewBuilder
    private func albumsList(_ vm: AlbumListViewModel) -> some View {
        let albums = sortedAlbums(vm)
        #if os(iOS)
        ScrollViewReader { proxy in
            List {
                header(vm)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    NavigationLink(value: HomeDestination.album(album)) {
                        VStack(spacing: 0) {
                            PixelAlbumListRow(
                                albumId: album.id,
                                name: album.name,
                                artist: album.artist,
                                year: album.year,
                                coverArtId: album.coverArt,
                                showsYear: albumSort == .releaseYear
                            )
                            .padding(.top, index == 0 ? 0 : 10)
                            .padding(.bottom, 10)

                            if index < albums.count - 1 {
                                PixelDivider()
                            }
                        }
                    }
                    .id(album.id)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .miniPlayerBottomMargin()
            .refreshable { await vm.load() }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                // The A–Z jump bar only makes sense when sorted alphabetically, keyed by what is
                // sorted on — and addressing only the albums it can honestly reach.
                if let alphabetKey = albumSort.alphabetKeyPath, albums.count >= 20 {
                    let addressable = albumSort.alphabetAddressableAlbums(albums)
                    PixelAlphabetJumpBar(
                        availableLetters: addressable.availableAlphabetLetters(keyPath: alphabetKey),
                        onLetterTap: { letter in
                            if let id = firstAlphabetItemID(forLetter: letter, in: addressable, keyPath: alphabetKey) {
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
        #else
        ScrollViewReader { proxy in
            List(albums) { album in
                NavigationLink(value: HomeDestination.album(album)) {
                    AlbumRow(
                        albumId: album.id,
                        name: album.name,
                        artist: album.artist,
                        year: album.year,
                        coverArtId: album.coverArt
                    )
                }
                .id(album.id)
            }
            .listStyle(.plain)
            .miniPlayerBottomMargin()
            .refreshable { await vm.load() }
        }
        #endif
    }

    #if os(iOS)
    /// Content header shared by the grid and list layouts: big pixel title, count/sort subline and sort chips.
    private func header(_ vm: AlbumListViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        return VStack(alignment: .leading, spacing: 0) {
            PixelBigTitle("Albums")

            Text("\(vm.albums.count) albums · sorted by \(albumSort.label)")
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: palette.dim))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, -4)
                .padding(.bottom, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AlbumSort.allCases, id: \.self) { option in
                        Button {
                            albumSort = option
                        } label: {
                            PixelAlbumSortChip(title: option.label, isSelected: albumSort == option)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.label)
                        .accessibilityAddTraits(albumSort == option ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    /// Grid of AlbumGridCell — responsive column count on macOS, adaptive on iOS.
    @ViewBuilder
    private func albumsGrid(_ vm: AlbumListViewModel) -> some View {
        #if os(macOS)
        GeometryReader { geo in
            let count = Self.gridColumnCount(for: geo.size.width)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: count)
            ScrollView {
                LazyVGrid(columns: columns, spacing: 24) {
                    ForEach(sortedAlbums(vm)) { album in
                        NavigationLink(value: HomeDestination.album(album)) {
                            AlbumGridCell(album: album)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(24)
            }
            .refreshable { await vm.load() }
        }
        #else
        let columns = pixelGridColumns
        let spacing = pixelGridSpacing
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(vm)

                LazyVGrid(columns: columns, spacing: spacing) {
                    ForEach(sortedAlbums(vm)) { album in
                        NavigationLink(value: HomeDestination.album(album)) {
                            PixelAlbumListCard(
                                album: album,
                                showsYear: albumSort == .releaseYear
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
        }
        .refreshable { await vm.load() }
        .miniPlayerBottomMargin()
        #endif
    }

    #if os(iOS)
    /// Two columns on iPhone; the existing adaptive columns on iPad.
    private var pixelGridColumns: [GridItem] {
        let spacing = pixelGridSpacing
        if horizontalSizeClass == .regular {
            return [GridItem(.adaptive(minimum: 110, maximum: 180), spacing: spacing)]
        }
        return [
            GridItem(.flexible(), spacing: spacing),
            GridItem(.flexible(), spacing: spacing)
        ]
    }

    private var pixelGridSpacing: CGFloat {
        horizontalSizeClass == .regular ? LoBitSpacing.l : 12
    }
    #endif

    #if os(macOS)
    private static func gridColumnCount(for width: CGFloat) -> Int {
        switch width {
        case ..<900:  return 3
        case ..<1200: return 4
        case ..<1600: return 5
        default:      return 6
        }
    }
    #endif
}

// MARK: - Offline Albums

private struct OfflineAlbumsContent: View {
    let serverId: UUID
    @Query private var albums: [DownloadedAlbum]
    @Query private var tracks: [DownloadedTrack]

    init(serverId: UUID) {
        self.serverId = serverId
        let sid = serverId
        _albums = Query(
            filter: #Predicate<DownloadedAlbum> { album in album.serverId == sid },
            sort: [SortDescriptor(\DownloadedAlbum.name)]
        )
        _tracks = Query(filter: #Predicate<DownloadedTrack> { track in track.serverId == sid })
    }

    private var displayAlbums: [DownloadedAlbumDisplay] {
        DownloadedAlbumMerger.merge(records: albums, tracks: tracks)
    }

    var body: some View {
        if displayAlbums.isEmpty {
            #if os(iOS)
            PixelAlbumEmptyState(
                systemImage: "wifi.slash",
                title: "You're Offline",
                subtitle: "No downloaded albums available. Download albums while online to listen offline."
            )
            #else
            EmptyStateView(
                systemImage: "wifi.slash",
                title: "You're Offline",
                subtitle: "No downloaded albums available. Download albums while online to listen offline."
            )
            #endif
        } else {
            #if os(iOS)
            pixelAlbumsList
            #else
            List {
                Section("Downloaded Albums") {
                    ForEach(displayAlbums) { display in
                        NavigationLink(value: HomeDestination.downloadedAlbum(display)) {
                            AlbumRow(
                                albumId: display.albumId,
                                name: display.name,
                                artist: display.artist,
                                year: nil,
                                coverArtId: display.coverArtId
                            )
                        }
                    }
                }
            }
            .listStyle(.plain)
            #endif
        }
    }

    #if os(iOS)
    /// Pixel-styled offline albums list: same section heading, rows and destinations as the legacy list.
    private var pixelAlbumsList: some View {
        let items = displayAlbums
        return List {
            PixelSectionHeader("Downloaded Albums")
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            ForEach(Array(items.enumerated()), id: \.element.id) { index, display in
                NavigationLink(value: HomeDestination.downloadedAlbum(display)) {
                    VStack(spacing: 0) {
                        PixelAlbumListRow(
                            albumId: display.albumId,
                            name: display.name,
                            artist: display.artist,
                            year: nil,
                            coverArtId: display.coverArtId,
                            showsYear: false
                        )
                        .padding(.top, index == 0 ? 0 : 10)
                        .padding(.bottom, 10)

                        if index < items.count - 1 {
                            PixelDivider()
                        }
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .contentMargins(.horizontal, 16, for: .scrollContent)
    }
    #endif
}

// MARK: - Pixel states

/// Pixel-styled loading state matching `LoadingStateView`'s spinner content.
private struct AlbumsPixelLoadingState: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        VStack(spacing: LoBitSpacing.m) {
            ProgressView()
                .controlSize(.large)
                .tint(Color(pixelHex: palette.accent))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(LoBitSpacing.xl)
    }
}

/// Pixel-styled empty/error state with the same content as `EmptyStateView`.
private struct PixelAlbumEmptyState: View {
    let systemImage: String
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var action: EmptyStateView.Action? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(spacing: LoBitSpacing.l) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(dim)

            VStack(spacing: LoBitSpacing.s) {
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .multilineTextAlignment(.center)
                if let subtitle {
                    Text(subtitle)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
            }

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
            }
        }
        .padding(LoBitSpacing.xxxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
