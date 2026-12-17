// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftSonic
import SwiftUI

/// Square pixel-art album card for the Albums grid: cover, title, artist and, when the list is
/// sorted by year, the release year. Carries the album context menu.
struct PixelAlbumListCard: View {
    let album: AlbumID3
    var showsYear: Bool = false
    var zoomSourceId: String? = nil
    var zoomNamespace: Namespace.ID? = nil

    @Environment(\.appContainer) private var container

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 0) {
            PixelCoverArt(coverArtId: album.coverArt ?? album.id)
                .aspectRatio(1, contentMode: .fit)
                .loBitMatchedTransitionSource(id: zoomSourceId, in: zoomNamespace)

            Text(album.name)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 5)

            if let artist = album.artist {
                Text(artist)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 1)
            }

            if showsYear, let year = album.year {
                Text(verbatim: String(year))
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lazyCollectionContextMenu(
            itemType: .album,
            itemId: album.id,
            displayName: album.name,
            displaySubtitle: album.artist ?? "",
            coverArtId: album.coverArt,
            favoriteType: .album,
            songLoader: {
                guard let c = container else { return [] }
                let loaded = try await c.libraryService.album(id: album.id)
                return (loaded.song ?? []).map { DisplayableSong(from: $0, isDownloaded: false) }
            }
        )
    }
}

/// Pixel-art album list row: 56-pt cover, title, artist and, when sorted by year, the year.
/// Carries the album context menu.
struct PixelAlbumListRow: View {
    let albumId: String
    let name: String
    let artist: String?
    let year: Int?
    let coverArtId: String?
    var showsYear: Bool = false

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let effectiveCoverId = coverArtId ?? albumId

        HStack(spacing: 12) {
            PixelCoverArt(coverArtId: effectiveCoverId)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)

                if let artist {
                    Text(artist)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }

                if showsYear, let year {
                    Text(verbatim: String(year))
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .task(id: albumId) {
            coverImage = await artworkImageCache.load(coverArtId: effectiveCoverId)
        }
        .collectionContextMenu(
            itemType: .album,
            itemId: albumId,
            displayName: name,
            displaySubtitle: artist ?? "",
            coverArtId: coverArtId,
            coverImage: coverImage,
            favoriteType: .album
        )
    }
}

/// 32-pt album sort chip: checkered `PixelPanel` when idle, filled `accent` with `bg` text when selected.
struct PixelAlbumSortChip: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        let label = Text(verbatim: title)
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: isSelected ? palette.bg : palette.dim))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 32)

        Group {
            if isSelected {
                label
                    .background {
                        PixelClippedRectangle()
                            .fill(Color(pixelHex: palette.accent))
                    }
            } else {
                PixelPanel(padding: 0) {
                    label
                }
            }
        }
        .contentShape(Rectangle())
    }
}

/// Toolbar sort control with the pixel `.sort` icon. Offers the same `AlbumSort` options as
/// `AlbumSortMenu` and binds to the same persisted selection; tapping toggles the pixel
/// dropdown panel presented by the hosting screen.
struct PixelAlbumSortMenu: View {
    @Binding var sort: AlbumSort
    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    var body: some View {
        let text = Color(pixelHex: ThemeStore.shared.palette.text)

        Button {
            isPresented.toggle()
        } label: {
            PixelIcon(.sort, size: 24, color: text)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort albums: \(sort.label)")
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            anchorFrame = frame
        }
    }
}

/// Pixel dropdown panel for the album sort menu (prototype 12 phone 1): "Sort By" heading,
/// the nine `AlbumSort` orderings with pixel icons and a checkmark on the active one.
struct PixelAlbumSortMenuPanel: View {
    @Binding var sort: AlbumSort
    @Binding var isPresented: Bool

    var body: some View {
        PixelMenuPanel(minWidth: 238) {
            PixelMenuHeader("Sort By")
            ForEach(Array(AlbumSort.allCases.enumerated()), id: \.element) { index, option in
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

/// Pixel-styled A–Z jump bar: same letters, drag gesture and haptics as `AlphabetJumpBar`,
/// with caption-font `dim` letters.
struct PixelAlphabetJumpBar: View {
    let availableLetters: Set<String>
    let onLetterTap: (String) -> Void

    #if os(iOS)
    @State private var lastLetterReported: String?
    @State private var lastHapticTime: Date = .distantPast
    #endif

    private static let letters = [
        "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
        "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z", "#"
    ]

    var body: some View {
        #if os(iOS)
        iOSBody
        #else
        macOSBody
        #endif
    }

    #if os(iOS)
    private var iOSBody: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return VStack(spacing: 2) {
            ForEach(Self.letters, id: \.self) { letter in
                Text(verbatim: letter)
                    .pixelFont(.caption)
                    .frame(width: 14, height: 16)
                    .foregroundStyle(availableLetters.contains(letter) ? dim : dim.opacity(0.3))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let index = max(0, min(Self.letters.count - 1, Int((value.location.y - 8) / 18)))
                    let letter = Self.letters[index]
                    let now = Date()
                    guard letter != lastLetterReported,
                          availableLetters.contains(letter),
                          now.timeIntervalSince(lastHapticTime) > 0.04 else { return }
                    lastLetterReported = letter
                    lastHapticTime = now
                    HapticFeedback.selection.trigger()
                    onLetterTap(letter)
                }
                .onEnded { _ in
                    lastLetterReported = nil
                }
        )
    }
    #else
    private var macOSBody: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return VStack(spacing: 2) {
            ForEach(Self.letters, id: \.self) { letter in
                Button {
                    if availableLetters.contains(letter) {
                        onLetterTap(letter)
                    }
                } label: {
                    Text(verbatim: letter)
                        .pixelFont(.caption)
                        .frame(width: 14, height: 14)
                        .foregroundStyle(availableLetters.contains(letter) ? dim : dim.opacity(0.3))
                }
                .buttonStyle(.plain)
                .disabled(!availableLetters.contains(letter))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
    #endif
}
