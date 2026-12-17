// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)

import Foundation
import OSLog
import SwiftData
import SwiftSonic
import SwiftUI

// MARK: - Prototype glyphs

/// Pixel glyphs used by the Playlists screen that are not part of the shared `PixelIconName`
/// set (filter, active filter and plus), copied from the approved prototype 08 icon grids.
nonisolated enum PixelPlaylistListGlyph: Sendable {
    case filter
    case filterOn
    case plus

    var rows: [String] {
        switch self {
        case .filter:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx........xx..",
                "..x.xxxxxxxx.x..",
                ".xx..........xx.",
                ".xx..........xx.",
                ".xx..xxxxxx..xx.",
                ".xx..........xx.",
                "..x..........x..",
                "..xx..xxxx..xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................"
            ]
        case .filterOn:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xxxxxxxxxx...",
                "..xxxxxxxxxxxx..",
                "..xx........xx..",
                ".xxxxxxxxxxxxxx.",
                ".xxxxxxxxxxxxxx.",
                ".xxxx......xxxx.",
                ".xxxxxxxxxxxxxx.",
                "..xxxxxxxxxxxx..",
                "..xxxx....xxxx..",
                "...xxxxxxxxxx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................"
            ]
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
                "................"
            ]
        }
    }
}

/// Draws one of the prototype 08 glyphs on a 16x16 grid, like `PixelIcon`.
struct PixelPlaylistListGlyphIcon: View {
    private let glyph: PixelPlaylistListGlyph
    private let size: CGFloat
    private let color: Color

    init(_ glyph: PixelPlaylistListGlyph, size: CGFloat = 24, color: Color) {
        self.glyph = glyph
        self.size = size
        self.color = color
    }

    var body: some View {
        let rows = glyph.rows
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
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Playlist cover

/// Square pixel-art playlist cover: the live user-picked gradient (with the playlist title drawn
/// in the pixel font) inside the same line-coloured pixel frame as `PixelCoverArt`, or the
/// raster artwork through `PixelCoverArt`. Re-reads the stored gradient choice on the shared
/// `coverArtUploadVersion` bump, like `PlaylistCoverThumbnail`.
struct PixelPlaylistListCover: View {
    let playlistId: String
    var serverId: UUID? = nil
    let coverArtId: String
    let title: String

    @Environment(\.appContainer) private var container
    @AppStorage("coverArtUploadVersion") private var coverArtUploadVersion = 0
    @State private var spec: PlaylistGradientSpec?

    var body: some View {
        Group {
            if let spec {
                gradientCover(spec)
            } else {
                PixelCoverArt(coverArtId: coverArtId)
            }
        }
        .task(id: "\(playlistId):\(serverId?.uuidString ?? "-"):\(coverArtUploadVersion)") {
            spec = resolveSpec()
        }
        .accessibilityHidden(true)
    }

    private func gradientCover(_ spec: PlaylistGradientSpec) -> some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)

        return ZStack(alignment: .topLeading) {
            PlaylistGradientView(spec: spec)
            GeometryReader { geo in
                Text(verbatim: title)
                    .pixelFont(.caption)
                    .foregroundStyle(Color.white)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .shadow(color: Color.black.opacity(0.45), radius: 0, x: 1, y: 1)
                    .frame(width: max(geo.size.width * 0.86, 0), alignment: .leading)
                    .padding(.leading, geo.size.width * 0.08)
                    .padding(.top, geo.size.height * 0.08)
            }
        }
        .padding(2)
        .background(line)
        .clipShape(PixelClippedRectangle())
    }

    /// Re-reads the stored user-picked gradient spec (nil -> photo/server raster path).
    private func resolveSpec() -> PlaylistGradientSpec? {
        guard let container else { return nil }
        guard let sid = serverId ?? container.serverState.activeServer?.id else { return nil }
        let choice = PlaylistCoverStore(modelContainer: container.modelContainer)
            .choice(playlistId: playlistId, serverId: sid)
        return choice?.isUserPicked == true ? choice?.spec : nil
    }
}

// MARK: - Playlist row / grid cell

nonisolated enum PixelPlaylistListLayout: Sendable {
    case row
    case cell
}

/// One server playlist in the pixel Playlists list or grid (prototype `.pl-row` / `.pl-cell`):
/// pixel cover, name in body font and track count in dim label font. Keeps the collection
/// context menu (Pin to Home, Delete Playlist) and the delete confirmation of the legacy rows.
struct PixelPlaylistListPlaylistItem: View {
    let playlist: Playlist
    let layout: PixelPlaylistListLayout
    var zoomNamespace: Namespace.ID? = nil
    var onActionCompleted: (() -> Void)? = nil
    /// Asks the hosting screen to present the shared delete confirmation (hoisted out of the
    /// clipped list panel so the pixel action sheet can cover the screen). Passes the playlist
    /// and whether it has downloaded tracks on this device.
    var onDeleteRequested: ((Playlist, Bool) -> Void)? = nil

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?
    /// Drives the delete dialog's "playlist only / + downloads" choice — present only when the
    /// playlist has a downloaded copy on this device.
    @Query private var downloadedMatches: [DownloadedPlaylist]

    init(
        playlist: Playlist,
        layout: PixelPlaylistListLayout,
        zoomNamespace: Namespace.ID? = nil,
        onActionCompleted: (() -> Void)? = nil,
        onDeleteRequested: ((Playlist, Bool) -> Void)? = nil
    ) {
        self.playlist = playlist
        self.layout = layout
        self.zoomNamespace = zoomNamespace
        self.onActionCompleted = onActionCompleted
        self.onDeleteRequested = onDeleteRequested
        let pid = playlist.id
        _downloadedMatches = Query(filter: #Predicate<DownloadedPlaylist> { $0.playlistId == pid })
    }

    var body: some View {
        Group {
            switch layout {
            case .row:
                rowContent
            case .cell:
                cellContent
            }
        }
        .task(id: playlist.id) {
            coverImage = await artworkImageCache.load(coverArtId: playlist.coverArt ?? playlist.id)
        }
        .collectionContextMenu(
            itemType: .playlist,
            itemId: playlist.id,
            displayName: playlist.name,
            displaySubtitle: "Playlist",
            coverArtId: playlist.coverArt,
            coverImage: coverImage,
            onDelete: { onDeleteRequested?(playlist, !downloadedMatches.isEmpty) }
        )
    }

    private var rowContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return HStack(spacing: 12) {
            PixelPlaylistListCover(
                playlistId: playlist.id,
                serverId: nil,
                coverArtId: playlist.coverArt ?? playlist.id,
                title: playlist.name
            )
            .frame(width: 56, height: 56)
            .loBitMatchedTransitionSource(id: playlist.id, in: zoomNamespace)

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("\(playlist.songCount) tracks")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }

    private var cellContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return VStack(alignment: .leading, spacing: 0) {
            PixelPlaylistListCover(
                playlistId: playlist.id,
                serverId: nil,
                coverArtId: playlist.coverArt ?? playlist.id,
                title: playlist.name
            )
            .aspectRatio(1, contentMode: .fit)
            .loBitMatchedTransitionSource(id: playlist.id, in: zoomNamespace)

            Text(playlist.name)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 5)

            Text("\(playlist.songCount) tracks")
                .pixelFont(.label)
                .foregroundStyle(dim)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Derived "best of" row / grid cell

/// A virtual best-of playlist in the pixel list (prototype `.pl-row`). No context menu: there is
/// nothing on the server to rename, delete, pin or download — the row is only a doorway into the
/// derived track list.
struct PixelPlaylistListBestOfRow: View {
    let bestOf: ArtistBestOf

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 12) {
            PixelCoverArt(coverArtId: bestOf.coverArtId ?? bestOf.artistId)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 2) {
                Text("The best of \(bestOf.artistName)")
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("\(bestOf.songs.count) tracks")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }
}

/// Grid counterpart of `PixelPlaylistListBestOfRow` (prototype `.pl-cell`). No context menu either.
struct PixelPlaylistListBestOfCell: View {
    let bestOf: ArtistBestOf

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 0) {
            PixelCoverArt(coverArtId: bestOf.coverArtId ?? bestOf.artistId)
                .aspectRatio(1, contentMode: .fit)

            Text("The best of \(bestOf.artistName)")
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 5)

            Text("\(bestOf.songs.count) tracks")
                .pixelFont(.label)
                .foregroundStyle(dim)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Offline playlist row

/// One downloaded playlist in the offline pixel list (prototype `.pl-row`): pixel cover, name and
/// downloaded track count. Keeps the collection context menu of `OfflinePlaylistRow`.
struct PixelPlaylistListOfflineRow: View {
    let playlist: DownloadedPlaylist

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let coverId = playlist.coverArtId ?? playlist.playlistId

        HStack(spacing: 12) {
            PixelPlaylistListCover(
                playlistId: playlist.playlistId,
                serverId: nil,
                coverArtId: coverId,
                title: playlist.name
            )
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("\(playlist.tracksCount) tracks")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
        .task(id: playlist.playlistId) {
            coverImage = await artworkImageCache.load(coverArtId: coverId)
        }
        .collectionContextMenu(
            itemType: .playlist,
            itemId: playlist.playlistId,
            displayName: playlist.name,
            displaySubtitle: "Playlist",
            coverArtId: playlist.coverArtId,
            coverImage: coverImage
        )
    }
}

// MARK: - Filter menu

/// Pixel counterpart of `PlaylistKindFilterMenu` for the Playlists toolbar: the pixel filter /
/// filter-on glyph button toggling the dropdown panel presented by the hosting screen.
struct PixelPlaylistListFilterMenu: View {
    @Environment(\.appContainer) private var container

    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    private var activeServer: ServerSnapshot? { container?.serverState.activeServer }
    private var hidden: Set<PlaylistKind> { activeServer?.hiddenPlaylistKindSet ?? [] }
    private var isFiltering: Bool { !hidden.isEmpty }

    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)

        Button {
            isPresented.toggle()
        } label: {
            PixelPlaylistListGlyphIcon(isFiltering ? .filterOn : .filter, size: 24, color: accent)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Filter Playlists"))
        .accessibilityValue(Text(isFiltering ? "Filter active" : "All types shown"))
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
    }
}

/// Pixel dropdown panel for the Playlists type filter (prototype 12 phone 2): "Show" heading
/// with checkbox rows that stay open across taps; the last visible kind is locked (disabled)
/// so the list can never be emptied.
struct PixelPlaylistListFilterMenuPanel: View {
    @Environment(\.appContainer) private var container

    private var activeServer: ServerSnapshot? { container?.serverState.activeServer }
    private var hidden: Set<PlaylistKind> { activeServer?.hiddenPlaylistKindSet ?? [] }

    var body: some View {
        PixelMenuPanel(minWidth: 224) {
            PixelMenuHeader("Show")
            ForEach(Array(PlaylistKind.displayOrder.enumerated()), id: \.element) { index, kind in
                if index > 0 {
                    PixelDivider()
                }
                let shown = !hidden.contains(kind)
                let locked = PlaylistKind.isLastVisible(kind, hidden: hidden)
                PixelMenuRow(
                    verbatim: String(localized: kind.title),
                    icon: .glyph(shown ? .checkboxOn : .checkboxOff),
                    isSelected: shown,
                    isEnabled: !locked
                ) {
                    // Checkboxes, not a picker: hiding two kinds is one decision, and the menu stays
                    // open so the user does not have to reopen it for every one of them.
                    Task { await apply(kind, isHidden: shown) }
                }
            }
        }
    }

    /// Persists one checkbox. Sends the single change rather than the whole set: the menu stays
    /// open, so a second tap can land while the first is still being written, and a whole-set write
    /// computed from the set this view last rendered would undo it.
    private func apply(_ kind: PlaylistKind, isHidden: Bool) async {
        guard let container, let serverId = activeServer?.id else { return }
        do {
            try await container.serverService.setPlaylistKindHidden(
                serverId: serverId, kind: kind, isHidden: isHidden
            )
        } catch {
            Logger.playlist.error("[PLAYLIST] could not change the type filter: \(error, privacy: .public)")
            container.toastService.showError(String(localized: "Couldn't change the filter. Please try again."))
        }
    }
}

// MARK: - Loading and empty states

/// Pixel-styled loading state matching `LoadingStateView`'s spinner content.
struct PixelPlaylistListLoadingState: View {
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

/// Pixel-styled empty/error state with the same content as `EmptyStateView`. The filtered state
/// uses the prototype's pixel filter glyph; the other states keep their SF Symbol, like the
/// Albums pixel empty state.
struct PixelPlaylistListEmptyState: View {
    let systemImage: String
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var action: EmptyStateView.Action? = nil
    var glyph: PixelPlaylistListGlyph? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(spacing: LoBitSpacing.l) {
            if let glyph {
                PixelPlaylistListGlyphIcon(glyph, size: 56, color: dim)
                    .opacity(0.85)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(dim)
            }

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

#endif
