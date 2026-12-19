// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

#if os(iOS)

// MARK: - Extra pixel glyphs

/// Glyphs used by the playlist detail prototype that are not part of the shared 47-icon
/// `PixelIcons` set (toolbar plus / pencil / trash, download states, cover carousel and the
/// edit-mode selection rings). Drawn from 16x16 string grids like `PixelIcon`.
nonisolated enum PixelPlaylistDetailGlyphName: Sendable {
    case plus
    case pencil
    case trash
    case downCircle
    case downCircleDotted
    case camera
    case photo
    case circleOff
    case circleOn
    case noSign
}

nonisolated enum PixelPlaylistDetailGlyphs {
    static func rows(for name: PixelPlaylistDetailGlyphName) -> [String] {
        switch name {
        case .plus:
            return [
                "................",
                "................",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "................",
                "................",
            ]
        case .pencil:
            return [
                "................",
                "............xx..",
                "...........xxxx.",
                "..........xxxxx.",
                ".........xxxxx..",
                "........xxxxx...",
                ".......xxxxx....",
                "......xxxxx.....",
                ".....xxxxx......",
                "....xxxxx.......",
                "...xxxxx........",
                "..xxxxx.........",
                ".xxxxx..........",
                ".xxxx...........",
                "..xx............",
                "................",
            ]
        case .trash:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "..xxxxxxxxxxxx..",
                "...x........x...",
                "...x........x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x........x...",
                "....xxxxxxxx....",
                "................",
                "................",
            ]
        case .downCircle:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx...xx...xx..",
                "..x....xx....x..",
                ".xx....xx....xx.",
                ".xx....xx....xx.",
                ".xx....xx....xx.",
                ".xx...xxxx...xx.",
                "..x..xxxxxx..x..",
                "..xxxxxxxxxxxx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .downCircleDotted:
            return [
                "................",
                "........xx......",
                "....xx..xx......",
                "...xx.......x...",
                ".......xx...xx..",
                ".......xx....x..",
                ".xx....xx.......",
                ".xx....xx.......",
                ".......xx....xx.",
                "......xxxx...xx.",
                "..x..xxxxxx.....",
                "..xxxxxxxxxx....",
                "...x.......xx...",
                "......xx..xx....",
                "......xx........",
                "................",
            ]
        case .camera:
            return [
                "................",
                "................",
                "......xxxx......",
                ".....xxxxxx.....",
                "..xxxxxxxxxxxx..",
                "..x..........x..",
                "..x...xxxx...x..",
                "..x..xxxxxx..x..",
                "..x..xxxxxx..x..",
                "..x...xxxx...x..",
                "..x..........x..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
                "................",
                "................",
            ]
        case .photo:
            return [
                "................",
                "................",
                "..xxxxxxxxxxxx..",
                "..x..........x..",
                "..x...xx.....x..",
                "..x..xxxx....x..",
                "..x...xx.....x..",
                "..x..........x..",
                "..x....x.....x..",
                "..x...xxx...xx..",
                "..x..xxxxx.xxx..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
                "................",
                "................",
            ]
        case .circleOff:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx........xx..",
                "..x..........x..",
                ".xx..........xx.",
                ".xx..........xx.",
                ".xx..........xx.",
                ".xx..........xx.",
                "..x..........x..",
                "..xx........xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .circleOn:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx........xx..",
                "..x........x.x..",
                ".xx.......xx.xx.",
                ".xx......xx..xx.",
                ".xx..x...x...xx.",
                ".xx..xx.xx...xx.",
                "..x...xxx....x..",
                "..xx...x....xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .noSign:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xxx..",
                "..xx.......xxx..",
                "..x.......xx.x..",
                ".xx......xx..xx.",
                ".xx.....xx...xx.",
                ".xx....xx....xx.",
                ".xx...xx.....xx.",
                "..x..xx......x..",
                "..xxxx......xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        }
    }
}

struct PixelPlaylistDetailGlyphView: View {
    private let name: PixelPlaylistDetailGlyphName
    private let size: CGFloat
    private let color: Color?

    init(_ name: PixelPlaylistDetailGlyphName, size: CGFloat = 16, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelPlaylistDetailGlyphs.rows(for: name)
        Canvas { context, canvasSize in
            let cell = canvasSize.width / 16
            for (rowIndex, row) in rows.enumerated() {
                let cells = Array(row)
                var column = 0
                while column < cells.count {
                    guard cells[column] == "x" else {
                        column += 1
                        continue
                    }
                    let start = column
                    while column < cells.count && cells[column] == "x" {
                        column += 1
                    }
                    let rect = CGRect(
                        x: CGFloat(start) * cell,
                        y: CGFloat(rowIndex) * cell,
                        width: CGFloat(column - start) * cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(fill))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Circle panel button style

/// Checkered `PixelPanel` square action button (prototype `.round-btn.pbox` / `.circle-act.pbox`).
struct PixelPlaylistDetailCircleButtonStyle: ButtonStyle {
    var size: CGFloat = 38
    var isActive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let accent2 = Color(pixelHex: ThemeStore.shared.palette.accent2)
        return PixelPanel(padding: 0) {
            configuration.label
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .overlay {
            if isActive {
                PixelClippedRectangle()
                    .stroke(accent2, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
        }
        .offset(y: configuration.isPressed ? 2 : 0)
    }
}

// MARK: - Skeleton blocks

struct PixelPlaylistDetailSkeletonBlock: View {
    private let width: CGFloat?
    private let height: CGFloat

    init(width: CGFloat? = nil, height: CGFloat) {
        self.width = width
        self.height = height
    }

    var body: some View {
        Rectangle()
            .fill(Color(pixelHex: ThemeStore.shared.palette.bg2))
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// Five loading placeholder rows matching the playlist detail skeleton (prototype phone 10).
struct PixelPlaylistDetailSkeletonRows: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        PixelPlaylistDetailSkeletonBlock(width: 20, height: 20)
                        VStack(alignment: .leading, spacing: 6) {
                            PixelPlaylistDetailSkeletonBlock(width: 200, height: 16)
                            PixelPlaylistDetailSkeletonBlock(width: 140, height: 12)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if index < 4 {
                        PixelDivider()
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

// MARK: - Empty state

struct PixelPlaylistDetailEmptyState: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var action: EmptyStateView.Action? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(spacing: 14) {
            PixelIcon(icon, size: 48, color: dim)
                .opacity(0.85)

            Text(title)
                .pixelFont(.body)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)

            if let subtitle {
                Text(subtitle)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 270)
            }

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
                    .padding(.top, 4)
            }
        }
        .padding(.top, 80)
        .padding(.horizontal, 12)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity)
    }
}

/// Small centered dim line shown under a filter field when no song matches the query.
struct PixelNoMatchingSongsLine: View {
    var body: some View {
        Text("No matching songs")
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 16)
    }
}

// MARK: - Download progress

/// Pixel version of `DownloadProgressView`: segmented bar + dim label, counted live from SwiftData.
struct PixelPlaylistDetailDownloadProgress: View {
    let songs: [DisplayableSong]
    let total: Int
    let serverId: UUID

    @Query private var downloadedTracks: [DownloadedTrack]

    init(songs: [DisplayableSong], total: Int, serverId: UUID) {
        self.songs = songs
        self.total = total
        self.serverId = serverId
        let sid = serverId
        _downloadedTracks = Query(filter: #Predicate<DownloadedTrack> { track in
            track.serverId == sid
        })
    }

    private var downloaded: Int {
        let downloadedIds = Set(downloadedTracks.map(\.songId))
        return songs.filter { downloadedIds.contains($0.id) }.count
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let fraction = total > 0 ? Double(downloaded) / Double(total) : 0
        let label: LocalizedStringKey = downloaded == 0
            ? "Starting download…"
            : "Downloading \(downloaded)/\(total) tracks"

        VStack(spacing: 4) {
            PixelSegmentBar(value: fraction, segments: 20, height: 8, showsHead: false)
                .frame(maxWidth: 280)
            HStack(spacing: 8) {
                Text(label)
                    .pixelFont(.label)
                    .foregroundStyle(Color(pixelHex: palette.dim))
                    .lineLimit(1)
                Spacer(minLength: 0)
                PixelDownloadQueueLinkHint()
            }
            .frame(maxWidth: 280)
        }
        .pixelPanel(padding: 10)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Song row

/// One pixel-art playlist track row (prototype `.song-row`): 44-pt cover with favorite star and
/// now-playing equalizer overlays, title, artist, download cue and duration. Same context menu
/// as the shared `SongRow`.
struct PixelPlaylistDetailSongRow: View {
    let song: DisplayableSong
    let isFavorite: Bool
    let onDownload: (() -> Void)?
    let onRemoveDownload: (() -> Void)?
    var isDownloading: Bool = false
    var onRemoveFromPlaylist: (() -> Void)? = nil
    var onAddToPlaylist: ((DisplayableSong) -> Void)? = nil
    let onTap: () -> Void

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    init(
        song: DisplayableSong,
        isFavorite: Bool,
        onDownload: (() -> Void)? = nil,
        onRemoveDownload: (() -> Void)? = nil,
        isDownloading: Bool = false,
        onRemoveFromPlaylist: (() -> Void)? = nil,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil,
        onTap: @escaping () -> Void
    ) {
        self.song = song
        self.isFavorite = isFavorite
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.isDownloading = isDownloading
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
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

            if let action = onRemoveFromPlaylist {
                Divider()
                Button(role: .destructive, action: action) {
                    Label("Remove from Playlist", systemImage: "minus.circle")
                }
            }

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
                            StepEqualizer(isActive: isPlaying, barWidth: 4, maxHeight: 18)
                        }
                        .clipShape(PixelClippedRectangle())
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isFavorite {
                        PixelIcon(.star, size: 16, color: accent2)
                            .padding(1)
                            .background(background)
                            .offset(x: -1, y: -1)
                            .accessibilityLabel("Favorite")
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .pixelFont(.body)
                    .foregroundStyle(isCurrentTrack ? accent2 : text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let artist = song.artist, !artist.isEmpty {
                    Text(artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                if song.isDownloaded {
                    PixelPlaylistDetailGlyphView(.downCircle, size: 16, color: dim)
                        .opacity(0.75)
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
        .padding(.vertical, 7)
        .frame(minHeight: 58)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Live-download-aware pixel playlist track rows. Mirrors `PlaylistSongRows` (live `DownloadedTrack`
/// and favorites queries, callbacks, swipe actions) but renders the pixel row inside a ScrollView.
struct PixelPlaylistDetailSongRows: View {
    let songs: [DisplayableSong]
    let downloadingIds: Set<String>
    let onTap: (Int) -> Void
    let onDownload: ((String) -> Void)?
    let onRemoveDownload: ((String) -> Void)?
    let onRemove: ((Int) -> Void)?
    let onContextRemove: ((Int) -> Void)?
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
        onRemove: ((Int) -> Void)? = nil,
        onContextRemove: ((Int) -> Void)? = nil,
        onAddToPlaylist: ((DisplayableSong) -> Void)? = nil
    ) {
        self.songs = songs
        self.downloadingIds = downloadingIds
        self.onTap = onTap
        self.onDownload = onDownload
        self.onRemoveDownload = onRemoveDownload
        self.onRemove = onRemove
        self.onContextRemove = onContextRemove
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
            let downloadAction: (() -> Void)? = (liveDownloaded || isDownloading) ? nil : onDownload.map { action in { action(song.id) } }
            let removeAction: (() -> Void)? = liveDownloaded ? onRemoveDownload.map { action in { action(song.id) } } : nil

            VStack(spacing: 0) {
                PixelPlaylistDetailSongRow(
                    song: liveSong,
                    isFavorite: favoriteSongIds.contains("song:\(song.id)"),
                    onDownload: downloadAction,
                    onRemoveDownload: removeAction,
                    isDownloading: isDownloading,
                    onRemoveFromPlaylist: onContextRemove.map { remove in { remove(index) } },
                    onAddToPlaylist: onAddToPlaylist,
                    onTap: { onTap(index) }
                )
                .padding(.horizontal, 16)
                .songSwipeActions(
                    song: liveSong,
                    onDownload: downloadAction,
                    removal: onRemove.map { remove in
                        SongSwipeRemoval(title: "Remove from Playlist", systemImage: "minus.circle") { remove(index) }
                    },
                    presentation: .scrollView
                )

                if index < songs.count - 1 {
                    PixelDivider()
                        .padding(.horizontal, 16)
                }
            }
        }
    }
}

// MARK: - Edit row

/// One row of the in-place edit track list (prototype `.edit-row`): pixel selection ring,
/// 40-pt cover, title/artist. Tapping toggles selection; the enclosing List owns drag reorder.
struct PixelPlaylistDetailEditRow: View {
    let song: DisplayableSong
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        Button(action: onToggle) {
            HStack(spacing: 10) {
                PixelPlaylistDetailGlyphView(
                    isSelected ? .circleOn : .circleOff,
                    size: 22,
                    color: isSelected ? accent : dim
                )

                PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                    .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let artist = song.artist, !artist.isEmpty {
                        Text(artist)
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Select \(song.title)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Dashed field underline

/// Dashed line under the title/description fields (prototype `.edit-field` bottom border).
struct PixelPlaylistDetailDashedLine: View {
    var body: some View {
        let line = Color(pixelHex: ThemeStore.shared.palette.line)
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height / 2))
            path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Cover carousel

private enum PixelPlaylistDetailCoverOption: Hashable {
    case leading
    case photo
    case gradient(PlaylistGradientShape)
}

/// Pixel version of `PlaylistCoverCarousel` (prototype phone 9 `.carousel`): square pixel cards
/// that snap and peek, the live title on gradient cards, pagination dots and the camera shortcut.
/// Same callbacks and selection behaviour as `PlaylistCoverCarousel`.
struct PixelPlaylistDetailCoverCarousel: View {
    let title: String
    let selectedGradient: PlaylistGradientShape?
    let isPhotoSelected: Bool
    var photoPreview: PlatformImage? = nil
    var showsPhotoOption: Bool = true
    var leadingLabel: LocalizedStringKey = "Current"
    var leadingCoverArtId: String? = nil
    let onSelectLeading: () -> Void
    var onSelectPhoto: () -> Void = {}
    var onRequestPhotoPicker: () -> Void = {}
    let onSelectGradient: (PlaylistGradientShape) -> Void

    @State private var scrolledOption: PixelPlaylistDetailCoverOption?

    private let cardFraction: CGFloat = 0.74

    private var options: [PixelPlaylistDetailCoverOption] {
        var opts: [PixelPlaylistDetailCoverOption] = [.leading]
        if showsPhotoOption { opts.append(.photo) }
        opts += PlaylistGradientShape.allCases.map { .gradient($0) }
        return opts
    }

    private var selectedOption: PixelPlaylistDetailCoverOption {
        if let selectedGradient { return .gradient(selectedGradient) }
        if isPhotoSelected { return .photo }
        return .leading
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let cardSize = geo.size.width * cardFraction
                let sidePeek = max(0, (geo.size.width - cardSize) / 2)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(options, id: \.self) { option in
                            card(option)
                                .frame(width: cardSize, height: cardSize)
                                .id(option)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, sidePeek, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $scrolledOption)
            }
            .aspectRatio(1 / cardFraction, contentMode: .fit)

            dotRow
        }
        .pixelReadableWidth(PixelReadableWidth.heroCoverMaximum / cardFraction)
        .onAppear { scrolledOption = selectedOption }
        .onChange(of: scrolledOption) { _, option in
            guard let option, option != selectedOption else { return }
            commitSelection(option)
        }
    }

    @ViewBuilder
    private func card(_ option: PixelPlaylistDetailCoverOption) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let bg = Color(pixelHex: palette.bg)

        switch option {
        case .leading:
            Button {
                handleTap(option)
            } label: {
                Group {
                    if let leadingCoverArtId {
                        PixelCoverArt(coverArtId: leadingCoverArtId, tier: .grid)
                    } else {
                        PixelPanel(padding: 0) {
                            PixelPlaylistDetailGlyphView(.noSign, size: 48, color: dim)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(leadingLabel))

        case .photo:
            Button {
                handleTap(option)
            } label: {
                PixelPanel(padding: 0) {
                    Group {
                        if let photoPreview {
                            platformImage(photoPreview)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        } else {
                            ZStack {
                                PixelClippedRectangle(cut: 8)
                                    .fill(accent)
                                PixelPlaylistDetailGlyphView(.photo, size: 32, color: bg)
                            }
                            .frame(width: 64, height: 64)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Photo")

        case .gradient(let shape):
            Button {
                handleTap(option)
            } label: {
                PixelPanel(padding: 0) {
                    ZStack(alignment: .topLeading) {
                        PlaylistGradientView(spec: .neutral(shape: shape))
                        titleOverlay
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: shape.displayName))
        }
    }

    private var titleOverlay: some View {
        VStack(alignment: .leading, spacing: 0) {
            (title.isEmpty ? Text("Playlist Title") : Text(verbatim: title))
                .pixelFont(.body)
                .foregroundStyle(.white.opacity(title.isEmpty ? 0.6 : 1))
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .shadow(color: .black.opacity(0.35), radius: 0, x: 1, y: 1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(18)
    }

    private var dotRow: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return ZStack {
            HStack(spacing: 7) {
                ForEach(options, id: \.self) { option in
                    Rectangle()
                        .fill(option == selectedOption ? text : line)
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)

            HStack(spacing: 0) {
                Button(action: onRequestPhotoPicker) {
                    PixelPlaylistDetailGlyphView(.camera, size: 20, color: dim)
                        .frame(width: 30, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose photo")
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
        }
        .frame(height: 26)
        .padding(.bottom, 4)
    }

    private func handleTap(_ option: PixelPlaylistDetailCoverOption) {
        withAnimation(.snappy) { scrolledOption = option }
        if case .photo = option { onRequestPhotoPicker() }
    }

    private func commitSelection(_ option: PixelPlaylistDetailCoverOption) {
        switch option {
        case .leading: onSelectLeading()
        case .photo: onSelectPhoto()
        case .gradient(let shape): onSelectGradient(shape)
        }
    }

    private func platformImage(_ image: PlatformImage) -> Image {
        #if canImport(UIKit)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }
}

// MARK: - Featured artist avatar

/// Pixel counterpart of `FeaturedArtistAvatar`: 76-pt pixelated circle, still resolving the real
/// artist photo via the shared `LibraryService` index when available. Same resolution logic.
struct PixelPlaylistDetailFeaturedArtistAvatar: View {
    let artist: FeaturedArtist
    var size: CGFloat = 76

    @Environment(\.appContainer) private var container
    @State private var resolvedArtistCoverArt: String?

    private var albumCoverId: String { artist.coverArtId ?? artist.id }

    var body: some View {
        let line = Color(pixelHex: ThemeStore.shared.palette.line)

        PixelCoverArt(coverArtId: resolvedArtistCoverArt ?? albumCoverId)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(line, lineWidth: 2)
                    .allowsHitTesting(false)
            }
            .task(id: artist.id) {
                await resolveArtistPhoto()
            }
    }

    private func resolveArtistPhoto() async {
        guard resolvedArtistCoverArt == nil, let container else { return }
        guard let match = await container.libraryService.findArtist(byName: artist.name),
              match.id == artist.id,
              let coverArt = match.coverArt,
              coverArt != albumCoverId else { return }
        guard await container.artworkImageCache.load(coverArtId: coverArt, tier: .thumb) != nil else { return }
        resolvedArtistCoverArt = coverArt
    }
}

#endif
