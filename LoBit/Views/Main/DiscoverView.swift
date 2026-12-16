// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftSonic

struct DiscoverView: View {
    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var vm: DiscoverViewModel?
    @Namespace private var recentlyPlayedNS
    @Namespace private var mostPlayedNS
    @State private var yearlyPlaylists: [WrappedYearlyPlaylist] = []
    @State private var radioStations: [InternetRadioStation] = []
    #if os(iOS)
    @Namespace private var freshReleaseZoomNamespace
    #else
    @State private var selectedRelease: AlbumRecommendation?
    #endif
    @State private var showAllFreshReleases = false
    @State private var allReleasesVM: AllFreshReleasesViewModel?
    @State private var isListenBrainzConnected: Bool = false
    /// Moods that have a server playlist to open. Empty when AudioMuse is unconfigured or has
    /// never completed a sync — the section then disappears entirely rather than showing dead tiles.
    @State private var availableMoods: [(mood: Mood, playlistId: String)] = []

    var body: some View {
        ScrollView {
            #if os(iOS)
            pixelContent
            #else
            LazyVStack(alignment: .leading, spacing: LoBitSpacing.l) {
                if let vm {
                    if vm.isErrorState {
                        errorBanner(vm: vm)
                    } else {
                        freshReleasesSection(vm: vm)
                        recentlyPlayedSection(vm: vm)
                        mostPlayedSection(vm: vm)
                    }
                    smartShuffleSection
                    moodsSection
                    wrappedSection
                    internetRadioSection
                }
            }
            .padding(.vertical, LoBitSpacing.m)
            #endif
        }
        #if os(iOS)
        .pixelScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        #endif
        .miniPlayerBottomMargin()
        .loBitContentWidth()
        .navigationTitle("Discover")
        .task(id: container?.serverState.activeServer?.selectedMusicFolderId) {
            guard let container else { return }
            if vm == nil {
                vm = DiscoverViewModel(
                    libraryService: container.libraryService,
                    recommendationService: container.recommendationService
                )
            }
            if allReleasesVM == nil {
                allReleasesVM = AllFreshReleasesViewModel(recommendationService: container.recommendationService)
            }
            await vm?.load()
            isListenBrainzConnected = await container.listenBrainzService.currentSnapshot().isEnabled
            await vm?.loadFreshReleases()
            radioStations = (try? await container.radioService.listStations(forceRefresh: false)) ?? []
            guard let serverId = container.serverState.activeServer?.id.uuidString else { return }
            yearlyPlaylists = await container.wrappedPlaylistService.fetchYearlyPlaylists(serverId: serverId)
            await refreshMoods(serverId: serverId)
        }
        .refreshable {
            await vm?.load(forceRefresh: true)
            isListenBrainzConnected = await container?.listenBrainzService.currentSnapshot().isEnabled ?? false
            await vm?.loadFreshReleases()
            radioStations = (try? await container?.radioService.listStations(forceRefresh: true)) ?? []
        }
        #if os(iOS)
        .navigationDestination(for: AlbumRecommendation.self) { release in
            FreshReleaseDetailView(
                release: release,
                providers: container?.externalProvidersStore.load() ?? []
            )
            .loBitZoomTransition(
                sourceID: release.id ?? "\(release.artistName)-\(release.title)",
                in: freshReleaseZoomNamespace
            )
        }
        #else
        .sheet(isPresented: Binding(
            get: { selectedRelease != nil },
            set: { if !$0 { selectedRelease = nil } }
        )) {
            if let release = selectedRelease {
                NavigationStack {
                    FreshReleaseDetailView(release: release, providers: container?.externalProvidersStore.load() ?? [])
                }
            }
        }
        #endif
        .navigationDestination(isPresented: $showAllFreshReleases) {
            if let vm = allReleasesVM {
                AllFreshReleasesView(vm: vm)
            }
        }
    }

    #if os(iOS)
    // MARK: - Pixel content (iOS)

    private var pixelContent: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            PixelBigTitle("Discover")
                .padding(.horizontal, 16)
            if let vm {
                if vm.isErrorState {
                    PixelDiscoverErrorBanner(message: vm.loadError?.localizedDescription) {
                        Task { await vm.load(forceRefresh: true) }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                } else {
                    freshReleasesSection(vm: vm)
                    recentlyPlayedSection(vm: vm)
                    mostPlayedSection(vm: vm)
                }
                smartShuffleSection
                moodsSection
                wrappedSection
                internetRadioSection
            }
        }
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    // MARK: - Moods

    @ViewBuilder
    private var moodsSection: some View {
        if !availableMoods.isEmpty {
            #if os(iOS)
            VStack(alignment: .leading, spacing: 0) {
                PixelSectionHeader("Moods")
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(availableMoods, id: \.mood) { entry in
                            MoodCard(mood: entry.mood, playlistId: entry.playlistId)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                }
            }
            #else
            VStack(alignment: .leading, spacing: LoBitSpacing.s) {
                Text("Moods")
                    .font(.loBitSectionTitle)
                    .padding(.horizontal, LoBitSpacing.m)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LoBitSpacing.s) {
                        ForEach(availableMoods, id: \.mood) { entry in
                            MoodCard(mood: entry.mood, playlistId: entry.playlistId)
                        }
                    }
                    .padding(.horizontal, LoBitSpacing.m)
                }
            }
            #endif
        }
    }

    /// Runs the weekly sync if it is due, then reads back whichever moods now have a playlist.
    ///
    /// Deliberately awaited inside the screen's own task rather than fired and forgotten: the sync
    /// is a no-op on all but one launch a week, and on that launch the section should populate
    /// before the user scrolls past it.
    private func refreshMoods(serverId: String) async {
        guard let service = container?.moodPlaylistService else { return }
        _ = await BackgroundActivity.run("mood-playlists") {
            await service.runWeeklySyncIfNeeded(serverId: serverId)
        }
        var found: [(mood: Mood, playlistId: String)] = []
        for mood in Mood.allCases {
            if let id = await service.playlistId(for: mood, serverId: serverId) {
                found.append((mood, id))
            }
        }
        availableMoods = found
    }

    // MARK: - Sections

    @ViewBuilder
    private func freshReleasesSection(vm: DiscoverViewModel) -> some View {
        #if os(iOS)
        FreshReleasesCard(
            releases: vm.freshReleases,
            isLoading: vm.isLoadingFreshReleases,
            isListenBrainzConnected: isListenBrainzConnected,
            onSeeAll: { showAllFreshReleases = true },
            zoomNamespace: freshReleaseZoomNamespace
        )
        #else
        FreshReleasesCard(
            releases: vm.freshReleases,
            isLoading: vm.isLoadingFreshReleases,
            isListenBrainzConnected: isListenBrainzConnected,
            onSeeAll: { showAllFreshReleases = true },
            onTap: { release in selectedRelease = release }
        )
        #endif
    }

    private func recentlyPlayedSection(vm: DiscoverViewModel) -> some View {
        #if os(macOS)
        Group {
            if vm.isInitialLoading {
                section(title: "Recently Played") { skeletonScroll() }
            } else if vm.recentlyPlayed.isEmpty {
                section(title: "Recently Played") {
                    emptyStateMessage("No history yet — start playing some tracks.")
                }
            } else {
                CarouselSection(title: "Recently Played") {
                    ForEach(vm.recentlyPlayed, id: \.id) { album in
                        CarouselAlbumCard(album: album)
                    }
                }
            }
        }
        #else
        PixelDiscoverAlbumSection(
            title: "Recently Played",
            albums: vm.recentlyPlayed,
            isLoading: vm.isInitialLoading,
            emptyMessage: "No history yet — start playing some tracks.",
            namespace: recentlyPlayedNS
        )
        #endif
    }

    private func mostPlayedSection(vm: DiscoverViewModel) -> some View {
        #if os(macOS)
        Group {
            if vm.isInitialLoading {
                section(title: "Most Played") { skeletonScroll() }
            } else if vm.mostPlayed.isEmpty {
                section(title: "Most Played") {
                    emptyStateMessage("No frequent plays yet — your top tracks will appear here.")
                }
            } else {
                CarouselSection(title: "Most Played") {
                    ForEach(vm.mostPlayed, id: \.id) { album in
                        CarouselAlbumCard(album: album)
                    }
                }
            }
        }
        #else
        PixelDiscoverAlbumSection(
            title: "Most Played",
            albums: vm.mostPlayed,
            isLoading: vm.isInitialLoading,
            emptyMessage: "No frequent plays yet — your top tracks will appear here.",
            namespace: mostPlayedNS
        )
        #endif
    }

    private var isSmartShuffleActive: Bool { container?.playerState.isSmartShuffleActive == true }

    private var smartShuffleSection: some View {
        #if os(iOS)
        PixelDiscoverSmartShuffleSection(isActive: isSmartShuffleActive) {
            Task { await SmartShuffleControl.toggle(container) }
        }
        #else
        section(title: "Smart Shuffle") {
            Button {
                Task { await SmartShuffleControl.toggle(container) }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    Image(systemName: isSmartShuffleActive ? "sparkles" : "shuffle.circle.fill")
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isSmartShuffleActive ? "Exit Smart Shuffle" : "Rediscover Your Library")
                            .font(.loBitCellTitle)
                        Text("A random mix from your library")
                            .font(.loBitCaption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(LoBitSpacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.loBitAccent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, LoBitSpacing.m)
        }
        #endif
    }

    private var wrappedSection: some View {
        #if os(iOS)
        PixelDiscoverWrappedSection(
            yearlyPlaylists: yearlyPlaylists,
            currentYearCardYear: currentYearCardYear,
            currentYearMonths: currentYearMonths
        )
        #else
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack {
                Text("Wrapped")
                    .font(.loBitSectionTitle)
                Spacer(minLength: 0)
                NavigationLink {
                    WrappedYearlyListView()
                } label: {
                    Text("See all")
                        .font(.loBitCaption)
                        .foregroundStyle(Color.loBitAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, LoBitSpacing.m)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: LoBitSpacing.s) {
                    ForEach(yearlyPlaylists) { playlist in
                        WrappedYearlyCard(playlist: playlist)
                    }
                    if let year = currentYearCardYear {
                        WrappedCurrentYearCard(year: year)
                    }
                    ForEach(currentYearMonths, id: \.month) { item in
                        WrappedRecapMonthCard(period: .month(year: item.year, month: item.month))
                    }
                }
                .padding(.horizontal, LoBitSpacing.m)
            }
        }
        #endif
    }

    private var currentYearCardYear: Int? {
        let year = Calendar.current.component(.year, from: Date())
        guard !yearlyPlaylists.contains(where: { $0.year == year }) else { return nil }
        return year
    }

    private var currentYearMonths: [(year: Int, month: Int)] {
        let cal = Calendar.current
        let now = Date()
        let year = cal.component(.year, from: now)
        let currentMonth = cal.component(.month, from: now)
        return (1...currentMonth).reversed().map { (year, $0) }
    }

    private var internetRadioSection: some View {
        #if os(iOS)
        PixelDiscoverRadioSection(stations: radioStations)
        #else
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack {
                Text("Internet Radio")
                    .font(.loBitSectionTitle)
                Spacer(minLength: 0)
                NavigationLink {
                    RadioListView()
                } label: {
                    Text("See all")
                        .font(.loBitCaption)
                        .foregroundStyle(Color.loBitAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, LoBitSpacing.m)

            if radioStations.isEmpty {
                NavigationLink {
                    RadioListView()
                } label: {
                    HStack(spacing: LoBitSpacing.s) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.title2)
                            .foregroundStyle(Color.loBitAccent)
                        Text("Browse Stations")
                            .font(.loBitCellTitle)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(LoBitSpacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.loBitAccent.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, LoBitSpacing.m)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LoBitSpacing.s) {
                        ForEach(radioStations, id: \.id) { station in
                            RadioCard(station: station)
                        }
                    }
                    .padding(.horizontal, LoBitSpacing.m)
                }
            }
        }
        #endif
    }

    // MARK: - Helpers

    private func section<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            Text(title)
                .font(.loBitSectionTitle)
                .padding(.horizontal, LoBitSpacing.m)
            content()
        }
    }

    private func horizontalAlbumScroll(albums: [AlbumID3], namespace: Namespace.ID) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: LoBitSpacing.s) {
                ForEach(albums, id: \.id) { album in
                    NavigationLink {
                        #if os(macOS)
                        AlbumDetailMacOS(albumId: album.id, albumName: album.name, coverArtId: album.coverArt)
                        #else
                        AlbumDetailView(
                            album: album,
                            zoomSourceId: album.id,
                            zoomNamespace: namespace,
                            initialCoverImage: artworkImageCache.cachedImage(for: album.coverArt ?? album.id)
                        )
                        #endif
                    } label: {
                        AlbumCard(album: album)
                            .loBitMatchedTransitionSource(id: album.id, in: namespace)
                            .task(id: album.id) {
                                await artworkImageCache.load(coverArtId: album.coverArt ?? album.id)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LoBitSpacing.m)
        }
    }

    private func errorBanner(vm: DiscoverViewModel) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack(spacing: LoBitSpacing.s) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow) // warning state — not brand accent
                Text("Unable to load Discover")
                    .font(.loBitCellTitle)
            }
            if let message = vm.loadError?.localizedDescription {
                Text(message)
                    .font(.loBitCaption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Button {
                Task { await vm.load(forceRefresh: true) }
            } label: {
                Text("Retry")
                    .font(.loBitCellTitle)
                    .padding(.horizontal, LoBitSpacing.m)
                    .padding(.vertical, LoBitSpacing.s)
                    .background(Color.loBitAccent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(LoBitSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yellow.opacity(0.12)) // warning state — not brand accent
        .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
        .padding(.horizontal, LoBitSpacing.m)
    }

    private func skeletonScroll() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: LoBitSpacing.s) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                        SkeletonBlock(width: 140, height: 140, cornerRadius: LoBitCornerRadius.standard)
                        SkeletonBlock(width: 110, height: 12)
                        SkeletonBlock(width: 80, height: 10)
                    }
                    .frame(width: 140)
                }
            }
            .padding(.horizontal, LoBitSpacing.m)
        }
        .allowsHitTesting(false)
    }

    private func emptyStateMessage(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.loBitCaption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, LoBitSpacing.l)
            .padding(.horizontal, LoBitSpacing.m)
    }
}
