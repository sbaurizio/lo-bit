// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftSonic
import SwiftData

struct ArtistDetailView: View {
    let artist: ArtistID3

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var viewModel: ArtistDetailViewModel?
    @State private var selectedOutOfLibraryArtist: SimilarArtistRecommendation?
    @Query private var artistFavoriteMatches: [FavoriteRecord]
    /// Every starred song (ids only). Filtering the fetched liked list through this makes the section
    /// react instantly when a track is unstarred from its context menu, with no refetch.
    @Query(filter: #Predicate<FavoriteRecord> { $0.itemType == "song" })
    private var songFavorites: [FavoriteRecord]
    @Environment(DominantColorExtractor.self) private var colorExtractor
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var dominantColor: Color = .clear
    /// Shared album ordering, persisted and reused by the global album list too.
    @AppStorage("lo-bit.albumSort") private var albumSort: AlbumSort = .recentlyAdded
    /// Discography layout: false = 2-row horizontal scroll (default), true = vertical grid (nicer for big
    /// catalogues where horizontal scrolling gets tedious).
    @AppStorage("lo-bit.artistAlbumsGrid") private var artistAlbumsGrid = false
    /// Fixed cover height — the artist photo NEVER resizes when the content below it grows.
    private var heroCoverHeight: CGFloat {
        horizontalSizeClass == .regular ? LoBitLayout.artistHeroHeight : LoBitLayout.compactArtistHeroHeight
    }
    /// Height of the collapsed content, measured while collapsed (also catches the async bio arriving).
    /// The hero grows DOWNWARD by the delta so expanding the bio pushes the page down while the cover
    /// stays put; collapsed artists (no/short bio) keep the transport at the cover's foot.
    @State private var heroCollapsedContentHeight: CGFloat = 336
    @State private var bioExpanded = false
    /// Shows a spinner in place of the Instant Mix button while a mix is being generated (anti-spam).
    @State private var isGeneratingMix = false
    /// The artist photo full-frame, grown out of the hero by the app's zoom transition.
    @State private var isCoverExpanded = false
    @Namespace private var coverZoom
    /// Offset that bottom-aligns the COLLAPSED content to the cover's foot. Because it depends only on the
    /// collapsed height (frozen while expanded), the name stays put when the bio expands — the extra lines
    /// reveal downward from a fixed top instead of the whole block jumping. The hero itself has NO fixed
    /// height: the ZStack grows to fit the content, so the text is never height-constrained (no deadlock).
    private var heroContentTopInset: CGFloat { max(0, heroCoverHeight - heroCollapsedContentHeight) }
    #if os(iOS)
    /// Width of the pixel hero measured from the layout (the cover art is a full-width square).
    @State private var pixelHeroWidth: CGFloat = 390
    /// Height of the collapsed pixel hero content, measured while collapsed so expanding the bio
    /// grows the hero downward while the cover art stays put.
    @State private var pixelHeroCollapsedContentHeight: CGFloat = 280
    @State private var showAlbumSortMenu = false
    @State private var albumSortMenuAnchor: CGRect = .zero
    #endif

    init(artist: ArtistID3) {
        self.artist = artist
        let cid = "artist:\(artist.id)"
        _artistFavoriteMatches = Query(filter: #Predicate<FavoriteRecord> { $0.id == cid })
    }

    init(artistId: String, artistName: String, coverArtId: String?) {
        self.init(artist: ArtistID3(id: artistId, name: artistName, coverArt: coverArtId))
    }

    private var isArtistFavorite: Bool { !artistFavoriteMatches.isEmpty }
    private var isOnline: Bool { container?.serverState.isOnline == true }

    // MARK: Theming — reuses the playlist/album dominant-color theme + ColorContrastUtils (no reimplementation).
    private var theme: PlaylistTheme { PlaylistTheme(dominantColor: dominantColor) }
    private var bodyColor: Color { theme.isThemed ? theme.dominantColor : systemBackgroundColor }
    private var headerTextColor: Color { theme.contentColor }
    private var headerSecondaryColor: Color { theme.secondaryContentColor }
    private var systemBackgroundColor: Color {
        #if canImport(UIKit)
        Color(UIColor.systemBackground)
        #else
        Color(NSColor.windowBackgroundColor)
        #endif
    }
    /// The artist photo (server artist cover) drives the hero; falls back to the latest release's cover, then
    /// the artist id (placeholder glyph).
    private var heroCoverArtId: String {
        if let cover = viewModel?.artist?.coverArt, !cover.isEmpty { return cover }
        if let latest = latestReleaseCoverArtId { return latest }
        return artist.id
    }
    /// Cover of the most recent release (max year) — hero fallback + the featured release (Gate 2).
    private var latestReleaseCoverArtId: String? {
        viewModel.flatMap { latestRelease($0) }?.coverArt
    }

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 200), spacing: LoBitSpacing.l)
    ]

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    private var legacyBody: some View {
        Group {
            if let vm = viewModel {
                if let error = vm.error, vm.artist == nil {
                    EmptyStateView(
                        systemImage: "exclamationmark.triangle",
                        title: "Unable to Load Artist",
                        subtitle: LocalizedStringKey(error.displayMessage),
                        action: error.retryAction { Task { await vm.load() } }
                    )
                } else {
                    let albums = vm.artist?.album ?? []
                    if albums.isEmpty {
                        if vm.isOffline || !isOnline {
                            EmptyStateView(
                                systemImage: "wifi.slash",
                                title: "You're Offline",
                                subtitle: "Nothing from this artist is downloaded. Download albums while online to browse them here."
                            )
                        } else {
                            EmptyStateView(
                                systemImage: "square.stack",
                                title: "No Albums",
                                subtitle: "This artist has no albums in the library."
                            )
                        }
                    } else {
                        ScrollView {
                            artistHero(vm: vm)
                            VStack(alignment: .leading, spacing: LoBitSpacing.xl) {
                                // Hidden offline: downloads carry no release year, so "Latest" would be
                                // an arbitrary pick.
                                if !vm.isOffline, let featured = latestRelease(vm) {
                                    featuredReleaseSection(featured)
                                }
                                if vm.isLoadingTopSongs {
                                    topSongsSkeleton
                                } else if !vm.topSongs.isEmpty {
                                    topSongsSection(vm: vm)
                                }
                                // Both forms of the liked tracks occupy the SAME slot: few of them list
                                // inline, enough of them collapse into the best-of card. Crossing the
                                // threshold swaps the content in place instead of moving the discography.
                                let liked = likedSongs(vm)
                                if vm.isLoadingLikedSongs {
                                    likedSongsSkeleton
                                } else if liked.count >= ArtistBestOf.minimumSongs {
                                    bestOfSection(liked)
                                } else if !liked.isEmpty {
                                    likedSongsSection(liked)
                                }
                                albumsSection(albums)
                                if vm.isLoadingSimilarArtists || !vm.similarArtists.isEmpty {
                                    similarArtistsSection(vm: vm)
                                }
                            }
                            .padding(.vertical, LoBitSpacing.l)
                            .frame(maxWidth: .infinity)
                            .background(bodyColor)
                            // Force the themed scheme so the shared cells contrast the tinted body.
                            .environment(\.colorScheme, theme.isThemed ? (theme.isLight ? .light : .dark) : colorScheme)
                        }
                        .ignoresSafeArea(.container, edges: .top)
                        .loBitHideTopScrollEdgeEffect()
                        .miniPlayerBottomMargin()
                        .background(bodyColor.ignoresSafeArea())
                        .refreshable {
                            await vm.load()
                            await vm.loadLikedSongs()
                        }
                        .task(id: heroCoverArtId) {
                            let cached = colorExtractor.bottomStripColor(for: heroCoverArtId, image: nil)
                            if cached != .clear {
                                dominantColor = cached
                            } else {
                                await loadDominantColor(coverArtId: heroCoverArtId)
                            }
                        }
                    }
                }
            } else {
                skeletonGrid
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        #if os(iOS)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(theme.isThemed ? (theme.isLight ? .light : .dark) : nil, for: .navigationBar)
        #endif
        // Keyed on connectivity so going offline (or coming back) re-resolves the artist against the
        // right source, as the album and playlist screens already do.
        .task(id: container?.serverState.isOnline) {
            guard let c = container else { return }
            if viewModel == nil {
                viewModel = ArtistDetailViewModel(
                    artistId: artist.id,
                    artistName: artist.name,
                    libraryService: c.libraryService,
                    downloadService: c.downloadService,
                    recommendationService: c.recommendationService,
                    imageResolver: c.externalArtistImageResolver,
                    serverState: c.serverState
                )
            }
            await viewModel?.load()
            await viewModel?.loadTopSongs()
            await viewModel?.loadLikedSongs()
            await viewModel?.loadSimilarArtists()
            await viewModel?.loadArtistInfo()
        }
        .loBitFullScreenCover(isPresented: $isCoverExpanded) {
            ExpandedCoverOverlay(
                coverArtId: heroCoverArtId,
                title: artist.name,
                backgroundColor: bodyColor,
                contentColor: headerTextColor,
                initialImage: nil,
                onClose: { isCoverExpanded = false }
            )
            .loBitZoomTransition(sourceID: coverZoomID, in: coverZoom)
        }
        .sheet(item: $selectedOutOfLibraryArtist) { rec in
            OutOfLibraryArtistSheet(
                artist: rec,
                imageURL: viewModel?.outOfLibraryArtistImages[rec.id] ?? nil,
                providers: container?.externalProvidersStore.load() ?? []
            )
        }
    }

    // MARK: - Hero

    /// Immersive artist hero: a FIXED-height artist photo (server cover, else latest-release cover) with the
    /// name + Play(=shuffle) + Favorite floating over its lower part. Unlike `ImmersiveCoverHero`, the cover
    /// height is decoupled from the hero height — expanding the bio grows the hero DOWNWARD (pushing the page
    /// down) while the photo stays exactly the same size.
    private func artistHero(vm: ArtistDetailViewModel) -> some View {
        let albums = vm.artist?.album ?? []
        let count = albums.count
        return ZStack(alignment: .top) {
            // Fixed cover pinned to the top; it never resizes when the content below grows.
            GeometryReader { geo in
                // Stretchy header: grow the cover UPWARD on over-scroll instead of revealing the page color.
                let stretch = max(0, geo.frame(in: .global).minY)
                PlaylistThemedBackground(
                    coverArtId: heroCoverArtId,
                    coverImage: nil,
                    theme: theme,
                    heroHeight: heroCoverHeight
                )
                .frame(width: geo.size.width, height: heroCoverHeight + stretch)
                .offset(y: -stretch)
            }
            .frame(height: heroCoverHeight)
            .loBitMatchedTransitionSource(id: coverZoomID, in: coverZoom)
            // The hero content sits above this in the ZStack and keeps its own taps; what is left
            // is the photo itself.
            .contentShape(Rectangle())
            .onTapGesture { expandCover() }

            // Content offset so its collapsed form bottom-aligns to the cover's foot. Expanding reveals the
            // extra lines DOWNWARD from this fixed top (the name doesn't move); the ZStack (no fixed height)
            // grows to fit, pushing the page down while the cover stays put.
            VStack(spacing: 0) {
                Color.clear.frame(height: heroContentTopInset)
                heroContent(vm: vm, count: count, albums: albums)
                    .padding(.horizontal, LoBitSpacing.l)
                    .padding(.bottom, LoBitSpacing.l)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        // Only track the collapsed baseline (drives the top inset). While expanded the
                        // baseline is frozen, so the name/top of the bio never move.
                        if !bioExpanded { heroCollapsedContentHeight = height }
                    }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The floating name / album count / biography / transport block that sits over the cover's lower part.
    private func heroContent(vm: ArtistDetailViewModel, count: Int, albums: [AlbumID3]) -> some View {
        VStack(spacing: LoBitSpacing.s) {
            Text(artist.name)
                .font(.system(.title, design: .rounded, weight: .semibold))
                .foregroundStyle(headerTextColor)
                .multilineTextAlignment(.center)
            Text("\(count) albums")
                .font(.loBitCaption)
                .foregroundStyle(headerSecondaryColor)
                .padding(.bottom, LoBitSpacing.xs)

            // Biography sits between the name and the Play disc, over the cover — a 3-line skeleton while
            // it loads, then the justified bio fades in (or the area collapses if there is none).
            if vm.isLoadingArtistInfo {
                ArtistBioSkeleton(centered: true)
                    .frame(maxWidth: 440)
                    .padding(.bottom, LoBitSpacing.xs)
                    .transition(.opacity)
            } else if let bio = vm.biography {
                ArtistBioView(
                    bio: bio,
                    lastFmURL: vm.lastFmURL,
                    textColor: headerSecondaryColor,
                    linkColor: headerTextColor,
                    centered: true,
                    onExpandedChange: { bioExpanded = $0 }
                )
                .frame(maxWidth: 440)
                .padding(.bottom, LoBitSpacing.xs)
                .transition(.opacity)
            }

            HStack(spacing: LoBitSpacing.l) {
                // Instant Mix — mirrors the favorite button on the right so the Play disc stays centred.
                // Shows a spinner while generating so a slow mix can't be spam-tapped.
                Button {
                    guard !isGeneratingMix else { return }
                    Task {
                        isGeneratingMix = true
                        await runInstantMix(from: .artist(id: artist.id), using: container)
                        isGeneratingMix = false
                    }
                } label: {
                    Group {
                        if isGeneratingMix {
                            ProgressView().controlSize(.small).tint(headerTextColor)
                        } else {
                            Image(systemName: instantMixSymbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(headerTextColor)
                        }
                    }
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!isOnline || albums.isEmpty || isGeneratingMix)

                // Big white round Play (= shuffle) — just the play glyph.
                Button {
                    Task { await playAll() }
                } label: {
                    Circle()
                        .fill(.white)
                        .frame(width: 66, height: 66)
                        .overlay {
                            // The play glyph is KNOCKED OUT of the white disc (transparent — the hero shows
                            // through it), centred.
                            Image(systemName: "play.fill")
                                .font(.system(size: 26, weight: .bold))
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                }
                .buttonStyle(.plain)
                .disabled(vm.isPlayLoading || albums.isEmpty)

                // Smaller favorite star.
                Button {
                    HapticFeedback.light.trigger()
                    Task {
                        if isArtistFavorite {
                            try? await container?.favoritesService.unstar(itemType: .artist, itemId: artist.id)
                        } else {
                            try? await container?.favoritesService.star(itemType: .artist, itemId: artist.id)
                        }
                    }
                } label: {
                    Image(systemName: isArtistFavorite ? "star.fill" : "star")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isArtistFavorite ? .white : headerTextColor)
                        .frame(width: 42, height: 42)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!isOnline)
            }
        }
        // Cross-fade the skeleton into the bio (and grow the hero) smoothly when it resolves.
        .animation(.easeInOut(duration: 0.35), value: vm.isLoadingArtistInfo)
    }

    private func loadDominantColor(coverArtId: String) async {
        guard let image = await container?.artworkImageCache.load(coverArtId: coverArtId) else { return }
        let color = colorExtractor.bottomStripColor(for: coverArtId, image: image)
        withAnimation(.easeIn(duration: 0.2)) {
            dominantColor = color
        }
    }

    // MARK: - Body sections (Gate 2)

    /// The most recent release (max year) — featured + the hero fallback cover.
    private func latestRelease(_ vm: ArtistDetailViewModel) -> AlbumID3? {
        (vm.artist?.album ?? []).max(by: { ($0.year ?? 0) < ($1.year ?? 0) })
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.loBitSectionTitle)
            .foregroundStyle(headerTextColor)
            .padding(.horizontal, LoBitSpacing.l)
    }

    /// Featured (latest) release — a prominent card, Apple-Music style.
    private func featuredReleaseSection(_ album: AlbumID3) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            sectionHeader("Latest Release")
            NavigationLink(value: HomeDestination.album(album)) {
                HStack(spacing: LoBitSpacing.m) {
                    CoverArtView(id: album.coverArt ?? album.id, size: 200)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        if let year = album.year {
                            Text(verbatim: "\(year)")
                                .font(.loBitCaption)
                                .foregroundStyle(headerSecondaryColor)
                        }
                        Text(album.name)
                            .font(.loBitCellTitle)
                            .foregroundStyle(headerTextColor)
                            .lineLimit(2)
                        Text("\(album.songCount) songs")
                            .font(.loBitCaption)
                            .foregroundStyle(headerSecondaryColor)
                    }
                    Spacer(minLength: 0)
                }
                .padding(LoBitSpacing.m)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: LoBitCornerRadius.large, style: .continuous))
                // Make the WHOLE card (incl. the Spacer / background) tappable — a styled label in a plain
                // NavigationLink otherwise only registers taps on the opaque content (cover/text), not the gaps.
                .contentShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.large, style: .continuous))
                .padding(.horizontal, LoBitSpacing.l)
            }
            .buttonStyle(.plain)
            .lazyCollectionContextMenu(
                itemType: .album,
                itemId: album.id,
                displayName: album.name,
                displaySubtitle: album.artist ?? "",
                coverArtId: album.coverArt ?? album.id,
                favoriteType: .album,
                songLoader: { await albumTracks(album) }
            )
        }
    }

    /// Top (most-played) songs ranking.
    private func topSongsSection(vm: ArtistDetailViewModel) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            sectionHeader("Top Songs")
            VStack(spacing: 0) {
                ForEach(Array(vm.topSongs.prefix(5).enumerated()), id: \.element.id) { index, song in
                    Button {
                        Task { try? await container?.playerService.play(tracks: vm.topSongs, startIndex: index) }
                    } label: {
                        SongRow(
                            song: song,
                            index: index + 1,
                            showCoverArt: true,
                            showArtist: false,
                            titleColor: headerTextColor,
                            secondaryColor: headerSecondaryColor
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LoBitSpacing.l)
        }
    }

    private var topSongsSkeleton: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            sectionHeader("Top Songs")
            VStack(spacing: LoBitSpacing.m) {
                ForEach(0..<5, id: \.self) { _ in
                    HStack(spacing: LoBitSpacing.m) {
                        SkeletonBlock(width: 44, height: 44, cornerRadius: LoBitCornerRadius.standard)
                        VStack(alignment: .leading, spacing: 6) {
                            SkeletonBlock(width: 180, height: 13, cornerRadius: 4)
                            SkeletonBlock(width: 120, height: 11, cornerRadius: 4)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, LoBitSpacing.l)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Liked songs

    /// The artist's starred tracks, gathered from every album. `vm.likedSongs` is the server snapshot taken
    /// when the screen loaded; `filteredByLocalStars` keeps it honest as stars change under it.
    private func likedSongs(_ vm: ArtistDetailViewModel) -> [DisplayableSong] {
        ArtistBestOf.filteredByLocalStars(vm.likedSongs, starredSongIds: Set(songFavorites.map(\.itemId)))
    }

    private var coverZoomID: String { "expanded-cover-\(heroCoverArtId)" }

    private func expandCover() {
        HapticFeedback.light.trigger()
        isCoverExpanded = true
    }

    /// The "The best of <artist>" card, shown under the discography once the artist has enough liked tracks
    /// to make a playlist worth opening. Below that threshold `likedSongsSection` lists them inline instead.
    private func bestOfSection(_ songs: [DisplayableSong]) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            sectionHeader("Made For You")
            NavigationLink(value: HomeDestination.artistBestOf(
                artistId: artist.id,
                artistName: artist.name,
                coverArtId: viewModel?.artist?.coverArt ?? artist.coverArt
            )) {
                HStack(spacing: LoBitSpacing.m) {
                    CoverArtView(id: heroCoverArtId, size: 200)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Playlist")
                            .font(.loBitCaption)
                            .foregroundStyle(headerSecondaryColor)
                        Text("The best of \(artist.name)")
                            .font(.loBitCellTitle)
                            .foregroundStyle(headerTextColor)
                            .lineLimit(2)
                        Text("\(songs.count) songs")
                            .font(.loBitCaption)
                            .foregroundStyle(headerSecondaryColor)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.loBitCaption)
                        .foregroundStyle(headerSecondaryColor)
                }
                .padding(LoBitSpacing.m)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: LoBitCornerRadius.large, style: .continuous))
                // Make the WHOLE card tappable, gaps included (see featuredReleaseSection).
                .contentShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.large, style: .continuous))
                .padding(.horizontal, LoBitSpacing.l)
            }
            .buttonStyle(.plain)
        }
    }

    /// The handful of liked tracks an artist has before they earn a best-of playlist.
    private func likedSongsSection(_ songs: [DisplayableSong]) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack(spacing: LoBitSpacing.m) {
                sectionHeader("Liked Songs")
                Spacer()
                Button {
                    Task { try? await container?.playerService.playShuffled(tracks: songs) }
                } label: {
                    Image(systemName: "shuffle")
                        .font(.loBitSectionTitle)
                        .foregroundStyle(headerTextColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shuffle liked songs")
                .padding(.trailing, LoBitSpacing.l)
            }
            VStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        Task { try? await container?.playerService.play(tracks: songs, startIndex: index) }
                    } label: {
                        SongRow(
                            song: song,
                            index: index + 1,
                            showCoverArt: true,
                            showArtist: false,
                            isFavorite: true,
                            titleColor: headerTextColor,
                            secondaryColor: headerSecondaryColor
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LoBitSpacing.l)
        }
    }

    private var likedSongsSkeleton: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            sectionHeader("Liked Songs")
            VStack(spacing: LoBitSpacing.m) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: LoBitSpacing.m) {
                        SkeletonBlock(width: 44, height: 44, cornerRadius: LoBitCornerRadius.standard)
                        VStack(alignment: .leading, spacing: 6) {
                            SkeletonBlock(width: 180, height: 13, cornerRadius: 4)
                            SkeletonBlock(width: 120, height: 11, cornerRadius: 4)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, LoBitSpacing.l)
        }
        .allowsHitTesting(false)
    }

    /// Two fixed rows for the album grid — it scrolls horizontally (2×N), ordered by the sort preference.
    private var albumGridRows: [GridItem] {
        [GridItem(.fixed(196), spacing: LoBitSpacing.m),
         GridItem(.fixed(196), spacing: LoBitSpacing.m)]
    }

    /// Albums — sorted by the shared preference, shown either as a 2-row horizontal scroll or a vertical
    /// grid (toggle in the header); a sort menu and layout toggle sit beside the title.
    private func albumsSection(_ albums: [AlbumID3]) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack(spacing: LoBitSpacing.m) {
                sectionHeader("Albums")
                Spacer()
                AlbumSortMenu(sort: $albumSort, iconOnly: true)
                    .font(.loBitSectionTitle)
                    .foregroundStyle(headerTextColor)
                Button {
                    artistAlbumsGrid.toggle()
                } label: {
                    Image(systemName: artistAlbumsGrid ? "rectangle.grid.1x2" : "square.grid.2x2")
                        .font(.loBitSectionTitle)
                        .foregroundStyle(headerTextColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(artistAlbumsGrid ? "Horizontal view" : "Grid view")
                .padding(.trailing, LoBitSpacing.l)
            }
            if artistAlbumsGrid {
                LazyVGrid(columns: columns, spacing: LoBitSpacing.l) {
                    ForEach(albumSort.sorted(albums)) { album in albumCell(album, grid: true) }
                }
                .padding(.horizontal, LoBitSpacing.l)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: albumGridRows, alignment: .top, spacing: LoBitSpacing.m) {
                        ForEach(albumSort.sorted(albums)) { album in albumCell(album, grid: false) }
                    }
                    .padding(.horizontal, LoBitSpacing.l)
                }
            }
        }
    }

    /// An album cover cell, sized to fill its grid column (`grid: true`) or fixed 160pt wide for the
    /// horizontal row layout. Shared by both discography layouts.
    @ViewBuilder
    private func albumCell(_ album: AlbumID3, grid: Bool) -> some View {
        NavigationLink(value: HomeDestination.album(album)) {
            VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                Group {
                    if grid {
                        CoverArtView(id: album.coverArt ?? album.id, size: 320)
                            .aspectRatio(1, contentMode: .fit)
                    } else {
                        CoverArtView(id: album.coverArt ?? album.id, size: 320)
                            .frame(width: 160, height: 160)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.large, style: .continuous))
                Text(album.name)
                    .font(.loBitCellTitle)
                    .foregroundStyle(headerTextColor)
                    .lineLimit(1)
                if let year = album.year {
                    Text(verbatim: "\(year)")
                        .font(.loBitCaption)
                        .foregroundStyle(headerSecondaryColor)
                }
            }
            .frame(width: grid ? nil : 160, alignment: .leading)
            .frame(maxWidth: grid ? .infinity : nil, alignment: .leading)
            .task(id: album.id) {
                await artworkImageCache.load(coverArtId: album.coverArt ?? album.id)
            }
        }
        .buttonStyle(.plain)
        .lazyCollectionContextMenu(
            itemType: .album,
            itemId: album.id,
            displayName: album.name,
            displaySubtitle: album.artist ?? "",
            coverArtId: album.coverArt ?? album.id,
            favoriteType: .album,
            songLoader: { await albumTracks(album) }
        )
    }

    /// Loads an album's tracks on demand for the context-menu play actions (online album fetch).
    private func albumTracks(_ album: AlbumID3) async -> [DisplayableSong] {
        guard let detail = try? await container?.libraryService.album(id: album.id) else { return [] }
        return detail.song?.map { DisplayableSong(from: $0) } ?? []
    }

    private func playAll() async {
        guard let c = container else { return }
        viewModel?.isPlayLoading = true
        defer { viewModel?.isPlayLoading = false }
        // Offline the catalogue fetch can't run — shuffle what's on disk instead.
        if let offline = viewModel?.offlineTracks, viewModel?.isOffline == true, !offline.isEmpty {
            try? await c.playerService.playShuffled(tracks: offline)
            return
        }
        do {
            let tracks = try await c.libraryService.fetchAllTracks(forArtistID: artist.id)
            try await c.playerService.playShuffled(tracks: tracks)
        } catch LoBitError.artistTracksUnavailable {
            c.toastService.showError("Unable to load artist tracks. Please check your connection and try again.")
        } catch {
            c.toastService.showError("Playback failed. Please try again.")
        }
    }

    private var skeletonGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: LoBitSpacing.l) {
                ForEach(0..<6, id: \.self) { _ in SkeletonAlbumCard() }
            }
            .padding(LoBitSpacing.l)
        }
    }

    // MARK: - Similar Artists Section

    @ViewBuilder
    private func similarArtistsSection(vm: ArtistDetailViewModel) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            Text("Similar Artists")
                .font(.loBitSectionTitle)
                .padding(.horizontal, LoBitSpacing.m)

            if vm.isLoadingSimilarArtists {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LoBitSpacing.m) {
                        ForEach(0..<8, id: \.self) { _ in
                            VStack(spacing: LoBitSpacing.xs) {
                                SkeletonBlock(width: 64, height: 64, cornerRadius: 32)
                                SkeletonBlock(width: 72, height: 10)
                            }
                            .frame(width: 80)
                        }
                    }
                    .padding(.horizontal, LoBitSpacing.m)
                }
                .allowsHitTesting(false)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LoBitSpacing.m) {
                        ForEach(vm.similarArtists) { rec in
                            Group {
                                if rec.inLibrary {
                                    NavigationLink(value: HomeDestination.artist(ArtistID3(id: rec.id, name: rec.name))) {
                                        SimilarArtistCell(
                                            recommendation: rec,
                                            externalImageURL: vm.outOfLibraryArtistImages[rec.id] ?? nil,
                                            onOutOfLibraryTap: { selectedOutOfLibraryArtist = rec }
                                        )
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    SimilarArtistCell(
                                        recommendation: rec,
                                        externalImageURL: vm.outOfLibraryArtistImages[rec.id] ?? nil,
                                        onOutOfLibraryTap: { selectedOutOfLibraryArtist = rec }
                                    )
                                }
                            }
                            .frame(width: 80)
                        }
                    }
                    .padding(.horizontal, LoBitSpacing.m)
                }
            }
        }
    }

}

// MARK: - Artist biography

/// The server biography, clamped to a few lines with a "Show more" toggle. Its own
/// view so the expand state never re-renders the whole artist screen. Shared by the
/// iOS and macOS artist screens.
struct ArtistBioView: View {
    let bio: String
    let lastFmURL: URL?
    /// Body text colour. Defaults to `.secondary` (over the solid body); the hero passes a
    /// themed colour so the bio reads over the cover.
    var textColor: Color = .secondary
    /// Colour of the "Show more" / Last.fm controls.
    var linkColor: Color = .secondary
    /// When true the bio centres itself (hero placement over the cover) instead of left-aligning.
    var centered: Bool = false
    /// Notifies the parent when the expand state flips (the hero uses it to grow downward, not upward).
    var onExpandedChange: (Bool) -> Void = { _ in }

    @State private var expanded = false
    @Environment(\.openURL) private var openURL

    /// Only offer the toggle when there is enough text to overflow three lines.
    private var isLong: Bool { bio.count > 140 }

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: LoBitSpacing.s) {
            JustifiedText(text: bio, lineLimit: expanded ? 0 : 3, color: textColor)

            HStack(spacing: LoBitSpacing.m) {
                if isLong {
                    Button(expanded ? "Show less" : "Show more") {
                        let willExpand = !expanded
                        // Freeze the collapsed baseline BEFORE the layout grows, so the top inset stays put.
                        onExpandedChange(willExpand)
                        withAnimation(.easeInOut(duration: 0.3)) { expanded = willExpand }
                    }
                    .font(.loBitCaption.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(linkColor)
                }

                if !centered { Spacer() }

                if let lastFmURL {
                    Button { openURL(lastFmURL) } label: {
                        Label("Last.fm", systemImage: "arrow.up.right")
                            .font(.loBitCaption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(linkColor)
                }
            }
        }
    }
}

/// A 4-line placeholder shown while the bio loads (≈ three clamped lines plus the Show-more row), so the
/// area reserves height and the bio fades in (resizing if shorter) instead of popping — mirroring the
/// similar-artists skeleton.
struct ArtistBioSkeleton: View {
    var centered: Bool = false
    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: LoBitSpacing.s) {
            SkeletonBlock(height: 13)
            SkeletonBlock(height: 13)
            SkeletonBlock(height: 13)
            SkeletonBlock(width: 200, height: 13)
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

// MARK: - Out-of-library artist sheet

struct OutOfLibraryArtistSheet: View {
    let artist: SimilarArtistRecommendation
    let imageURL: URL?
    let providers: [ExternalReleaseProvider]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: LoBitSpacing.l) {
                    ExternalCoverView(url: imageURL) {
                        ArtistPlaceholderView(name: artist.name, size: 120)
                    }
                    .frame(width: 120, height: 120)
                    .clipShape(Circle())
                    .padding(.top, LoBitSpacing.l)

                    VStack(spacing: LoBitSpacing.xs) {
                        Text(artist.name)
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)

                        Text("Not in your library")
                            .font(.loBitCaption)
                            .foregroundStyle(.secondary)
                    }

                    externalLinksSection
                }
                .padding(LoBitSpacing.l)
            }
            .navigationTitle(artist.name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .enableSwipeBack()
        }
    }

    @ViewBuilder
    private var externalLinksSection: some View {
        VStack(spacing: LoBitSpacing.s) {
            if !providers.isEmpty {
                ForEach(providers) { provider in
                    if let url = provider.buildURL(artistName: artist.name, albumTitle: "") {
                        externalLinkButton(title: "View on \(provider.name)", url: url, secondary: false)
                    }
                }
            }

            if let mbid = artist.mbid {
                if let lbURL = URL(string: "https://listenbrainz.org/artist/\(mbid)/") {
                    externalLinkButton(
                        title: "View on ListenBrainz",
                        url: lbURL,
                        secondary: !providers.isEmpty
                    )
                }
                if let mbURL = URL(string: "https://musicbrainz.org/artist/\(mbid)") {
                    externalLinkButton(
                        title: "View on MusicBrainz",
                        url: mbURL,
                        secondary: !providers.isEmpty
                    )
                }
            }
        }
        .padding(.horizontal, LoBitSpacing.l)
    }

    private func externalLinkButton(title: LocalizedStringKey, url: URL, secondary: Bool) -> some View {
        Button {
            ExternalLinkOpener.open(url)
        } label: {
            HStack {
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
            }
            .font(.loBitCellTitle)
            .padding(LoBitSpacing.m)
            .frame(maxWidth: .infinity)
            .background(secondary
                ? Color.secondary.opacity(0.08)
                : Color.loBitAccent.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
            .foregroundStyle(secondary ? Color.secondary : Color.loBitAccent)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pixel skin (iOS)

#if os(iOS)
extension ArtistDetailView {
    var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)

        return Group {
            if let vm = viewModel {
                if let error = vm.error, vm.artist == nil {
                    PixelArtistDetailEmptyState(
                        icon: .info,
                        title: "Unable to Load Artist",
                        subtitle: LocalizedStringKey(error.displayMessage),
                        action: error.retryAction { Task { await vm.load() } }
                    )
                } else {
                    let albums = vm.artist?.album ?? []
                    if albums.isEmpty {
                        if vm.isOffline || !isOnline {
                            PixelArtistDetailEmptyState(
                                icon: .radioOff,
                                title: "You're Offline",
                                subtitle: "Nothing from this artist is downloaded. Download albums while online to browse them here."
                            )
                        } else {
                            PixelArtistDetailEmptyState(
                                icon: .album,
                                title: "No Albums",
                                subtitle: "This artist has no albums in the library."
                            )
                        }
                    } else {
                        pixelScrollContent(vm: vm, albums: albums)
                    }
                }
            } else {
                pixelSkeletonGrid
            }
        }
        .pixelScreenBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .pixelBackButton()
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .tint(text)
        // Keyed on connectivity so going offline (or coming back) re-resolves the artist against the
        // right source, as the album and playlist screens already do.
        .task(id: container?.serverState.isOnline) {
            guard let c = container else { return }
            if viewModel == nil {
                viewModel = ArtistDetailViewModel(
                    artistId: artist.id,
                    artistName: artist.name,
                    libraryService: c.libraryService,
                    downloadService: c.downloadService,
                    recommendationService: c.recommendationService,
                    imageResolver: c.externalArtistImageResolver,
                    serverState: c.serverState
                )
            }
            await viewModel?.load()
            await viewModel?.loadTopSongs()
            await viewModel?.loadLikedSongs()
            await viewModel?.loadSimilarArtists()
            await viewModel?.loadArtistInfo()
        }
        .loBitFullScreenCover(isPresented: $isCoverExpanded) {
            ExpandedCoverOverlay(
                coverArtId: heroCoverArtId,
                title: artist.name,
                backgroundColor: Color(pixelHex: palette.bg),
                contentColor: text,
                initialImage: nil,
                onClose: { isCoverExpanded = false }
            )
            .loBitZoomTransition(sourceID: coverZoomID, in: coverZoom)
        }
        .sheet(item: $selectedOutOfLibraryArtist) { rec in
            PixelArtistDetailOutOfLibrarySheet(
                artist: rec,
                imageURL: viewModel?.outOfLibraryArtistImages[rec.id] ?? nil,
                providers: container?.externalProvidersStore.load() ?? []
            )
        }
        .pixelMenu(
            isPresented: $showAlbumSortMenu,
            anchor: .frame(albumSortMenuAnchor, edge: .trailing)
        ) {
            PixelAlbumSortMenuPanel(sort: $albumSort, isPresented: $showAlbumSortMenu)
        }
    }

    private func pixelScrollContent(vm: ArtistDetailViewModel, albums: [AlbumID3]) -> some View {
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pixelHero(vm: vm, albums: albums)

                VStack(alignment: .leading, spacing: 0) {
                    // Hidden offline: downloads carry no release year, so "Latest" would be
                    // an arbitrary pick.
                    if !vm.isOffline, let featured = latestRelease(vm) {
                        pixelFeaturedReleaseSection(featured)
                    }
                    if vm.isLoadingTopSongs {
                        pixelTopSongsSkeleton
                    } else if !vm.topSongs.isEmpty {
                        pixelTopSongsSection(vm: vm)
                    }
                    // Both forms of the liked tracks occupy the SAME slot: few of them list
                    // inline, enough of them collapse into the best-of card. Crossing the
                    // threshold swaps the content in place instead of moving the discography.
                    let liked = likedSongs(vm)
                    if vm.isLoadingLikedSongs {
                        pixelLikedSongsSkeleton
                    } else if liked.count >= ArtistBestOf.minimumSongs {
                        pixelBestOfSection(liked)
                    } else if !liked.isEmpty {
                        pixelLikedSongsSection(liked)
                    }
                    pixelAlbumsSection(albums)
                    if vm.isLoadingSimilarArtists || !vm.similarArtists.isEmpty {
                        pixelSimilarArtistsSection(vm: vm)
                    }
                }
                .padding(.horizontal, LoBitSpacing.l)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ignoresSafeArea(.container, edges: .top)
        .loBitHideTopScrollEdgeEffect()
        .miniPlayerBottomMargin()
        .refreshable {
            await vm.load()
            await vm.loadLikedSongs()
        }
    }

    // MARK: Pixel hero

    /// Pixel hero (prototype `.hero`): square pixelated artist art, shade gradient, name, album
    /// count, biography, and the Instant Mix / Play / Favorite actions. The art keeps its size
    /// when the biography expands: the hero grows downward while the content top stays put.
    private func pixelHero(vm: ArtistDetailViewModel, albums: [AlbumID3]) -> some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: palette.bg)
        let measuredWidth = pixelHeroWidth > 0 ? pixelHeroWidth : 390
        let coverSide = min(measuredWidth, 460)
        let topInset = max(88, coverSide - pixelHeroCollapsedContentHeight)

        return ZStack(alignment: .top) {
            Button {
                expandCover()
            } label: {
                PixelCoverArt(coverArtId: heroCoverArtId, tier: .grid)
                    .frame(width: coverSide, height: coverSide)
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: background.opacity(0.20), location: 0.00),
                                .init(color: background.opacity(0.38), location: 0.30),
                                .init(color: background.opacity(0.85), location: 0.58),
                                .init(color: background.opacity(0.96), location: 0.80),
                                .init(color: background, location: 1.00)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .allowsHitTesting(false)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Artist photo")
            .loBitMatchedTransitionSource(id: coverZoomID, in: coverZoom)

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: topInset)
                    .allowsHitTesting(false)

                pixelHeroContent(vm: vm, albums: albums)
                    .padding(.horizontal, LoBitSpacing.l)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        // Only track the collapsed baseline (drives the top inset). While expanded
                        // the baseline is frozen, so the name/top of the bio never move.
                        if !bioExpanded, height > 0 {
                            pixelHeroCollapsedContentHeight = height
                        }
                    }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
        .background(background)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if newWidth > 0, abs(newWidth - pixelHeroWidth) > 0.5 {
                pixelHeroWidth = newWidth
            }
        }
    }

    private func pixelHeroContent(vm: ArtistDetailViewModel, albums: [AlbumID3]) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(spacing: 0) {
            Text(artist.name)
                .pixelFont(.title)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .shadow(color: Color.black.opacity(0.5), radius: 0, x: 0, y: 2)

            Text("\(albums.count) albums")
                .pixelFont(.label)
                .foregroundStyle(dim)
                .shadow(color: Color.black.opacity(0.55), radius: 0, x: 1, y: 1)
                .padding(.top, 2)

            // Biography sits between the name and the Play disc, over the cover — a skeleton
            // while it loads, then the bio fades in (or the area collapses if there is none).
            if vm.isLoadingArtistInfo {
                PixelArtistDetailBioSkeleton()
                    .frame(maxWidth: 340)
                    .padding(.top, 6)
                    .padding(.bottom, 2)
                    .transition(.opacity)
            } else if let bio = vm.biography {
                PixelArtistDetailBioView(
                    bio: bio,
                    lastFmURL: vm.lastFmURL,
                    onExpandedChange: { bioExpanded = $0 }
                )
                .frame(maxWidth: 340)
                .padding(.top, 6)
                .padding(.bottom, 2)
                .transition(.opacity)
            }

            HStack(spacing: 18) {
                pixelMixButton(albums: albums, text: text)
                pixelPlayButton(vm: vm, albums: albums)
                pixelFavoriteButton(text: text, accent2: accent2)
            }
            .padding(.top, 10)
        }
        // Cross-fade the skeleton into the bio (and grow the hero) smoothly when it resolves.
        .animation(.easeInOut(duration: 0.35), value: vm.isLoadingArtistInfo)
    }

    private func pixelMixButton(albums: [AlbumID3], text: Color) -> some View {
        return Button {
            guard !isGeneratingMix else { return }
            Task {
                isGeneratingMix = true
                await runInstantMix(from: .artist(id: artist.id), using: container)
                isGeneratingMix = false
            }
        } label: {
            Group {
                if isGeneratingMix {
                    ProgressView()
                        .controlSize(.small)
                        .tint(text)
                } else {
                    PixelIcon(.sparkles, size: 32, color: text)
                }
            }
            .frame(width: 46, height: 46)
            .pixelPanel(padding: 0)
        }
        .buttonStyle(.plain)
        .disabled(!isOnline || albums.isEmpty || isGeneratingMix)
        .opacity((!isOnline || albums.isEmpty) ? 0.4 : 1)
        .accessibilityLabel("Instant Mix")
    }

    private func pixelPlayButton(vm: ArtistDetailViewModel, albums: [AlbumID3]) -> some View {
        let background = Color(pixelHex: ThemeStore.shared.palette.bg)

        return Button {
            Task { await playAll() }
        } label: {
            PixelIcon(.play, size: 34, color: background)
        }
        .buttonStyle(PixelArtistDetailHeroPlayButtonStyle())
        .disabled(vm.isPlayLoading || albums.isEmpty)
        .opacity((vm.isPlayLoading || albums.isEmpty) ? 0.4 : 1)
        .accessibilityLabel("Play")
    }

    private func pixelFavoriteButton(text: Color, accent2: Color) -> some View {
        return Button {
            HapticFeedback.light.trigger()
            Task {
                if isArtistFavorite {
                    try? await container?.favoritesService.unstar(itemType: .artist, itemId: artist.id)
                } else {
                    try? await container?.favoritesService.star(itemType: .artist, itemId: artist.id)
                }
            }
        } label: {
            PixelIcon(.star, size: 32, color: isArtistFavorite ? accent2 : text)
                .frame(width: 46, height: 46)
                .pixelPanel(padding: 0)
        }
        .buttonStyle(.plain)
        .disabled(!isOnline)
        .opacity(isOnline ? 1 : 0.4)
        .accessibilityLabel(isArtistFavorite ? "Remove from Favorites" : "Add to Favorites")
    }

    // MARK: Pixel sections

    private func pixelFeaturedReleaseSection(_ album: AlbumID3) -> some View {
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Latest Release")
            NavigationLink(value: HomeDestination.album(album)) {
                PixelArtistDetailStripCard(
                    coverArtId: album.coverArt ?? album.id,
                    kicker: album.year.map { Text(verbatim: "\($0)") },
                    title: Text(album.name),
                    subtitle: Text("\(album.songCount) songs")
                )
            }
            .buttonStyle(.plain)
            .lazyCollectionContextMenu(
                itemType: .album,
                itemId: album.id,
                displayName: album.name,
                displaySubtitle: album.artist ?? "",
                coverArtId: album.coverArt ?? album.id,
                favoriteType: .album,
                songLoader: { await albumTracks(album) }
            )
        }
    }

    private func pixelTopSongsSection(vm: ArtistDetailViewModel) -> some View {
        let songs = Array(vm.topSongs.prefix(5))

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Top Songs")
            VStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        Task { try? await container?.playerService.play(tracks: vm.topSongs, startIndex: index) }
                    } label: {
                        PixelArtistDetailTrackRow(song: song, isFavorite: false)
                    }
                    .buttonStyle(.plain)

                    if index < songs.count - 1 {
                        PixelDivider()
                    }
                }
            }
        }
    }

    private var pixelTopSongsSkeleton: some View {
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Top Songs")
            VStack(spacing: 10) {
                ForEach(0..<5, id: \.self) { _ in
                    HStack(spacing: 10) {
                        PixelArtistDetailSkeletonBlock(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 6) {
                            PixelArtistDetailSkeletonBlock(width: 180, height: 13)
                            PixelArtistDetailSkeletonBlock(width: 120, height: 11)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 4)
        }
        .allowsHitTesting(false)
    }

    private func pixelBestOfSection(_ songs: [DisplayableSong]) -> some View {
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Made For You")
            NavigationLink(value: HomeDestination.artistBestOf(
                artistId: artist.id,
                artistName: artist.name,
                coverArtId: viewModel?.artist?.coverArt ?? artist.coverArt
            )) {
                PixelArtistDetailStripCard(
                    coverArtId: heroCoverArtId,
                    kicker: Text("Playlist"),
                    title: Text("The best of \(artist.name)"),
                    subtitle: Text("\(songs.count) songs"),
                    showsChevron: true
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func pixelLikedSongsSection(_ songs: [DisplayableSong]) -> some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 4) {
                PixelSectionHeader("Liked Songs")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    Task { try? await container?.playerService.playShuffled(tracks: songs) }
                } label: {
                    PixelIcon(.shuffle, size: 24, color: accent)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shuffle liked songs")
            }
            VStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        Task { try? await container?.playerService.play(tracks: songs, startIndex: index) }
                    } label: {
                        PixelArtistDetailTrackRow(song: song, isFavorite: true)
                    }
                    .buttonStyle(.plain)

                    if index < songs.count - 1 {
                        PixelDivider()
                    }
                }
            }
        }
    }

    private var pixelLikedSongsSkeleton: some View {
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Liked Songs")
            VStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 10) {
                        PixelArtistDetailSkeletonBlock(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 6) {
                            PixelArtistDetailSkeletonBlock(width: 180, height: 13)
                            PixelArtistDetailSkeletonBlock(width: 120, height: 11)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 4)
        }
        .allowsHitTesting(false)
    }

    private var pixelAlbumColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 12)]
    }

    private var pixelAlbumHGridRows: [GridItem] {
        [GridItem(.fixed(212), spacing: 12),
         GridItem(.fixed(212), spacing: 12)]
    }

    private func pixelAlbumsSection(_ albums: [AlbumID3]) -> some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 4) {
                PixelSectionHeader("Albums")
                    .frame(maxWidth: .infinity, alignment: .leading)
                PixelArtistDetailAlbumSortMenu(
                    sort: $albumSort,
                    isPresented: $showAlbumSortMenu,
                    anchorFrame: $albumSortMenuAnchor
                )
                Button {
                    artistAlbumsGrid.toggle()
                } label: {
                    PixelIcon(artistAlbumsGrid ? .listView : .gridView, size: 24, color: accent)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(artistAlbumsGrid ? "Horizontal view" : "Grid view")
            }

            if artistAlbumsGrid {
                LazyVGrid(columns: pixelAlbumColumns, spacing: 16) {
                    ForEach(albumSort.sorted(albums)) { album in
                        pixelAlbumCell(album, grid: true)
                    }
                }
                .padding(.bottom, 6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: pixelAlbumHGridRows, alignment: .top, spacing: 12) {
                        ForEach(albumSort.sorted(albums)) { album in
                            pixelAlbumCell(album, grid: false)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func pixelAlbumCell(_ album: AlbumID3, grid: Bool) -> some View {
        NavigationLink(value: HomeDestination.album(album)) {
            PixelArtistDetailAlbumCell(album: album, isGrid: grid)
        }
        .buttonStyle(.plain)
        .lazyCollectionContextMenu(
            itemType: .album,
            itemId: album.id,
            displayName: album.name,
            displaySubtitle: album.artist ?? "",
            coverArtId: album.coverArt ?? album.id,
            favoriteType: .album,
            songLoader: { await albumTracks(album) }
        )
    }

    @ViewBuilder
    private func pixelSimilarArtistsSection(vm: ArtistDetailViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Similar Artists")

            if vm.isLoadingSimilarArtists {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(0..<8, id: \.self) { _ in
                            VStack(spacing: 4) {
                                PixelArtistDetailSkeletonBlock(width: 64, height: 64)
                                    .clipShape(Circle())
                                PixelArtistDetailSkeletonBlock(width: 72, height: 10)
                            }
                            .frame(width: 80)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
                }
                .allowsHitTesting(false)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(vm.similarArtists) { rec in
                            Group {
                                if rec.inLibrary {
                                    NavigationLink(value: HomeDestination.artist(ArtistID3(id: rec.id, name: rec.name))) {
                                        PixelArtistDetailSimilarCell(
                                            recommendation: rec,
                                            externalImageURL: vm.outOfLibraryArtistImages[rec.id] ?? nil,
                                            onOutOfLibraryTap: { selectedOutOfLibraryArtist = rec }
                                        )
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    PixelArtistDetailSimilarCell(
                                        recommendation: rec,
                                        externalImageURL: vm.outOfLibraryArtistImages[rec.id] ?? nil,
                                        onOutOfLibraryTap: { selectedOutOfLibraryArtist = rec }
                                    )
                                }
                            }
                            .frame(width: 80)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
                }
            }
        }
    }

    private var pixelSkeletonGrid: some View {
        return ScrollView {
            LazyVGrid(columns: pixelAlbumColumns, spacing: 16) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 0) {
                        PixelArtistDetailSkeletonBlock(square: true)
                        PixelArtistDetailSkeletonBlock(height: 13)
                            .padding(.top, 8)
                        PixelArtistDetailSkeletonBlock(width: 96, height: 11)
                            .padding(.top, 5)
                            .opacity(0.7)
                    }
                }
            }
            .padding(16)
        }
        .allowsHitTesting(false)
    }
}
#endif
