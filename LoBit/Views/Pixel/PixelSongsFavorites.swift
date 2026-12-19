// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

// MARK: - Song row

/// Pixel-art song row for the Songs and Favorites screens (prototype `.song-row`): 44-pt pixel
/// cover with favorite star and now-playing equalizer overlays, title/artist and a tail with the
/// downloaded cue and duration. Carries the same context menu as the shared `SongRow`.
struct PixelSongsFavoritesSongRow: View {
    let song: DisplayableSong
    var isFavorite: Bool
    let onDownload: (() -> Void)?
    let onRemoveDownload: (() -> Void)?
    var isDownloading: Bool
    var onAddToPlaylist: ((DisplayableSong) -> Void)?
    let onTap: () -> Void

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    init(
        song: DisplayableSong,
        isFavorite: Bool = false,
        onDownload: (() -> Void)? = nil,
        onRemoveDownload: (() -> Void)? = nil,
        isDownloading: Bool = false,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.song = song
        self.isFavorite = isFavorite
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.isDownloading = isDownloading
        self.onAddToPlaylist = onAddToPlaylist
        self.onTap = onTap
    }

    private var isOnline: Bool { container?.serverState.isOnline == true }
    private var isCurrentTrack: Bool { container?.playerState.currentTrack?.id == song.id }
    private var isPlaying: Bool { container?.playerState.playbackState == .playing }

    var body: some View {
        Button(action: onTap) {
            rowContent
        }
        .buttonStyle(.plain)
        .task(id: song.id) {
            coverImage = await artworkImageCache.load(coverArtId: song.coverArtId ?? song.id)
        }
        .contextMenu {
            Button {
                Task {
                    do {
                        try await container?.playerService.play(tracks: [song], startIndex: 0)
                    } catch {
                        Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
                    }
                }
            } label: {
                Label("Play", systemImage: "play.fill")
            }

            Button {
                Task { await container?.playerService.playNext(song) }
            } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }

            Button {
                Task { await container?.playerService.addToQueue(song) }
            } label: {
                Label("Add to Queue", systemImage: "text.append")
            }

            Button {
                startInstantMix(from: .song(id: song.id), using: container, startingWith: song)
            } label: {
                Label("Instant Mix", systemImage: instantMixSymbol)
            }

            Divider()

            SongShareButton(song: song)

            Divider()

            Button {
                onAddToPlaylist?(song)
            } label: {
                Label("Add to Playlist...", systemImage: "music.note.list")
            }
            .disabled(!isOnline)

            if !song.isDownloaded && !isDownloading, let action = onDownload {
                Button(action: action) {
                    Label("Download", systemImage: "arrow.down.circle")
                }
            }

            if song.isDownloaded, let action = onRemoveDownload {
                Button(role: .destructive, action: action) {
                    Label("Remove Download", systemImage: "trash")
                }
            }

            Divider()

            Button {
                let fav = isFavorite
                Task {
                    if fav {
                        try? await container?.favoritesService.unstar(itemType: .song, itemId: song.id)
                    } else {
                        try? await container?.favoritesService.star(itemType: .song, itemId: song.id)
                    }
                }
            } label: {
                Label(
                    isFavorite ? "Remove from Favorites" : "Add to Favorites",
                    systemImage: isFavorite ? "star.slash" : "star"
                )
            }
            .disabled(!isOnline)
        } preview: {
            SongContextPreview(coverImage: coverImage, song: song)
        }
    }

    private var rowContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let background = Color(pixelHex: palette.bg)

        return HStack(spacing: 10) {
            PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                .frame(width: 44, height: 44)
                .overlay {
                    if isCurrentTrack {
                        ZStack {
                            Color.black.opacity(0.45)
                            StepEqualizer(isActive: isPlaying, maxHeight: 16)
                        }
                        .clipShape(PixelClippedRectangle())
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isFavorite {
                        PixelIcon(.star, size: 13, color: accent2)
                            .padding(2)
                            .background(background)
                            .offset(x: -1, y: -1)
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: song.title)
                    .pixelFont(.body)
                    .foregroundStyle(isCurrentTrack ? accent2 : text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let artist = song.artist, !artist.isEmpty {
                    Text(verbatim: artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if song.isDownloaded {
                    PixelIcon(.downloadDone, size: 16, color: dim)
                        .opacity(0.75)
                } else if isDownloading {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 16, height: 16)
                        .tint(accent)
                }

                if song.duration > 0 {
                    Text(verbatim: Duration.seconds(song.duration).formatted(.time(pattern: .minuteSecond)))
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Live rows for the Songs list

/// Live-download-aware pixel song rows for the Songs list. Mirrors `SongsListRows`: one `@Query` on
/// `DownloadedTrack` per server drives every row's downloaded state, plus the local favorite state.
struct PixelSongsFavoritesSongsRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let onTap: (Int) -> Void
    let onDownload: (String) -> Void
    let onRemoveDownload: (String) -> Void

    @Query private var downloadedTracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]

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
        // Built once per body evaluation rather than inside the row closure: this list can hold
        // the whole library, and rebuilding the sets per row would make it quadratic.
        let downloadedSongIds = Set(downloadedTracks.map(\.songId))
        let favoriteIds = Set(allFavorites.map(\.id))
        // Identified by position like `SongsListRows`: the positions are what the A–Z jump bar
        // scrolls to, and no `.id()` is added so large libraries stay lazy.
        ForEach(songs.indices, id: \.self) { index in
            let song = songs[index]
            let liveDownloaded = downloadedSongIds.contains(song.id)
            let liveSong = song.withDownloaded(liveDownloaded)
            let isDownloading = downloadingIds.contains(song.id)
            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading) ? nil : { onDownload(song.id) }
            let removeAction: (() -> Void)? = liveDownloaded ? { onRemoveDownload(song.id) } : nil

            VStack(spacing: 0) {
                PixelSongsFavoritesSongRow(
                    song: liveSong,
                    isFavorite: favoriteIds.contains("song:\(song.id)"),
                    onDownload: downloadAction,
                    onRemoveDownload: removeAction,
                    isDownloading: isDownloading,
                    onTap: { onTap(index) }
                )
                if index < songs.count - 1 {
                    PixelDivider()
                }
            }
            .songSwipeActions(
                song: liveSong,
                onDownload: downloadAction
            )
            .pixelSongsFavoritesListRow()
        }
    }
}

// MARK: - Action buttons

/// Capsule action button of the Songs/Favorites headers (prototype `.capsule-btn` / `.play-capsule`):
/// clipped corners, solid accent with highlight bevel or outline accent on the screen background.
struct PixelSongsFavoritesActionButtonStyle: ButtonStyle {
    enum Kind {
        case solid
        case outline
    }

    let kind: Kind
    let height: CGFloat

    init(kind: Kind, height: CGFloat = 44) {
        self.kind = kind
        self.height = height
    }

    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let foreground = kind == .solid ? palette.bg : palette.accent
        let background = kind == .solid ? palette.accent : palette.bg

        return configuration.label
            .font(PixelFont.font(.body))
            .foregroundStyle(Color(pixelHex: foreground))
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                PixelClippedRectangle(cut: 8)
                    .fill(Color(pixelHex: background))
            }
            .overlay {
                if kind == .solid {
                    PixelClippedRectangle(cut: 8)
                        .stroke(Color(pixelHex: palette.hi), lineWidth: 3)
                        .padding(1.5)
                } else {
                    PixelClippedRectangle(cut: 8)
                        .stroke(Color(pixelHex: palette.accent), lineWidth: 2)
                        .padding(1)
                }
            }
            .clipShape(PixelClippedRectangle(cut: 8))
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

/// Square checkered panel action used for the headers' Shuffle and Download-all controls
/// (prototype `.circle-act`): 44 or 50 pt, centered icon or spinner, disabled dimming.
struct PixelSongsFavoritesCircleButton: View {
    private let size: CGFloat
    private let icon: PixelIconName
    private let iconSize: CGFloat
    private let color: Color?
    private let isBusy: Bool
    private let isDisabled: Bool
    private let accessibilityLabel: Text
    private let action: () -> Void

    init(
        size: CGFloat = 44,
        icon: PixelIconName,
        iconSize: CGFloat = 24,
        color: Color? = nil,
        isBusy: Bool = false,
        isDisabled: Bool = false,
        accessibilityLabel: Text,
        action: @escaping () -> Void
    ) {
        self.size = size
        self.icon = icon
        self.iconSize = iconSize
        self.color = color
        self.isBusy = isBusy
        self.isDisabled = isDisabled
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let iconColor = color ?? Color(pixelHex: palette.text)

        Button(action: action) {
            PixelPanel(padding: 0) {
                Group {
                    if isBusy {
                        ProgressView()
                            .scaleEffect(0.8)
                            .tint(accent)
                    } else {
                        PixelIcon(icon, size: iconSize, color: iconColor)
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled && !isBusy ? 0.4 : 1)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Sort menu

/// Toolbar sort control for the Songs list (prototype `.tool-pill`): checkered panel with the
/// `.sort` icon and the current sort label. Same `SongSort` options and binding as `SongSortMenu`;
/// tapping toggles the pixel dropdown panel presented by the hosting screen.
struct PixelSongsFavoritesSortMenu: View {
    @Binding var sort: SongSort
    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        Button {
            isPresented.toggle()
        } label: {
            PixelPanel(padding: 0) {
                HStack(spacing: 6) {
                    PixelIcon(.sort, size: 20, color: accent)
                    Text(verbatim: sort.label)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Sort songs"))
        .accessibilityValue(Text(verbatim: sort.label))
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
    }
}

/// Pixel dropdown panel for the Songs sort menu (prototype 12 `.menu-sort`): "Sort By" heading,
/// the `SongSort` orderings with pixel icons and a checkmark on the active one.
struct PixelSongsFavoritesSortMenuPanel: View {
    @Binding var sort: SongSort
    @Binding var isPresented: Bool

    var body: some View {
        PixelMenuPanel(minWidth: 238) {
            PixelMenuHeader("Sort By")
            ForEach(Array(SongSort.allCases.enumerated()), id: \.element) { index, option in
                if index > 0 {
                    PixelDivider()
                }
                PixelMenuRow(
                    verbatim: option.label,
                    icon: PixelMenuIcon.forSystemImage(option.systemImage),
                    isSelected: sort == option,
                    showsCheckmark: true
                ) {
                    sort = option
                    isPresented = false
                }
            }
        }
    }
}

// MARK: - Download progress

/// Pixel download-all progress (prototype `.dl-progress`): an 8-pt accent bar on the `bg2` track
/// with the downloaded/total label. Counts live against `DownloadedTrack` like `DownloadProgressView`.
struct PixelSongsFavoritesDownloadProgress: View {
    let songs: [DisplayableSong]
    let total: Int

    @Query private var downloadedTracks: [DownloadedTrack]

    init(songs: [DisplayableSong], total: Int, serverId: UUID) {
        self.songs = songs
        self.total = total
        let sid = serverId
        _downloadedTracks = Query(filter: #Predicate<DownloadedTrack> { $0.serverId == sid })
    }

    private var downloaded: Int {
        let downloadedIds = Set(downloadedTracks.map(\.songId))
        return songs.filter { downloadedIds.contains($0.id) }.count
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let fraction = total > 0 ? Double(downloaded) / Double(total) : 0
        let clamped = min(max(fraction, 0), 1)

        VStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color(pixelHex: palette.bg2))
                    Rectangle()
                        .fill(Color(pixelHex: palette.accent))
                        .frame(width: geometry.size.width * CGFloat(clamped))
                }
            }
            .frame(height: 8)
            .frame(maxWidth: 280)

            if downloaded == 0 {
                Text("Starting download…")
                    .pixelFont(.caption)
                    .foregroundStyle(Color(pixelHex: palette.dim))
            } else {
                Text("Downloading \(downloaded)/\(total) tracks")
                    .pixelFont(.caption)
                    .foregroundStyle(Color(pixelHex: palette.dim))
            }
        }
        .frame(maxWidth: .infinity)
        // One announcement for the pair, so VoiceOver reads the progress instead of a bare bar.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(downloaded == 0
            ? Text("Starting download…")
            : Text("Downloading \(downloaded)/\(total) tracks"))
    }
}

// MARK: - Favorites artist row

/// Pixel artist row for the Favorites Artists section (prototype `.pl-row` + `.art-avatar`):
/// 44-pt round palette-dithered avatar with a line ring, name and album count.
struct PixelSongsFavoritesArtistRow: View {
    let artist: ArtistID3

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var image: CGImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let line = Color(pixelHex: palette.line)

        HStack(spacing: 12) {
            PixelatedImage(cgImage: image, respectsOriginalCovers: true)
                .frame(width: 44, height: 44)
                .clipShape(Circle())
                .overlay {
                    Circle()
                        .strokeBorder(line, lineWidth: 2)
                        .allowsHitTesting(false)
                }
                .padding(6)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: artist.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let count = artist.albumCount {
                    Text("\(count) albums")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .task(id: artist.id) {
            let coverId = artist.coverArt ?? artist.id
            if let cached = artworkImageCache.cached(for: coverId, tier: .thumb) {
                image = Self.cgImage(from: cached)
                return
            }
            let loaded = await artworkImageCache.load(coverArtId: coverId, tier: .thumb)
            guard !Task.isCancelled else { return }
            image = loaded.flatMap(Self.cgImage(from:))
        }
    }

    private static func cgImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}

// MARK: - Favorites screen

/// Pixel Favorites screen content (prototype phone 16/17): Songs section with Shuffle / Play /
/// Download all actions and live track rows, then Albums and Artists in checkered list panels.
/// Keeps the existing navigation, context menus, swipe actions, download-all confirmation,
/// Add to Playlist sheet and live download progress.
struct PixelSongsFavoritesFavoritesScreen: View {
    private let vm: FavoritesViewModel
    private let serverId: UUID?
    @Binding private var songToAddToPlaylist: DisplayableSong?
    @Binding private var showDownloadWarning: Bool
    @Binding private var downloadWarningCount: Int

    @Environment(\.appContainer) private var container
    @Query private var downloadedTracks: [DownloadedTrack]

    init(
        vm: FavoritesViewModel,
        serverId: UUID?,
        songToAddToPlaylist: Binding<DisplayableSong?>,
        showDownloadWarning: Binding<Bool>,
        downloadWarningCount: Binding<Int>
    ) {
        self.vm = vm
        self.serverId = serverId
        self._songToAddToPlaylist = songToAddToPlaylist
        self._showDownloadWarning = showDownloadWarning
        self._downloadWarningCount = downloadWarningCount
        let sid = serverId ?? UUID()
        _downloadedTracks = Query(filter: #Predicate<DownloadedTrack> { $0.serverId == sid })
    }

    var body: some View {
        let songs = vm.songs.map { DisplayableSong(from: $0) }
        let albums = vm.albums
        let artists = vm.artists
        let downloadedSongIds = Set(downloadedTracks.map(\.songId))

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Favorites")

                if !songs.isEmpty {
                    PixelSectionHeader("Songs")

                    songsActions(songs)
                        .padding(.top, 2)
                        .padding(.bottom, 6)

                    if vm.isDownloadingAll, let activeServerId = serverId {
                        PixelSongsFavoritesDownloadProgress(
                            songs: songs,
                            total: songs.count,
                            serverId: activeServerId
                        )
                        .padding(.top, 2)
                        .padding(.bottom, 8)
                    }

                    if serverId != nil {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                            let liveDownloaded = downloadedSongIds.contains(song.id)
                            let liveSong = song.withDownloaded(liveDownloaded)
                            let isDownloading = vm.downloadingIds.contains(song.id)
                            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading) ? nil : {
                                Task { await vm.downloadSong(id: song.id) }
                            }
                            let removeAction: (() -> Void)? = liveDownloaded ? {
                                Task { await vm.removeDownload(id: song.id) }
                            } : nil

                            VStack(spacing: 0) {
                                PixelSongsFavoritesSongRow(
                                    song: liveSong,
                                    isFavorite: true,
                                    onDownload: downloadAction,
                                    onRemoveDownload: removeAction,
                                    isDownloading: isDownloading,
                                    onAddToPlaylist: { songToAddToPlaylist = $0 },
                                    onTap: { play(songs, at: index) }
                                )
                                .songSwipeActions(
                                    song: liveSong,
                                    onDownload: downloadAction,
                                    presentation: .scrollView
                                )
                                if index < songs.count - 1 {
                                    PixelDivider()
                                }
                            }
                            .padding(.top, index == 0 ? 2 : 0)
                        }
                    }
                }

                if !albums.isEmpty {
                    PixelSectionHeader("Albums")
                    PixelPanel(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                                NavigationLink(value: HomeDestination.album(album)) {
                                    PixelAlbumListRow(
                                        albumId: album.id,
                                        name: album.name,
                                        artist: album.artist,
                                        year: album.year,
                                        coverArtId: album.coverArt,
                                        showsYear: true
                                    )
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                }
                                .buttonStyle(.plain)

                                if index < albums.count - 1 {
                                    PixelDivider()
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                if !artists.isEmpty {
                    PixelSectionHeader("Artists")
                    PixelPanel(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(artists.enumerated()), id: \.element.id) { index, artist in
                                NavigationLink(value: HomeDestination.artist(artist)) {
                                    PixelSongsFavoritesArtistRow(artist: artist)
                                }
                                .buttonStyle(.plain)

                                if index < artists.count - 1 {
                                    PixelDivider()
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .pixelReadableWidth()
        }
        .refreshable { await vm.load() }
        .miniPlayerBottomMargin()
        .sheet(item: $songToAddToPlaylist) { song in
            AddToPlaylistSheet(song: song)
        }
        .bulkDownloadConfirmation(trackCount: downloadWarningCount, isPresented: $showDownloadWarning) {
            Task { await vm.downloadAll() }
        }
    }

    private func songsActions(_ songs: [DisplayableSong]) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let background = Color(pixelHex: palette.bg)
        let shuffleDisabled = songs.isEmpty
        let playDisabled = songs.isEmpty || vm.isDownloadingAll
        let downloadDisabled = vm.pendingDownloadCount == 0 || vm.isDownloadingAll

        return HStack(spacing: 12) {
            PixelSongsFavoritesCircleButton(
                size: 50,
                icon: .shuffle,
                iconSize: 24,
                color: text,
                isDisabled: shuffleDisabled,
                accessibilityLabel: Text("Shuffle"),
                action: {
                    HapticFeedback.medium.trigger()
                    Task {
                        guard !songs.isEmpty else { return }
                        let idx = Int.random(in: 0..<songs.count)
                        try? await container?.playerService.play(tracks: songs, startIndex: idx)
                        if container?.playerState.isShuffled != true {
                            await container?.playerService.toggleShuffle()
                        }
                    }
                }
            )

            Button {
                HapticFeedback.medium.trigger()
                Task {
                    guard !songs.isEmpty else { return }
                    try? await container?.playerService.play(tracks: songs, startIndex: 0)
                }
            } label: {
                HStack(spacing: 8) {
                    PixelIcon(.play, size: 24, color: background)
                    Text("Play")
                }
            }
            .buttonStyle(PixelSongsFavoritesActionButtonStyle(kind: .solid, height: 50))
            .frame(maxWidth: 220)
            .disabled(playDisabled)
            .opacity(playDisabled ? 0.45 : 1)
            .accessibilityLabel(Text("Play"))

            PixelSongsFavoritesCircleButton(
                size: 50,
                icon: vm.pendingDownloadCount < songs.count ? .downloadDone : .download,
                iconSize: 24,
                color: text,
                isBusy: vm.isDownloadingAll,
                isDisabled: downloadDisabled,
                accessibilityLabel: vm.isDownloadingAll
                    ? Text("Downloading all favorite songs")
                    : Text("Download all favorite songs"),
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

// MARK: - Shared states

/// Pixel-styled loading state matching `LoadingStateView`'s spinner content.
struct PixelSongsFavoritesLoadingState: View {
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

/// Pixel empty/error screen (prototype phone 18): big screen title followed by the centered
/// icon, title, explanatory text and optional retry button.
struct PixelSongsFavoritesEmptyScreen: View {
    private let title: LocalizedStringKey
    private let pixelIcon: PixelIconName?
    private let systemImage: String?
    private let messageTitle: LocalizedStringKey
    private let subtitle: LocalizedStringKey?
    private let action: EmptyStateView.Action?

    init(
        title: LocalizedStringKey,
        pixelIcon: PixelIconName? = nil,
        systemImage: String? = nil,
        messageTitle: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        action: EmptyStateView.Action? = nil
    ) {
        self.title = title
        self.pixelIcon = pixelIcon
        self.systemImage = systemImage
        self.messageTitle = messageTitle
        self.subtitle = subtitle
        self.action = action
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle(title)

                VStack(spacing: 14) {
                    if let pixelIcon {
                        PixelIcon(pixelIcon, size: 64, color: dim.opacity(0.85))
                    } else if let systemImage {
                        Image(systemName: systemImage)
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(dim)
                    }

                    Text(messageTitle)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .multilineTextAlignment(.center)

                    if let subtitle {
                        Text(subtitle)
                            .pixelFont(.body)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 270)
                    }

                    if let action {
                        Button(action.label, action: action.handler)
                            .buttonStyle(.pixel)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 118)
                .padding(.horizontal, 12)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
            .pixelReadableWidth()
        }
        .miniPlayerBottomMargin()
    }
}

// MARK: - List row styling

extension View {
    /// Transparent, separator-free, zero-inset row for the Songs screen's pixel `List`.
    func pixelSongsFavoritesListRow() -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
