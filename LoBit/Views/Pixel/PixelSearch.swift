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
import UIKit
#endif

// MARK: - Focus helper

/// Resigns the keyboard of the pixel search field when the user taps outside it. No-op on macOS.
enum PixelSearchKeyboard {
    static func dismiss() {
        #if os(iOS)
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
        #endif
    }
}

// MARK: - Local song filter

/// Case- and diacritic-insensitive local song filter shared by the pixel playlist and the song
/// lists: matches the track title, artist or album name using `localizedStandardContains`.
nonisolated enum PixelSongFilter {
    static func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matches(_ song: DisplayableSong, query: String) -> Bool {
        let trimmed = normalizedQuery(query)
        guard !trimmed.isEmpty else { return true }
        return song.title.localizedStandardContains(trimmed)
            || (song.artist?.localizedStandardContains(trimmed) ?? false)
            || (song.albumName?.localizedStandardContains(trimmed) ?? false)
    }
}

// MARK: - Header and search field

/// Pixel title + search field pinned above the iPhone Search content (prototype `.big` + `.search`):
/// the title matches the other pixel tab roots, the field is a 44-pt checkered panel with a dim
/// magnifier, dim placeholder, `.body` text, an `accent2` border while focused and a pixel clear
/// button only while there is text.
struct PixelSearchHeader: View {
    @Binding var query: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelBigTitle("Search")
                .simultaneousGesture(TapGesture().onEnded {
                    PixelSearchKeyboard.dismiss()
                })
            PixelSearchField(query: $query)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 16)
        .pixelReadableWidth()
    }
}

/// Prototype `.search`: 44-pt checkered panel field with a 24-pt dim magnifier icon, VT323 input
/// text, full-strength `dim` placeholder, `accent2` inset border while focused, no autocorrection
/// or autocapitalization, the keyboard's search key, and a 28-pt pixel clear button while non-empty.
struct PixelSearchField: View {
    @Binding var query: String
    var placeholder: LocalizedStringKey = "Artists, albums, songs…"
    var accessibilityLabel: LocalizedStringKey = "Search"
    @FocusState private var isFocused: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        PixelPanel(padding: 0) {
            HStack(spacing: 8) {
                PixelIcon(.search, size: 24, color: dim)

                searchInput(text: text, dim: dim, accent2: accent2)

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        PixelIcon(.close, size: 16, color: dim)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Clear search"))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
        }
        .overlay {
            if isFocused {
                PixelClippedRectangle(cut: 2)
                    .stroke(accent2, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func searchInput(text: Color, dim: Color, accent2: Color) -> some View {
        let field = TextField(
            LocalizedStringKey(""),
            text: $query,
            prompt: Text(placeholder).foregroundColor(dim)
        )
        .accessibilityLabel(Text(accessibilityLabel))
        #if os(iOS)
        field
            .textInputAutocapitalization(.never)
            .pixelFont(.body)
            .foregroundStyle(text)
            .tint(accent2)
            .focused($isFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit { isFocused = false }
        #else
        field
            .pixelFont(.body)
            .foregroundStyle(text)
            .tint(accent2)
            .focused($isFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit { isFocused = false }
        #endif
    }
}

// MARK: - Scroll container

/// Screen-width scroll container for the pixel Search screens (prototype `.screen`: 16-pt side
/// padding, hidden indicators, bottom room for the pixel mini player and tab bar).
struct PixelSearchScrollContainer<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelReadableWidth()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .miniPlayerBottomMargin()
    }
}

// MARK: - Empty / error state

/// Centered pixel empty state (prototype `.empty-state`): dim pixel icon, accent2-shadowed title
/// and a dim hint. `compact` is the smaller variant used for the offline fallback and the
/// server-unreachable state.
struct PixelSearchEmptyState: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var action: EmptyStateView.Action? = nil
    var compact: Bool = false

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: compact ? 8 : 12) {
            PixelIcon(icon, size: compact ? 48 : 56, color: dim)

            Text(title)
                .pixelFont(compact ? .body : .title)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .padding(.top, 2)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                Text(subtitle)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: compact ? 280 : 286)
            }

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
                    .padding(.top, 4)
            }
        }
        .padding(.top, compact ? 16 : 44)
        .padding(.horizontal, 12)
        .padding(.bottom, compact ? 12 : 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Searching spinner

/// 3x3 stepping-block spinner (prototype `.spinner`): each cell fades in four steps with a
/// staggered delay; static at half opacity when reduce motion is on.
struct PixelSearchLoadingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private static let cells: [Int?] = [0, 1, 2, 7, nil, 3, 6, 5, 4]

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let accent = Color(pixelHex: store.palette.accent)

        VStack(spacing: 0) {
            if motionAllowed {
                TimelineView(.periodic(from: .now, by: 0.1125)) { timeline in
                    grid(time: timeline.date.timeIntervalSinceReferenceDate, motionAllowed: true, accent: accent)
                }
            } else {
                grid(time: 0, motionAllowed: false, accent: accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 96)
        .padding(.bottom, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Searching"))
    }

    private func grid(time: TimeInterval, motionAllowed: Bool, accent: Color) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        cell(Self.cells[row * 3 + column], time: time, motionAllowed: motionAllowed, accent: accent)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ index: Int?, time: TimeInterval, motionAllowed: Bool, accent: Color) -> some View {
        if let index {
            Rectangle()
                .fill(accent.opacity(opacity(for: index, time: time, motionAllowed: motionAllowed)))
                .frame(width: 10, height: 10)
        } else {
            Color.clear
                .frame(width: 10, height: 10)
        }
    }

    private func opacity(for index: Int, time: TimeInterval, motionAllowed: Bool) -> Double {
        guard motionAllowed else { return 0.55 }
        let cycle: TimeInterval = 0.9
        let base = time.truncatingRemainder(dividingBy: cycle) / cycle
        let raw = (base + Double(index) * 0.125).truncatingRemainder(dividingBy: 1)
        let phase = raw < 0 ? raw + 1 : raw
        if phase < 0.25 { return 1 }
        if phase < 0.5 { return 0.7 }
        if phase < 0.75 { return 0.4 }
        return 0.18
    }
}

// MARK: - Artist avatar and row

/// 44-pt circular initials medallion for an artist (prototype `.artist-av`).
private struct PixelSearchArtistAvatar: View {
    let name: String

    private var initials: String {
        name.split(whereSeparator: { $0.isWhitespace })
            .prefix(2)
            .compactMap { $0.first }
            .map { String($0).uppercased() }
            .joined()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        Text(verbatim: initials)
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: palette.accent))
            .lineLimit(1)
            .frame(width: 44, height: 44)
            .background {
                Circle()
                    .fill(Color(pixelHex: palette.bg2))
            }
            .overlay {
                Circle()
                    .strokeBorder(Color(pixelHex: palette.line), lineWidth: 2)
            }
            .accessibilityHidden(true)
    }
}

/// One artist row of the grouped search results (prototype `.lrow` with `.artist-av`).
private struct PixelSearchArtistRow: View {
    let name: String
    let albumCount: Int?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 10) {
            PixelSearchArtistAvatar(name: name)

            VStack(alignment: .leading, spacing: 1) {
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
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Grouped result sections

/// Grouped "Artists" section of the search results: pixel section header and checkered panel.
struct PixelSearchArtistsSection: View {
    let artists: [ArtistID3]

    var body: some View {
        if !artists.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                PixelSectionHeader("Artists")
                PixelPanel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(artists.enumerated()), id: \.element.id) { index, artist in
                            NavigationLink(value: artist) {
                                PixelSearchArtistRow(name: artist.name, albumCount: artist.albumCount)
                            }
                            .buttonStyle(.plain)

                            if index < artists.count - 1 {
                                PixelDivider()
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Grouped "Albums" section of the search results: pixel section header and checkered panel of
/// `PixelAlbumListRow` rows (same album context menu as `AlbumRow`).
struct PixelSearchAlbumsSection: View {
    let albums: [AlbumID3]
    var showsYear: Bool = true

    var body: some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                PixelSectionHeader("Albums")
                PixelPanel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                            NavigationLink(value: album) {
                                PixelAlbumListRow(
                                    albumId: album.id,
                                    name: album.name,
                                    artist: album.artist,
                                    year: album.year,
                                    coverArtId: album.coverArt,
                                    showsYear: showsYear
                                )
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if index < albums.count - 1 {
                                PixelDivider()
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Recent search row

/// One row of the Recent searches panel (prototype `.lrow`): 44-pt cover (albums) or initials
/// medallion (artists), the name and a dim chevron. Equatable like SearchHistoryEntryRow so
/// unchanged rows are skipped during SwiftData merge re-renders.
struct PixelSearchHistoryRow: View, Equatable {
    let data: SearchHistoryRowData

    static func == (lhs: PixelSearchHistoryRow, rhs: PixelSearchHistoryRow) -> Bool {
        lhs.data == rhs.data
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 10) {
            if data.itemType == "artist" {
                PixelSearchArtistAvatar(name: data.displayName)
            } else {
                PixelCoverArt(coverArtId: data.coverArtId ?? data.itemId)
                    .frame(width: 44, height: 44)
            }

            Text(verbatim: data.displayName)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            PixelIcon(.chevronRight, size: 20, color: dim)
                .opacity(0.75)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Song row

/// One song row of the grouped search results (prototype `.song-row`): 44-pt pixel cover with a
/// favorite star badge, title, artist, downloaded cue and duration. Keeps the same context menu
/// actions and tap-to-play behaviour as the shared `SongRow` used before.
struct PixelSearchSongRow: View {
    let song: DisplayableSong
    let isFavorite: Bool
    let onTap: () -> Void
    let onAddToPlaylist: ((DisplayableSong) -> Void)?

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    private var isOnline: Bool { container?.serverState.isOnline == true }
    private var isCurrentTrack: Bool { container?.playerState.currentTrack?.id == song.id }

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
        let accent2 = Color(pixelHex: palette.accent2)

        return HStack(spacing: 10) {
            PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topLeading) {
                    if isFavorite {
                        PixelIcon(.star, size: 14, color: accent2)
                            .padding(1)
                    }
                }

            VStack(alignment: .leading, spacing: 1) {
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

            if song.isDownloaded {
                PixelIcon(.downloadDone, size: 20, color: dim)
                    .opacity(0.65)
            }

            if song.duration > 0 {
                Text(verbatim: Duration.seconds(song.duration).formatted(.time(pattern: .minuteSecond)))
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minHeight: 60, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Clear history confirmation

/// Pixel-styled confirmation dialog for clearing search history (prototype `.alert`): dimmed
/// backdrop, bracketed checkered panel, title, message and Cancel / Clear buttons. The clear
/// runs only on confirm; Cancel leaves the history intact.
struct PixelSearchClearHistoryAlert: View {
    let onCancel: () -> Void
    let onClear: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let grid = Color(pixelHex: palette.grid)

        ZStack {
            Color(pixelHex: palette.bg)
                .opacity(0.8)
                .ignoresSafeArea()

            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Text("Clear search history?")
                            .pixelFont(.body)
                            .foregroundStyle(text)
                            .multilineTextAlignment(.center)
                            .padding(.bottom, 8)

                        Text("This will remove all your recent searches. This action cannot be undone.")
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .padding(.bottom, 14)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 16)

                    VStack(spacing: 0) {
                        PixelDivider()
                        HStack(spacing: 0) {
                            Button(action: onCancel) {
                                Text("Cancel")
                                    .pixelFont(.body)
                                    .foregroundStyle(accent)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Rectangle()
                                .fill(grid)
                                .frame(width: 2, height: 44)

                            Button(action: onClear) {
                                Text("Clear")
                                    .pixelFont(.body)
                                    .foregroundStyle(accent2)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
            }
            .pixelBrackets()
            .pixelReadableWidth(420)
            .padding(.horizontal, 32)
        }
    }
}
