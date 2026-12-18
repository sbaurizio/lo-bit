// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct MainTabView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var searchText = ""
    @State private var searchPath = NavigationPath()
    @State private var discoverPath = NavigationPath()
    @State private var homePath = NavigationPath()
    @State private var playlistsPath = NavigationPath()
    @State private var settingsPath = NavigationPath()
    /// Navigation paths of the iPad sidebar library tabs, keyed by tab. `LibraryNavigationView`
    /// binds to its entry so the full player can push an album or artist on whichever tab the
    /// user is on.
    @State private var libraryPaths: [AppTab: NavigationPath] = [:]
    @State private var homeScrollToTopToken = 0
    @State private var selectedTab: AppTab = .home
    @State private var showingFullPlayer = false
    #if os(iOS)
    /// True while the software keyboard is on screen: the iPhone pixel bottom bars are hidden so
    /// they never ride up above the keyboard (kept below, covered by the keyboard).
    @State private var isKeyboardVisible = false
    #endif
    /// Set when the full player pushes an album or artist on a tab's stack: remembers which tab
    /// and how deep the marked page is, so popping it directly reopens the full player.
    @State private var playerReturnMarker: PlayerReturnMarker?
    @Namespace private var playerZoom
    private let fullPlayerZoomID = "full-player"

    private enum AppTab: Hashable {
        case home, discover, search, settings
        case playlists, albums, artists, songs, favorites, downloads
    }

    private struct PlayerReturnMarker: Equatable {
        let tab: AppTab
        let pathCount: Int
    }

    #if os(iOS)
    /// The sidebar layout is an iPad layout. Keyed on the idiom rather than the size class: an
    /// iPhone Pro Max in landscape reports a regular width too, and the idiom never changes at
    /// runtime, so the tab structure is never rebuilt under a live navigation stack.
    @MainActor private static var usesSidebarLayout: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }
    #endif

    private var hasTrack: Bool {
        container?.playerState.currentTrack != nil || container?.playerState.isLiveStream == true
    }

    /// Number of screens currently pushed on the navigation stack of `tab`.
    private func pathCount(for tab: AppTab) -> Int {
        switch tab {
        case .home:
            return homePath.count
        case .discover:
            return discoverPath.count
        case .search:
            return searchPath.count
        case .playlists:
            #if os(iOS)
            if Self.usesSidebarLayout {
                return libraryPaths[.playlists]?.count ?? 0
            }
            #endif
            return playlistsPath.count
        case .albums, .artists, .songs, .favorites, .downloads:
            return libraryPaths[tab]?.count ?? 0
        case .settings:
            return settingsPath.count
        }
    }

    private static let trackedTabs: [AppTab] = [
        .home, .discover, .search, .playlists, .settings, .albums, .artists, .songs, .favorites, .downloads
    ]

    /// Depth of every tab's stack, watched as one value to reopen the player (see below).
    private var pathCounts: [AppTab: Int] {
        var counts: [AppTab: Int] = [:]
        for tab in Self.trackedTabs { counts[tab] = pathCount(for: tab) }
        return counts
    }

    /// Reopens the full player when the page opened from it is popped directly (back button or
    /// swipe); any other path change past the marked position just clears the marker.
    private func handlePathCountChange(for tab: AppTab, oldCount: Int, newCount: Int) {
        guard let marker = playerReturnMarker, marker.tab == tab else { return }
        guard newCount < marker.pathCount else { return }
        playerReturnMarker = nil
        guard oldCount == marker.pathCount,
              newCount == marker.pathCount - 1,
              hasTrack else { return }
        showingFullPlayer = true
    }

    var body: some View {
        #if os(iOS)
        if !Self.usesSidebarLayout {
            iPhoneLayout
        } else {
            iPadLayout
        }
        #else
        tabs
            .safeAreaInset(edge: .bottom) {
                if hasTrack { MiniPlayerAccessoryView(showingFullPlayer: $showingFullPlayer) }
            }
            .sheet(isPresented: $showingFullPlayer) {
                FullPlayerView()
            }
        #endif
    }

    #if os(iOS)
    /// iPhone: system tab bar hidden, pixel mini player and pixel tab bar in a bottom safe-area inset.
    /// The bars extend into the bottom safe area so the tab bar sits close to the home indicator;
    /// their bottom padding is computed from the real safe-area inset.
    private var iPhoneLayout: some View {
        GeometryReader { proxy in
            let bottomSafeAreaInset = min(max(proxy.safeAreaInsets.bottom, 0), PixelBottomBarsMetrics.maxHomeIndicatorInset)
            let barsBottomPadding = PixelBottomBarsMetrics.bottomOffset(forSafeAreaInset: bottomSafeAreaInset)
            let barsScrollMargin = PixelBottomBarsMetrics.scrollMargin(
                forSafeAreaInset: bottomSafeAreaInset,
                hasTrack: hasTrack
            )

            tabs
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !isKeyboardVisible {
                        VStack(spacing: PixelBottomBarsMetrics.miniPlayerSpacing) {
                            if hasTrack {
                                PixelMiniPlayer(showingFullPlayer: $showingFullPlayer)
                                    .loBitMatchedTransitionSource(id: fullPlayerZoomID, in: playerZoom)
                            }
                            PixelTabBar(selection: pixelTabSelection)
                        }
                        .padding(.horizontal, PixelBottomBarsMetrics.horizontalInset)
                        .padding(.bottom, barsBottomPadding)
                        .background {
                            Color(pixelHex: ThemeStore.shared.palette.bg)
                                .ignoresSafeArea(edges: .bottom)
                        }
                        .ignoresSafeArea(.container, edges: .bottom)
                    }
                }
                .environment(\.pixelBarsScrollMargin, barsScrollMargin)
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                    isKeyboardVisible = true
                }
                .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                    isKeyboardVisible = false
                }
                .fullScreenCover(isPresented: $showingFullPlayer) {
                    PixelPlayerView()
                        .loBitZoomTransition(sourceID: fullPlayerZoomID, in: playerZoom)
                        .environment(\.pixelPlayerNavigation, playerNavigation)
                }
                .onChange(of: selectedTab) { _, newTab in
                    // Discover is not a tab on iPhone: any selection of .discover is pushed inside Home.
                    guard newTab == .discover else { return }
                    selectedTab = .home
                    homePath.append(HomeDiscoverRoute())
                }
        }
    }

    /// iPad: today's system tab bar / sidebar layout and mini player accessory, unchanged.
    @ViewBuilder
    private var iPadLayout: some View {
        if #available(iOS 26.0, *) {
            tabs
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory {
                    if hasTrack {
                        MiniPlayerAccessoryView(showingFullPlayer: $showingFullPlayer)
                            .environment(\.colorScheme, colorScheme)
                            .loBitMatchedTransitionSource(id: fullPlayerZoomID, in: playerZoom)
                    }
                }
                .fullScreenCover(isPresented: $showingFullPlayer) {
                    PixelPlayerView()
                        .loBitZoomTransition(sourceID: fullPlayerZoomID, in: playerZoom)
                        .environment(\.pixelPlayerNavigation, playerNavigation)
                }
        } else {
            // iOS 18: no tabViewBottomAccessory API. Float the mini player above the
            // tab bar via a bottom safe-area inset, supplying the material background
            // the accessory container would otherwise provide (glass falls back to
            // .ultraThinMaterial pre-26). The zoom transition stays — it's iOS 18+.
            tabs
                .safeAreaInset(edge: .bottom) {
                    if hasTrack {
                        MiniPlayerAccessoryView(showingFullPlayer: $showingFullPlayer)
                            .environment(\.colorScheme, colorScheme)
                            .loBitMatchedTransitionSource(id: fullPlayerZoomID, in: playerZoom)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: LoBitCornerRadius.large))
                            .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.large))
                            .overlay {
                                RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                            }
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
                            .padding(.horizontal, LoBitSpacing.s)
                            // Lift clear of the tab bar (safeAreaInset draws over it), plus a small gap.
                            .padding(.bottom, horizontalSizeClass == .compact
                                     ? LoBitSpacing.legacyTabBarHeight + LoBitSpacing.xs
                                     : LoBitSpacing.xs)
                    }
                }
                .fullScreenCover(isPresented: $showingFullPlayer) {
                    PixelPlayerView()
                        .loBitZoomTransition(sourceID: fullPlayerZoomID, in: playerZoom)
                        .environment(\.pixelPlayerNavigation, playerNavigation)
                }
        }
    }

    /// Search tab navigation stack. iPhone hides the system navigation bar because SearchView
    /// draws the pixel title and search field itself; iPad and macOS keep the system title.
    private var searchTabStack: some View {
        NavigationStack(path: $searchPath) {
            #if os(iOS)
            if Self.usesSidebarLayout {
                SearchView(searchQuery: $searchText, path: $searchPath)
                    .navigationTitle("Search")
                    .enableSwipeBack()
            } else {
                SearchView(searchQuery: $searchText, path: $searchPath)
                    .toolbar(.hidden, for: .navigationBar)
                    .enableSwipeBack()
            }
            #else
            SearchView(searchQuery: $searchText, path: $searchPath)
                .navigationTitle("Search")
                .enableSwipeBack()
            #endif
        }
        #if os(iOS)
        .toolbar(Self.usesSidebarLayout ? .automatic : .hidden, for: .tabBar)
        #endif
    }

    private var pixelTabSelection: Binding<PixelTab> {
        Binding(
            get: {
                switch selectedTab {
                case .playlists: return .playlists
                case .search: return .search
                case .settings: return .settings
                default: return .home
                }
            },
            set: { tab in
                // Switching tab or re-tapping the current tab to pop to root both leave the page
                // that was opened from the player, so the player must not reopen from it.
                playerReturnMarker = nil
                switch tab {
                case .home:
                    if selectedTab == .home {
                        // Re-tap: pop to the root, or scroll the root back to the top.
                        if homePath.isEmpty {
                            homeScrollToTopToken += 1
                        } else {
                            homePath = NavigationPath()
                        }
                    }
                    selectedTab = .home
                case .playlists:
                    if selectedTab == .playlists { playlistsPath = NavigationPath() }
                    selectedTab = .playlists
                case .search:
                    if selectedTab == .search { searchPath = NavigationPath() }
                    selectedTab = .search
                case .settings:
                    if selectedTab == .settings { settingsPath = NavigationPath() }
                    selectedTab = .settings
                }
            }
        )
    }

    /// Full-player navigation requests: close the player, then push the album or artist on the
    /// stack of the tab the user was on — never a modal sheet or a detached stack — so the
    /// pixel back button and swipe-back lead back to where they were.
    private var playerNavigation: PixelPlayerNavigation {
        PixelPlayerNavigation(
            goToAlbum: { albumId, albumName, coverArtId in
                showingFullPlayer = false
                pushOnCurrentTab(
                    .albumById(
                        id: albumId,
                        name: albumName,
                        subtitle: "",
                        coverArtId: coverArtId,
                        hasZoomSource: false
                    )
                )
            },
            goToArtist: { artistId, artistName, coverArtId in
                showingFullPlayer = false
                pushOnCurrentTab(
                    .artistById(id: artistId, name: artistName, coverArtId: coverArtId)
                )
            }
        )
    }

    /// Pushes a destination on the navigation stack of the currently selected tab.
    private func pushOnCurrentTab(_ destination: HomeDestination) {
        let tab = selectedTab
        let newPathCount = pathCount(for: tab) + 1
        switch tab {
        case .home:
            homePath.append(destination)
        case .discover:
            discoverPath.append(destination)
        case .search:
            searchPath.append(destination)
        case .playlists:
            if !Self.usesSidebarLayout {
                playlistsPath.append(destination)
            } else {
                appendLibraryDestination(destination, on: .playlists)
            }
        case .albums, .artists, .songs, .favorites, .downloads:
            appendLibraryDestination(destination, on: tab)
        case .settings:
            settingsPath.append(destination)
        }
        // Remember where the page opened from the full player sits on this tab's path, so
        // popping it brings the full player back. A stopped player has nothing to return to.
        if hasTrack {
            playerReturnMarker = PlayerReturnMarker(tab: tab, pathCount: newPathCount)
        }
    }

    /// Appends to one of the iPad sidebar library tabs' navigation paths.
    private func appendLibraryDestination(_ destination: HomeDestination, on tab: AppTab) {
        var path = libraryPaths[tab] ?? NavigationPath()
        path.append(destination)
        libraryPaths[tab] = path
    }

    /// Binding for one iPad library tab's navigation stack.
    private func libraryPathBinding(_ tab: AppTab) -> Binding<NavigationPath> {
        Binding(
            get: { libraryPaths[tab] ?? NavigationPath() },
            set: { libraryPaths[tab] = $0 }
        )
    }
    #endif

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                NavigationStack(path: $homePath) {
                    HomeView(scrollToTopToken: homeScrollToTopToken)
                        .enableSwipeBack()
                }
                #if os(iOS)
                .toolbar(Self.usesSidebarLayout ? .automatic : .hidden, for: .tabBar)
                #endif
            }

            #if os(iOS)
            // Discover stays a system tab on iPad. On iPhone it is reached from the Home library
            // section (pushed inside Home's stack) instead of the pixel tab bar.
            if Self.usesSidebarLayout {
                Tab("Discover", systemImage: "sparkles", value: AppTab.discover) {
                    NavigationStack(path: $discoverPath) {
                        DiscoverView()
                            .navigationDestination(for: HomeDestination.self) { destination in
                                HomeDestinationView(destination: destination)
                            }
                            .enableSwipeBack()
                    }
                    .toolbar(Self.usesSidebarLayout ? .automatic : .hidden, for: .tabBar)
                }
            }
            #else
            Tab("Discover", systemImage: "sparkles", value: AppTab.discover) {
                NavigationStack(path: $discoverPath) {
                    DiscoverView()
                        .enableSwipeBack()
                }
            }
            #endif

            #if os(iOS)
            // iPad only. On iPhone the section has no sidebar to live in, and `.sidebarAdaptable`
            // turns the compact tab bar into a hybrid of the two layouts — the iPhone keeps its
            // plain tab bar and reaches the library from Home, as it did before iPad support.
            if Self.usesSidebarLayout {
                TabSection("Library") {
                    Tab("Playlists", systemImage: "music.note.list", value: AppTab.playlists) {
                        LibraryNavigationView(destination: .libraryPlaylists, path: libraryPathBinding(.playlists))
                    }
                    Tab("Albums", systemImage: "square.stack", value: AppTab.albums) {
                        LibraryNavigationView(destination: .libraryAlbums, path: libraryPathBinding(.albums))
                    }
                    Tab("Artists", systemImage: "music.mic", value: AppTab.artists) {
                        LibraryNavigationView(destination: .libraryArtists, path: libraryPathBinding(.artists))
                    }
                    Tab("Songs", systemImage: "music.note", value: AppTab.songs) {
                        LibraryNavigationView(destination: .librarySongs, path: libraryPathBinding(.songs))
                    }
                    Tab("Favorites", systemImage: "star.fill", value: AppTab.favorites) {
                        LibraryNavigationView(destination: .libraryFavorites, path: libraryPathBinding(.favorites))
                    }
                    Tab("Downloads", systemImage: "arrow.down.circle.fill", value: AppTab.downloads) {
                        LibraryNavigationView(destination: .libraryDownloads, path: libraryPathBinding(.downloads))
                    }
                }
                .defaultVisibility(.hidden, for: .tabBar)
            }

            // iPhone only: Playlists and Settings own their navigation stacks, like the other pixel
            // tabs. iPad reaches Playlists from the sidebar and Settings from the Home gear menu.
            if !Self.usesSidebarLayout {
                Tab("Playlists", systemImage: "music.note.list", value: AppTab.playlists) {
                    NavigationStack(path: $playlistsPath) {
                        PlaylistListView()
                            .navigationDestination(for: HomeDestination.self) { destination in
                                HomeDestinationView(destination: destination)
                            }
                            .enableSwipeBack()
                    }
                    .toolbar(.hidden, for: .tabBar)
                }

                Tab("Settings", systemImage: "gear", value: AppTab.settings) {
                    NavigationStack(path: $settingsPath) {
                        SettingsView()
                            // Root has no back button or toolbar items, so let the pixel title start at
                            // the top; pushed settings pages keep their own pixel back button.
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: HomeDestination.self) { destination in
                                HomeDestinationView(destination: destination)
                            }
                            .enableSwipeBack()
                    }
                    .toolbar(.hidden, for: .tabBar)
                }
            }
            #endif

            Tab(value: AppTab.search, role: .search) {
                #if os(iOS)
                if Self.usesSidebarLayout {
                    // iPad keeps the system navigation title and `.searchable` field.
                    searchTabStack
                        .searchable(
                            text: $searchText,
                            placement: .automatic,
                            prompt: "Artists, albums, songs\u{2026}"
                        )
                } else {
                    // iPhone: SearchView draws the pixel title and pixel search field instead.
                    searchTabStack
                }
                #else
                searchTabStack
                    .searchable(text: $searchText, prompt: "Artists, albums, songs\u{2026}")
                #endif
            }
        }
        #if os(iOS)
        .modifier(SidebarAdaptableTabStyle(isEnabled: Self.usesSidebarLayout))
        #endif
        .accentColor(.loBitAccent)

        .task(id: container?.serverState.isOnline) {
            guard container?.serverState.isOnline == true else { return }
            try? await container?.favoritesService.syncFromServer()
        }
        .onChange(of: selectedTab) { _, _ in
            playerReturnMarker = nil
        }
        .onChange(of: hasTrack) { _, isPlaying in
            if !isPlaying { playerReturnMarker = nil }
        }
        // One watcher over every tab's depth: eleven separate `.onChange` modifiers made this body
        // too slow for the type checker.
        .onChange(of: pathCounts) { old, new in
            for (tab, newCount) in new {
                handlePathCountChange(for: tab, oldCount: old[tab] ?? 0, newCount: newCount)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .loBitNavigateToArtist)) { note in
            guard let id   = note.userInfo?["artistId"]   as? String,
                  let name = note.userInfo?["artistName"] as? String else { return }
            let coverArtId = note.userInfo?["coverArtId"] as? String
            playerReturnMarker = nil
            showingFullPlayer = false
            selectedTab = .home
            homePath.append(HomeDestination.artistById(id: id, name: name, coverArtId: coverArtId))
        }
        .onReceive(NotificationCenter.default.publisher(for: .loBitNavigateToPlaylist)) { note in
            guard let id   = note.userInfo?["playlistId"] as? String,
                  let name = note.userInfo?["name"]       as? String else { return }
            let coverArtId = note.userInfo?["coverArtId"] as? String
            playerReturnMarker = nil
            showingFullPlayer = false
            selectedTab = .home
            homePath.append(HomeDestination.playlistById(id: id, name: name, coverArtId: coverArtId, hasZoomSource: false))
        }
    }
}

#if os(iOS)
/// `.sidebarAdaptable` with the sidebar as the default placement on iPad; the system default
/// style everywhere else.
private struct SidebarAdaptableTabStyle: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .tabViewStyle(.sidebarAdaptable)
                .defaultAdaptableTabBarPlacement(.sidebar)
        } else {
            content
        }
    }
}

private struct LibraryNavigationView: View {
    let destination: HomeDestination
    @Binding var path: NavigationPath

    var body: some View {
        NavigationStack(path: $path) {
            HomeDestinationView(destination: destination)
                .navigationDestination(for: HomeDestination.self) { destination in
                    HomeDestinationView(destination: destination)
                }
                .enableSwipeBack()
        }
    }
}
#endif
