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
    @State private var searchText = ""
    @State private var searchPath = NavigationPath()
    @State private var discoverPath = NavigationPath()
    @State private var homePath = NavigationPath()
    @State private var playlistsPath = NavigationPath()
    @State private var settingsPath = NavigationPath()
    /// Settings pages are pushed with destination links, which `settingsPath` does not hold:
    /// a new id rebuilds the Settings stack at its root when the Settings tab is tapped again.
    @State private var settingsStackID = UUID()
    /// False while a settings page is pushed over the Settings root.
    @State private var settingsAtRoot = true
    @State private var homeScrollToTopToken = 0
    @State private var selectedTab: AppTab = .home
    @State private var showingFullPlayer = false
    #if os(iOS)
    /// True while the software keyboard is on screen: the pixel bottom bars are hidden so
    /// they never ride up above the keyboard (kept below, covered by the keyboard).
    @State private var isKeyboardVisible = false
    #endif
    @Namespace private var playerZoom
    private let fullPlayerZoomID = "full-player"

    private enum AppTab: Hashable {
        case home, discover, search, settings
        case playlists, albums, artists, songs, favorites, downloads
    }

    private var hasTrack: Bool {
        container?.playerState.currentTrack != nil || container?.playerState.isLiveStream == true
    }


    var body: some View {
        #if os(iOS)
        iPhoneLayout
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
    /// iPhone and iPad: system tab bar hidden, pixel mini player and pixel tab bar in a bottom
    /// safe-area inset. The bars extend into the bottom safe area so the tab bar sits close to the
    /// home indicator; their bottom padding is computed from the real safe-area inset. On wide
    /// screens the panels are capped to `PixelBottomBarsMetrics.maxBarWidth` and centered, while
    /// the background spans the full width.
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
                        .frame(maxWidth: PixelBottomBarsMetrics.maxBarWidth)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, PixelBottomBarsMetrics.horizontalInset)
                        .padding(.bottom, barsBottomPadding)
                        .background {
                            Color(pixelHex: ThemeStore.shared.palette.bg)
                                .ignoresSafeArea(edges: .bottom)
                        }
                        .ignoresSafeArea(.container, edges: .bottom)
                        // Pixel dialogs and action sheets are drawn inside the page, below these
                        // bars: fade the bars out (layout unchanged) so the dialog stays reachable.
                        .opacity(PixelOverlayTracker.shared.isOverlayActive ? 0 : 1)
                        .allowsHitTesting(!PixelOverlayTracker.shared.isOverlayActive)
                        .animation(.easeOut(duration: 0.16), value: PixelOverlayTracker.shared.isOverlayActive)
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
                    PixelPlayerStack()
                        .loBitZoomTransition(sourceID: fullPlayerZoomID, in: playerZoom)
                }
                .onChange(of: selectedTab) { _, newTab in
                    // Discover is not a tab on iPhone or iPad: any selection of .discover is pushed inside Home.
                    guard newTab == .discover else { return }
                    selectedTab = .home
                    homePath.append(HomeDiscoverRoute())
                }
        }
    }

    /// Search tab navigation stack. The pixel layout hides the system navigation bar because
    /// SearchView draws the pixel title and search field itself.
    private var searchTabStack: some View {
        NavigationStack(path: $searchPath) {
            #if os(iOS)
            SearchView(searchQuery: $searchText, path: $searchPath)
                .toolbar(.hidden, for: .navigationBar)
                .enableSwipeBack()
            #else
            SearchView(searchQuery: $searchText, path: $searchPath)
                .navigationTitle("Search")
                .enableSwipeBack()
            #endif
        }
        #if os(iOS)
        .toolbar(.hidden, for: .tabBar)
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
                    if selectedTab == .settings, !settingsAtRoot || !settingsPath.isEmpty {
                        settingsPath = NavigationPath()
                        settingsStackID = UUID()
                        settingsAtRoot = true
                    }
                    selectedTab = .settings
                }
            }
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
                .toolbar(.hidden, for: .tabBar)
                #endif
            }

            #if os(macOS)
            Tab("Discover", systemImage: "sparkles", value: AppTab.discover) {
                NavigationStack(path: $discoverPath) {
                    DiscoverView()
                        .enableSwipeBack()
                }
            }
            #endif

            #if os(iOS)
            // Playlists and Settings own their navigation stacks, like the other pixel tabs.
            // Discover is reached from the Home library section (pushed inside Home's stack).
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
                        .onAppear { settingsAtRoot = true }
                        .onDisappear { settingsAtRoot = false }
                }
                .id(settingsStackID)
                .toolbar(.hidden, for: .tabBar)
            }
            #endif

            Tab(value: AppTab.search, role: .search) {
                #if os(iOS)
                // The pixel layout: SearchView draws the pixel title and pixel search field itself.
                searchTabStack
                #else
                searchTabStack
                    .searchable(text: $searchText, prompt: "Artists, albums, songs\u{2026}")
                #endif
            }
        }
        .accentColor(.loBitAccent)

        .task(id: container?.serverState.isOnline) {
            guard container?.serverState.isOnline == true else { return }
            try? await container?.favoritesService.syncFromServer()
        }
        .onReceive(NotificationCenter.default.publisher(for: .loBitNavigateToArtist)) { note in
            guard let id   = note.userInfo?["artistId"]   as? String,
                  let name = note.userInfo?["artistName"] as? String else { return }
            let coverArtId = note.userInfo?["coverArtId"] as? String
            showingFullPlayer = false
            selectedTab = .home
            homePath.append(HomeDestination.artistById(id: id, name: name, coverArtId: coverArtId))
        }
        .onReceive(NotificationCenter.default.publisher(for: .loBitNavigateToPlaylist)) { note in
            guard let id   = note.userInfo?["playlistId"] as? String,
                  let name = note.userInfo?["name"]       as? String else { return }
            let coverArtId = note.userInfo?["coverArtId"] as? String
            showingFullPlayer = false
            selectedTab = .home
            homePath.append(HomeDestination.playlistById(id: id, name: name, coverArtId: coverArtId, hasZoomSource: false))
        }
    }
}
