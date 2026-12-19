// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftSonic
import SwiftUI
#if canImport(UIKit)
import AVKit
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Pixel-art full player (prototype 02, style C) with the pilot Anna.
struct PixelPlayerView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelPlayerNavigation) private var playerNavigation
    @Environment(ArtworkImageCache.self) private var artworkImageCache

    @State private var lyricsViewModel: LyricsViewModel?
    @State private var isLyricsShown = false
    @State private var showQueue = false
    @State private var showAlbumSheet = false
    @State private var songToAddToPlaylist: DisplayableSong?
    @State private var coverImage: CGImage?
    @State private var showMoreMenu = false
    @State private var moreMenuAnchor: CGRect = .zero

    /// Wide windows (iPad portrait/landscape and wide Split View windows) lay the player out as a
    /// centred column. Gating on the available width (not the idiom) keeps iPhones — portrait-only,
    /// at most ~440 pt wide — and narrow Split View windows on the unchanged full-width layout.
    private static let wideLayoutMinimumWidth: CGFloat = 700
    /// Maximum width of the centred player column, so the cover, pilot and controls keep the
    /// phone's proportions on a large screen instead of stretching across the window.
    private static let wideColumnMaximumWidth: CGFloat = 600
    /// Phone content width the media row keeps on wide windows: the cover-first row is then
    /// 247 + 104 (rail) + 10 (gap) = 361 pt with the rail at native 1x, and the pilot-first panel
    /// stays at its 200-pt maximum with the portrait at an exact 2x (190 × 254 pt).
    private static let phoneContentWidth: CGFloat = 361

    var body: some View {
        if let playerState = container?.playerState {
            content(playerState)
        }
    }

    @ViewBuilder
    private func content(_ playerState: PlayerState) -> some View {
        let palette = ThemeStore.shared.palette
        let coverArtId: String = playerState.isLiveStream
            ? (playerState.currentRadio?.coverArt ?? "")
            : (playerState.currentTrack?.coverArtId ?? playerState.currentTrack?.id ?? "")
        let isShowingLyrics = isLyricsShown && lyricsViewModel != nil

        ZStack {
            PixelGridBackground()

            GeometryReader { geometry in
                let isWide = geometry.size.width > Self.wideLayoutMinimumWidth
                let columnWidth = isWide
                    ? min(geometry.size.width, Self.wideColumnMaximumWidth)
                    : geometry.size.width
                let contentWidth = columnWidth - 32
                // On a wide window the media row keeps the phone's content width and is centred in
                // the column (cover-first cover 247 pt, pilot panel 200 pt at 2x, no-pilot cover
                // 256 pt); only the track/timeline/controls rows use the full column width.
                let mediaWidth = isWide ? min(contentWidth, Self.phoneContentWidth) : contentWidth
                // The actions row sits in the bottom safe area like the tab bar does (22 pt above
                // the screen edge on home-indicator phones) instead of above all of it.
                let bottomInset = min(max(geometry.safeAreaInsets.bottom, 0), 34)
                let actionsBottomPadding = max(bottomInset - 12, 16)
                VStack(spacing: 0) {
                    header(playerState)
                        .padding(.horizontal, 16)

                    ScrollView {
                        VStack(spacing: 0) {
                            // The media row keeps the slot's size; in lyrics mode it is hidden
                            // under the in-place pixel lyrics panel, so nothing below shifts.
                            PixelMediaRow(
                                playerState: playerState,
                                coverImage: coverImage,
                                availableWidth: mediaWidth
                            )
                            .frame(maxWidth: .infinity)
                            .opacity(isShowingLyrics ? 0 : 1)
                            .allowsHitTesting(!isShowingLyrics)
                            .accessibilityHidden(isShowingLyrics)
                            .overlay {
                                if isShowingLyrics, let lyricsViewModel {
                                    PixelLyricsView(
                                        viewModel: lyricsViewModel,
                                        playerState: playerState
                                    )
                                }
                            }
                            .padding(.top, 8)

                            // Spare height (the cover-first layout is shorter) is shared evenly by the
                            // gaps of the column, so no single gap grows wide. On a wide window only
                            // the gap above the transport cluster flexes (see below).
                            Spacer(minLength: 14)
                                .frame(maxHeight: 40)

                            PixelTrackBlock(
                                playerState: playerState,
                                container: container,
                                onArtistTap: playerState.currentTrack?.artist == nil ? nil : { goToArtist(playerState) },
                                onAlbumTap: playerState.currentTrack?.albumId == nil ? nil : { goToAlbum(playerState) }
                            )

                            if !playerState.isLiveStream {
                                PixelScrubberSection(
                                    playerState: playerState,
                                    playerService: container?.playerService
                                )
                                .padding(.top, 14)
                            }

                            // On a wide window the slack sits above the transport cluster so the
                            // controls, volume and actions stay grouped at the bottom of the
                            // column. On iPhone the four gaps share the spare height, each capped
                            // at 40 pt, with the rest under the actions row.
                            Spacer(minLength: 14)
                                .frame(maxHeight: isWide ? CGFloat.infinity : 40)

                            PixelPlaybackControls(
                                playerState: playerState,
                                playerService: container?.playerService
                            )

                            Spacer(minLength: 14)
                                .frame(maxHeight: 40)

                            #if canImport(UIKit)
                            HStack(spacing: 10) {
                                PixelIcon(.speaker, size: 24, color: Color(pixelHex: palette.dim))
                                PixelSystemVolumeBar()
                            }
                            #endif

                            Spacer(minLength: 12)
                                .frame(maxHeight: 40)

                            actionsRow(playerState)
                                .padding(.bottom, actionsBottomPadding)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: max(geometry.size.height - 56 + bottomInset, 0), alignment: .top)
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                }
                .frame(width: columnWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .pixelScanlines()
        .environment(\.colorScheme, .dark)
        .task(id: coverArtId) {
            await loadCover(coverArtId)
        }
        .task(id: playerState.currentTrack?.id) {
            await reloadLyrics(for: playerState)
        }
        .sheet(isPresented: $showQueue) {
            PixelQueueView()
                .presentationDetents([.large])
        }
        #if os(macOS)
        .sheet(isPresented: $showAlbumSheet) {
            if let track = playerState.currentTrack,
               let albumId = track.albumId,
               let albumName = track.albumName {
                AlbumDetailMacOS(albumId: albumId, albumName: albumName, coverArtId: track.coverArtId)
            }
        }
        #endif
        .sheet(item: $songToAddToPlaylist) { song in
            AddToPlaylistSheet(song: song)
                .environment(artworkImageCache)
        }
        .pixelMenu(isPresented: $showMoreMenu, anchor: .frame(moreMenuAnchor, edge: .trailing)) {
            #if os(iOS)
            pixelMoreMenuPanel(playerState)
            #else
            EmptyView()
            #endif
        }
    }

    // MARK: - Header

    private func header(_ playerState: PlayerState) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        return HStack(spacing: 0) {
            Button {
                dismiss()
            } label: {
                PixelIcon(.chevronDown, size: 32, color: text)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")

            VStack(spacing: 2) {
                Text("Now Playing")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .textCase(.uppercase)
                HStack(spacing: 6) {
                    MechaBadge(size: 24)
                    Text(verbatim: "UNIT LB-01")
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                }
            }
            .frame(maxWidth: .infinity)

            #if os(iOS)
            Button {
                showMoreMenu.toggle()
            } label: {
                PixelIcon(.more, size: 32, color: text)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More options")
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                moreMenuAnchor = frame
            }
            #else
            Menu {
                menuItems(playerState)
            } label: {
                PixelIcon(.more, size: 32, color: text)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More options")
            #endif
        }
        .frame(height: 56)
    }

    #if os(iOS)
    /// Pixel dropdown panel for the player "…" menu (prototype 12): the same actions, disabled
    /// states and groups as the system menu, with the share rows launching the system share sheet
    /// and "Copy Public Link" copying the same server link to the pasteboard.
    private func pixelMoreMenuPanel(_ playerState: PlayerState) -> some View {
        let isOnline = container?.serverState.isOnline == true
        let track = playerState.currentTrack
        let smartShuffleTitle: LocalizedStringKey = playerState.isSmartShuffleActive ? "Exit Smart Shuffle" : "Smart Shuffle"
        let smartShuffleIcon: PixelMenuIcon = playerState.isSmartShuffleActive ? .pixel(.sparkles) : .pixel(.shuffle)

        return PixelMenuPanel(minWidth: 224) {
            if !playerState.isLiveStream {
                PixelMenuRow(
                    "Go to Album",
                    icon: .pixel(.album),
                    isEnabled: track?.albumId != nil && isOnline && playerNavigation != nil
                ) {
                    showMoreMenu = false
                    goToAlbum(playerState)
                }
                PixelDivider()
                PixelMenuRow(
                    "Go to Artist",
                    icon: .pixel(.mic),
                    isEnabled: track?.artist != nil && isOnline && playerNavigation != nil
                ) {
                    showMoreMenu = false
                    goToArtist(playerState)
                }
                PixelDivider()
                PixelMenuRow(
                    "Add to Playlist...",
                    icon: .pixel(.playlist),
                    isEnabled: isOnline && track != nil
                ) {
                    showMoreMenu = false
                    songToAddToPlaylist = playerState.currentTrack
                }
                PixelDivider()
                if let track {
                    PixelMenuShareRow(
                        title: "Share",
                        item: SongShareContent(song: track).text,
                        icon: .glyph(.share),
                        onActivate: { showMoreMenu = false }
                    )
                    if canCreatePublicLink {
                        PixelDivider()
                        PixelMenuRow("Copy Public Link", icon: .glyph(.link)) {
                            showMoreMenu = false
                            createPublicLink(for: track)
                        }
                    }
                    PixelDivider()
                }
                PixelMenuRow(
                    "Instant Mix",
                    icon: .pixel(.sparkles),
                    isEnabled: isOnline && track != nil
                ) {
                    showMoreMenu = false
                    guard let track = playerState.currentTrack else { return }
                    startInstantMix(from: .song(id: track.id), using: container, startingWith: track)
                }
                PixelDivider()
            }
            PixelMenuRow(
                smartShuffleTitle,
                icon: smartShuffleIcon
            ) {
                showMoreMenu = false
                Task { await SmartShuffleControl.toggle(container) }
            }
        }
    }

    private var canCreatePublicLink: Bool {
        guard let container else { return false }
        return container.serverState.activeServer != nil && container.serverState.isOnline
    }

    private func createPublicLink(for track: DisplayableSong) {
        guard let container else { return }
        let songId = track.id
        let description = track.title
        container.toastService.show(String(localized: "Creating public link…"), style: .info, duration: 1.5)
        Task { @MainActor in
            do {
                let url = try await container.shareService.createPublicLink(
                    songIds: [songId],
                    description: description
                )
                UIPasteboard.general.url = url
                container.toastService.showSuccess(String(localized: "Public link copied"))
            } catch {
                container.toastService.showError(ShareLinkError(error).userMessage)
            }
        }
    }
    #endif

    @ViewBuilder
    private func menuItems(_ playerState: PlayerState) -> some View {
        let isOnline = container?.serverState.isOnline == true
        if !playerState.isLiveStream {
            Button("Go to Album", systemImage: "square.stack") {
                goToAlbum(playerState)
            }
            .disabled(playerState.currentTrack?.albumId == nil || !isOnline)
            Button("Go to Artist", systemImage: "music.mic") {
                goToArtist(playerState)
            }
            .disabled(playerState.currentTrack?.artist == nil || !isOnline)
            Divider()
            Button("Add to Playlist...", systemImage: "music.note.list") {
                songToAddToPlaylist = playerState.currentTrack
            }
            .disabled(!isOnline || playerState.currentTrack == nil)
            Divider()
            if let track = playerState.currentTrack {
                SongShareButton(song: track)
                Divider()
            }
            Button("Instant Mix", systemImage: instantMixSymbol) {
                guard let track = playerState.currentTrack else { return }
                startInstantMix(from: .song(id: track.id), using: container, startingWith: track)
            }
            .disabled(!isOnline || playerState.currentTrack == nil)
            Divider()
        }
        Button {
            Task { await SmartShuffleControl.toggle(container) }
        } label: {
            Label(
                playerState.isSmartShuffleActive ? "Exit Smart Shuffle" : "Smart Shuffle",
                systemImage: playerState.isSmartShuffleActive ? "sparkles" : "shuffle.circle"
            )
        }
    }

    /// Opens the current track's album on top of the player (its own navigation stack). On macOS the pixel player is not presented (the system macOS player is),
    /// so the existing macOS sheet stays.
    private func goToAlbum(_ playerState: PlayerState) {
        guard let track = playerState.currentTrack, let albumId = track.albumId else { return }
        #if os(iOS)
        playerNavigation?.goToAlbum(albumId, track.albumName ?? "", track.coverArtId)
        #else
        showAlbumSheet = true
        #endif
    }

    /// Opens the current track's artist on top of the player (its own navigation stack). On macOS the pixel player is not presented, so the existing notification
    /// flow to `RootViewMacOS` stays. Prefers the track's own `artistId`; falls back to a name
    /// search only when the track has no artistId (incomplete metadata).
    private func goToArtist(_ playerState: PlayerState) {
        guard let track = playerState.currentTrack else { return }
        #if os(iOS)
        guard let playerNavigation else { return }
        if let artistId = track.artistId {
            playerNavigation.goToArtist(artistId, track.artist ?? "", track.coverArtId)
            return
        }
        guard let name = track.artist else { return }
        Task {
            guard let c = container,
                  let result = try? await c.libraryService.search(name),
                  let found = result.artist?.first else { return }
            playerNavigation.goToArtist(found.id, found.name, found.coverArt)
        }
        #else
        if track.artistId != nil {
            postNavigateToArtist(track: track)
            return
        }
        guard let name = track.artist else { return }
        Task {
            guard let c = container,
                  let result = try? await c.libraryService.search(name),
                  let found = result.artist?.first else { return }
            postNavigateToArtist(artistId: found.id, artistName: found.name, coverArtId: found.coverArt)
        }
        #endif
    }

    // MARK: - Bottom actions

    private func actionsRow(_ playerState: PlayerState) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return HStack(spacing: 0) {
            Button {
                isLyricsShown.toggle()
            } label: {
                PixelActionColumn(
                    icon: .lyrics,
                    title: "Lyrics",
                    color: isLyricsShown ? accent2 : dim
                )
            }
            .buttonStyle(.plain)
            .disabled(playerState.isLiveStream || lyricsViewModel == nil)
            .accessibilityLabel("Lyrics")

            Spacer(minLength: 0)

            Button {
                showQueue = true
            } label: {
                PixelActionColumn(
                    icon: .queue,
                    title: "Queue",
                    color: showQueue ? accent2 : dim
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Queue")

            Spacer(minLength: 0)

            PixelOutputAction(color: dim)
        }
    }

    // MARK: - Loading

    private func loadCover(_ coverArtId: String) async {
        guard !coverArtId.isEmpty else {
            coverImage = nil
            return
        }
        let loaded = await artworkImageCache.load(coverArtId: coverArtId, tier: .thumb)
        guard !Task.isCancelled else { return }
        if let loaded {
            coverImage = pixelCGImage(from: loaded)
        } else {
            coverImage = nil
        }
    }

    private func pixelCGImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }

    private func reloadLyrics(for playerState: PlayerState) async {
        guard let track = playerState.currentTrack,
              let serverId = container?.serverState.activeServer?.id,
              let lyricsService = container?.lyricsService,
              let playerService = container?.playerService else {
            lyricsViewModel = nil
            isLyricsShown = false
            return
        }
        let newVM = LyricsViewModel(
            songId: track.id,
            serverId: serverId,
            lyricsService: lyricsService,
            playerService: playerService,
            playerState: playerState
        )
        lyricsViewModel = newVM
        await newVM.load()
    }
}

private struct PixelActionColumn: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            PixelIcon(icon, size: 32, color: color)
            Text(title)
                .pixelFont(.label)
                .foregroundStyle(color)
                .textCase(.uppercase)
        }
        .frame(minWidth: 64)
        .contentShape(Rectangle())
    }
}

private struct PixelOutputAction: View {
    let color: Color

    var body: some View {
        #if canImport(UIKit)
        ZStack {
            PixelActionColumn(icon: .output, title: "Output", color: color)
            PixelRoutePicker()
                .frame(width: 80, height: 64)
        }
        #else
        PixelActionColumn(icon: .output, title: "Output", color: color)
        #endif
    }
}

#if canImport(UIKit)
private struct PixelRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .clear
        view.activeTintColor = .clear
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = .clear
        uiView.activeTintColor = .clear
    }
}
#endif
