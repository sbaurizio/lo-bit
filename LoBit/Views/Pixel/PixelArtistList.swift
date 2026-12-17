// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import CoreGraphics
import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

// MARK: - Cover art

/// Borderless pixelated cover art used by the circular artist avatars and the full-bleed best-of hero.
/// Mirrors `PixelCoverArt`'s loading and caching behaviour without the square frame.
struct PixelArtistListCoverArt: View {
    let coverArtId: String?
    var tier: ArtworkTier = .thumb

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var image: CGImage?

    var body: some View {
        PixelatedImage(cgImage: image, respectsOriginalCovers: true)
            .task(id: coverArtId) {
                guard let coverArtId, !coverArtId.isEmpty else {
                    image = nil
                    return
                }
                if let cached = artworkImageCache.cached(for: coverArtId, tier: tier) {
                    image = Self.cgImage(from: cached)
                    return
                }
                let loaded = await artworkImageCache.load(coverArtId: coverArtId, tier: tier)
                guard !Task.isCancelled else { return }
                image = loaded.flatMap(Self.cgImage(from:))
            }
            .accessibilityHidden(true)
    }

    private static func cgImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}

// MARK: - Avatar

/// Circular pixelated artist avatar with the 2-pt `line` ring (prototype `.avatar`).
struct PixelArtistListAvatar: View {
    let coverArtId: String?
    var tier: ArtworkTier = .thumb

    var body: some View {
        let palette = ThemeStore.shared.palette
        PixelArtistListCoverArt(coverArtId: coverArtId, tier: tier)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(Circle())
            .background(Color(pixelHex: palette.bg2), in: Circle())
            .overlay {
                Circle()
                    .strokeBorder(Color(pixelHex: palette.line), lineWidth: 2)
                    .allowsHitTesting(false)
            }
    }
}

// MARK: - List panel

/// Checkered list panel (prototype `.pbox artist-index`): same background and border language as
/// `PixelPanel`, but tiled from a 4x4 image so it stays cheap behind long artist lists.
struct PixelArtistListPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let backgroundColor = Color(pixelHex: palette.bg)
        let tileImage = Self.tileImage(palette: palette).map { Image(decorative: $0, scale: 1) }

        content
            .background {
                Canvas { context, size in
                    let rect = Path(CGRect(origin: .zero, size: size))
                    if let tileImage {
                        context.fill(rect, with: .tiledImage(tileImage))
                    } else {
                        context.fill(rect, with: .color(backgroundColor))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay {
                PixelClippedRectangle()
                    .stroke(Color(pixelHex: palette.line), lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
            .clipShape(PixelClippedRectangle())
    }

    private static func tileImage(palette: PixelPalette) -> CGImage? {
        guard let background = PixelRGB(hex: palette.bg),
              let panel = PixelRGB(hex: palette.panel) else { return nil }

        let side = 4
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let cell = ((x / 2) + (y / 2)) % 2 == 0 ? panel : background
                let index = (y * side + x) * 4
                pixels[index] = cell.r
                pixels[index + 1] = cell.g
                pixels[index + 2] = cell.b
                pixels[index + 3] = 255
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        return pixels.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: side,
                      height: side,
                      bitsPerComponent: 8,
                      bytesPerRow: side * 4,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  ) else { return nil }
            return context.makeImage()
        }
    }
}

// MARK: - List row

/// Artist row (prototype `.artist-row`): 44-pt avatar, name and album count, optional trailing
/// chevron for the offline downloaded-artists list (which uses a square cover instead of the avatar).
struct PixelArtistListRow: View {
    let name: String
    let coverArtId: String?
    let albumCount: Int?
    let showsChevron: Bool
    let squareCover: Bool

    init(
        name: String,
        coverArtId: String?,
        albumCount: Int?,
        showsChevron: Bool = false,
        squareCover: Bool = false
    ) {
        self.name = name
        self.coverArtId = coverArtId
        self.albumCount = albumCount
        self.showsChevron = showsChevron
        self.squareCover = squareCover
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 12) {
            Group {
                if squareCover {
                    PixelCoverArt(coverArtId: coverArtId)
                        .frame(width: 44, height: 44)
                } else {
                    PixelArtistListAvatar(coverArtId: coverArtId)
                        .frame(width: 44, height: 44)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let albumCount {
                    Text("\(albumCount) albums")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsChevron {
                PixelIcon(.chevronRight, size: 24, color: dim)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }
}

// MARK: - Alphabet header

/// Initial-letter header inside the indexed artists list (prototype `.alpha-head`): accent2 letter
/// followed by a dashed `line` rule.
struct PixelArtistListAlphaHeader: View {
    let letter: String

    var body: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)

        HStack(spacing: 8) {
            Text(verbatim: letter)
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: palette.accent2))
                .lineLimit(1)

            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(
                    path,
                    with: .color(line),
                    style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                )
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Grid card

/// Grid artist card (prototype `.grid-card`): centred circular avatar capped at 150 pt, name and
/// album count underneath.
struct PixelArtistListGridCard: View {
    let artist: ArtistID3

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(spacing: 4) {
            PixelArtistListAvatar(coverArtId: artist.coverArt ?? artist.id, tier: .grid)
                .frame(maxWidth: 150)
                .shadow(color: .black.opacity(0.38), radius: 0, x: 3, y: 3)

            Text(verbatim: artist.name)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)

            if let count = artist.albumCount {
                Text("\(count) albums")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - Empty state

/// Pixel-styled counterpart of `EmptyStateView` (prototype `.empty-state`): 64-pt dim icon, title
/// with accent2 shadow, subtitle and optional Retry action.
struct PixelArtistListEmptyState: View {
    let systemImage: String
    let pixelIcon: PixelIconName?
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    let action: EmptyStateView.Action?
    let topPadding: CGFloat

    init(
        systemImage: String,
        pixelIcon: PixelIconName? = nil,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        action: EmptyStateView.Action? = nil,
        topPadding: CGFloat = 90
    ) {
        self.systemImage = systemImage
        self.pixelIcon = pixelIcon
        self.title = title
        self.subtitle = subtitle
        self.action = action
        self.topPadding = topPadding
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: 0) {
            Group {
                if let pixelIcon {
                    PixelIcon(pixelIcon, size: 64, color: dim)
                        .opacity(0.55)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(dim.opacity(0.55))
                }
            }
            .padding(.bottom, 20)

            Text(title)
                .pixelFont(.title)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .padding(.bottom, 8)

            if let subtitle {
                Text(subtitle)
                    .pixelFont(.body)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 280)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
                    .padding(.top, 16)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, topPadding)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Loading skeleton

/// Pixel-styled loading state: a two-column grid of checkered skeleton cards (prototype `.sk-grid`).
struct PixelArtistListLoadingState: View {
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(0..<6, id: \.self) { _ in
                    PixelArtistListSkeletonCard()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .miniPlayerBottomMargin()
    }
}

private struct PixelArtistListSkeletonCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelArtistListSkeletonBlock()
                .aspectRatio(1, contentMode: .fit)
                .clipShape(PixelClippedRectangle(cut: 4))

            PixelArtistListSkeletonBlock()
                .frame(height: 13)
                .clipShape(PixelClippedRectangle())
                .padding(.top, 8)

            PixelArtistListSkeletonBlock()
                .frame(height: 11)
                .clipShape(PixelClippedRectangle())
                .padding(.trailing, 44)
                .padding(.top, 5)
                .opacity(0.7)
        }
        .shimmer()
    }
}

private struct PixelArtistListSkeletonBlock: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        PixelPanel(padding: 0) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            PixelClippedRectangle()
                .stroke(Color(pixelHex: palette.grid), lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Toolbar controls

/// Pixel toolbar sort control (prototype `.sort-btn`): `sort` icon and the current order label in a
/// checkered panel. Offers the same `ArtistSort` options as `ArtistSortMenu`; tapping toggles the
/// pixel dropdown panel presented by the hosting screen.
struct PixelArtistListSortMenu: View {
    @Binding var sort: ArtistSort
    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    var body: some View {
        let text = Color(pixelHex: ThemeStore.shared.palette.text)

        Button {
            isPresented.toggle()
        } label: {
            PixelPanel(padding: 0) {
                HStack(spacing: 4) {
                    PixelIcon(.sort, size: 24, color: text)
                    Text(verbatim: sort.label)
                        .pixelFont(.label)
                        .foregroundStyle(text)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort artists: \(sort.label)")
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
    }
}

/// Pixel dropdown panel for the Artists sort menu: "Sort By" heading, the `ArtistSort`
/// orderings with pixel icons and a checkmark on the active one.
struct PixelArtistListSortMenuPanel: View {
    @Binding var sort: ArtistSort
    @Binding var isPresented: Bool

    var body: some View {
        PixelMenuPanel(minWidth: 238) {
            PixelMenuHeader("Sort By")
            ForEach(Array(ArtistSort.allCases.enumerated()), id: \.element) { index, option in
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

/// Pixel toolbar list/grid toggle (prototype `.view-toggle`), 36-pt panel with the pixel icon.
struct PixelArtistListLayoutToggle: View {
    @Binding var gridLayout: Bool

    var body: some View {
        let text = Color(pixelHex: ThemeStore.shared.palette.text)

        Button {
            gridLayout.toggle()
        } label: {
            PixelPanel(padding: 0) {
                PixelIcon(gridLayout ? .listView : .gridView, size: 24, color: text)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(gridLayout ? "List view" : "Grid view")
    }
}

// MARK: - Best-of play button

/// 64-pt pixel play disc for the best-of hero (prototype `.play-btn`): accent fill, hi inset ring.
struct PixelArtistListPlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let hi = Color(pixelHex: palette.hi)

        return configuration.label
            .frame(width: 64, height: 64)
            .background {
                PixelClippedRectangle(cut: 8)
                    .fill(accent)
            }
            .overlay {
                PixelClippedRectangle(cut: 8)
                    .stroke(hi, lineWidth: 3)
                    .padding(1.5)
                    .allowsHitTesting(false)
            }
            .clipShape(PixelClippedRectangle(cut: 8))
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

// MARK: - Offline album row

/// Simple pixel album row for the offline artist's album list.
struct PixelArtistListAlbumRow: View {
    let name: String
    let artist: String?
    let coverArtId: String?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 12) {
            PixelCoverArt(coverArtId: coverArtId)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)

                if let artist, !artist.isEmpty {
                    Text(verbatim: artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Best-of song rows

/// Live-download-aware pixel track rows for the "best of" screen. Keeps the `DownloadedTrack` /
/// `FavoriteRecord` queries, track menu and swipe actions of `PlaylistSongRows`.
struct PixelArtistListSongRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let onTap: (Int) -> Void
    let onDownload: ((String) -> Void)?
    let onRemoveDownload: ((String) -> Void)?
    let onAddToPlaylist: ((DisplayableSong) -> Void)?

    @Query private var downloadedTracks: [DownloadedTrack]
    @Query private var allFavorites: [FavoriteRecord]

    init(
        songs: [DisplayableSong],
        serverId: UUID,
        downloadingIds: Set<String> = [],
        onTap: @escaping (Int) -> Void,
        onDownload: ((String) -> Void)? = nil,
        onRemoveDownload: ((String) -> Void)? = nil,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil
    ) {
        self.songs = songs
        self.downloadingIds = downloadingIds
        self.onTap = onTap
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.onAddToPlaylist = onAddToPlaylist
        let sid = serverId
        _downloadedTracks = Query(
            filter: #Predicate<DownloadedTrack> { track in
                track.serverId == sid
            }
        )
    }

    private var downloadedSongIds: Set<String> {
        Set(downloadedTracks.map(\.songId))
    }

    private var favoriteSongIds: Set<String> {
        Set(allFavorites.map(\.id))
    }

    var body: some View {
        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
            let liveDownloaded = downloadedSongIds.contains(song.id)
            let liveSong = song.withDownloaded(liveDownloaded)
            let isDownloading = downloadingIds.contains(song.id)
            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading)
                ? nil
                : onDownload.map { action in { action(song.id) } }
            let removeAction: (() -> Void)? = liveDownloaded
                ? onRemoveDownload.map { action in { action(song.id) } }
                : nil

            VStack(spacing: 0) {
                PixelArtistListTrackRow(
                    song: liveSong,
                    isFavorite: favoriteSongIds.contains("song:\(song.id)"),
                    onDownload: downloadAction,
                    onRemoveDownload: removeAction,
                    isDownloading: isDownloading,
                    onAddToPlaylist: onAddToPlaylist,
                    onTap: { onTap(index) }
                )
                .padding(.horizontal, 16)
                .songSwipeActions(song: liveSong, onDownload: downloadAction, presentation: .scrollView)

                if index < songs.count - 1 {
                    PixelDivider()
                        .padding(.horizontal, 16)
                }
            }
        }
    }
}

/// One pixel track row of the best-of list (prototype `.song-row`): 44-pt cover with favorite star
/// and now-playing equalizer overlays, title, artist, download cue and duration. Carries the same
/// context menu as `SongRow`.
struct PixelArtistListTrackRow: View {
    let song: DisplayableSong
    let isFavorite: Bool
    let onDownload: (() -> Void)?
    let onRemoveDownload: (() -> Void)?
    let isDownloading: Bool
    let onAddToPlaylist: ((DisplayableSong) -> Void)?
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
        let bg = Color(pixelHex: palette.bg)

        return HStack(spacing: 10) {
            PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topLeading) {
                    if isFavorite {
                        PixelIcon(.star, size: 16, color: accent2)
                            .padding(1)
                            .background(bg)
                            .offset(x: 1, y: 1)
                    }
                }
                .overlay {
                    if isCurrentTrack {
                        ZStack {
                            bg.opacity(0.66)
                            StepEqualizer(isActive: isPlaying)
                        }
                        .clipShape(PixelClippedRectangle())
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

            HStack(spacing: 8) {
                if song.isDownloaded {
                    PixelIcon(.downloadDone, size: 16, color: dim.opacity(0.65))
                } else if isDownloading {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(width: 16, height: 16)
                        .tint(accent)
                }

                if song.duration > 0 {
                    Text(Duration.seconds(song.duration).formatted(.time(pattern: .minuteSecond)))
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
#endif
