// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import Foundation
import OSLog
import SwiftSonic
import SwiftUI

// MARK: - Empty state

/// Pixel-styled empty/error state for the artist detail screen (prototype `.empty-state`):
/// icon, title with the accent2 drop shadow, subtitle and an optional pixel Retry button.
struct PixelArtistDetailEmptyState: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    var action: EmptyStateView.Action? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(spacing: 0) {
            PixelIcon(icon, size: 64, color: dim.opacity(0.55))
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
            }

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
                    .padding(.top, 20)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 90)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Skeleton

/// Checkered `PixelPanel` placeholder block (prototype `.sk-block`).
struct PixelArtistDetailSkeletonBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat? = nil
    var square: Bool = false

    var body: some View {
        PixelPanel(padding: 0) {
            if square {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
            } else if let width {
                Color.clear
                    .frame(width: width, height: height ?? 13)
            } else {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: height ?? 13)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Centered pixel skeleton shown while the artist biography loads.
struct PixelArtistDetailBioSkeleton: View {
    var body: some View {
        VStack(spacing: 6) {
            PixelArtistDetailSkeletonBlock(height: 15)
            PixelArtistDetailSkeletonBlock(height: 15)
            PixelArtistDetailSkeletonBlock(height: 15)
            PixelArtistDetailSkeletonBlock(width: 200, height: 15)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .allowsHitTesting(false)
    }
}

// MARK: - Biography

/// Pixel biography clamped to three lines with Show more / Show less and the Last.fm link
/// (prototype `.bio-text` + `.bio-links`).
struct PixelArtistDetailBioView: View {
    let bio: String
    let lastFmURL: URL?
    var onExpandedChange: (Bool) -> Void = { _ in }

    @State private var expanded = false
    @Environment(\.openURL) private var openURL

    /// Only offer the toggle when there is enough text to overflow three lines.
    private var isLong: Bool { bio.count > 140 }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)
        let bioLineLimit: Int? = expanded ? nil : 3

        return VStack(spacing: 4) {
            Text(bio)
                .pixelFont(.label)
                .foregroundStyle(text.opacity(0.88))
                .multilineTextAlignment(.center)
                .lineLimit(bioLineLimit)
                .lineSpacing(1)
                .shadow(color: Color.black.opacity(0.6), radius: 0, x: 1, y: 1)

            HStack(spacing: 14) {
                if isLong {
                    Button(expanded ? "Show less" : "Show more") {
                        let willExpand = !expanded
                        // Freeze the collapsed baseline BEFORE the layout grows, so the top inset stays put.
                        onExpandedChange(willExpand)
                        withAnimation(.easeInOut(duration: 0.3)) { expanded = willExpand }
                    }
                    .pixelFont(.label)
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                }

                if let lastFmURL {
                    Button {
                        openURL(lastFmURL)
                    } label: {
                        HStack(spacing: 3) {
                            Text("Last.fm")
                                .pixelFont(.label)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Hero action button style

/// 64-pt pixel play button for the artist hero (prototype `.play-btn`): accent fill, `hi`
/// inner bevel and a 2-point pressed shift.
struct PixelArtistDetailHeroPlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let hi = Color(pixelHex: palette.hi)
        let background = Color(pixelHex: palette.bg)

        return configuration.label
            .foregroundStyle(background)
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

// MARK: - Track row

/// Pixel track row for Top Songs and Liked Songs (prototype `.song-row`): 44-pt pixel cover,
/// title (and optional artist), favorite star badge, now-playing equalizer, download cue and
/// duration. Keeps the shared `SongRow` context menu and preview.
struct PixelArtistDetailTrackRow: View {
    let song: DisplayableSong
    var showArtist: Bool = false
    var isFavorite: Bool = false

    @Environment(\.appContainer) private var container
    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    private var isOnline: Bool { container?.serverState.isOnline == true }
    private var isCurrentTrack: Bool { container?.playerState.currentTrack?.id == song.id }
    private var isPlaying: Bool { container?.playerState.playbackState == .playing }

    private var durationText: String {
        Duration.seconds(max(song.duration, 0)).formatted(.time(pattern: .minuteSecond))
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)
        let background = Color(pixelHex: palette.bg)

        return HStack(spacing: 10) {
            ZStack {
                PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                    .frame(width: 44, height: 44)
                if isCurrentTrack {
                    Rectangle()
                        .fill(background.opacity(0.66))
                    StepEqualizer(isActive: isPlaying)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(PixelClippedRectangle())
            .overlay(alignment: .topLeading) {
                if isFavorite {
                    PixelIcon(.star, size: 16, color: accent2)
                        .padding(1)
                        .background(background)
                        .allowsHitTesting(false)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: song.title)
                    .pixelFont(.body)
                    .foregroundStyle(isCurrentTrack ? accent2 : text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if showArtist, let artistName = song.artist, !artistName.isEmpty {
                    Text(verbatim: artistName)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if song.isDownloaded {
                    PixelIcon(.downloadDone, size: 20, color: dim.opacity(0.65))
                }
                if song.duration > 0 {
                    Text(verbatim: durationText)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 2)
        .frame(minHeight: 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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
}

// MARK: - Feature strip card

/// Checkered strip card used by Latest Release and Made For You (prototype `.strip`): 88-pt
/// pixel cover, optional kicker, title, subtitle and trailing chevron.
struct PixelArtistDetailStripCard: View {
    let coverArtId: String
    let kicker: Text?
    let title: Text
    let subtitle: Text
    var showsChevron: Bool = false

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return PixelPanel(padding: 10) {
            HStack(spacing: 12) {
                PixelCoverArt(coverArtId: coverArtId)
                    .frame(width: 88, height: 88)

                VStack(alignment: .leading, spacing: 2) {
                    if let kicker {
                        kicker
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .lineLimit(1)
                    }
                    title
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                    subtitle
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if showsChevron {
                    PixelIcon(.chevronRight, size: 24, color: dim)
                }
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Album sort menu

/// Pixel-styled album sort control (prototype `.sec-btn`): `sort` icon in accent toggling the
/// pixel dropdown panel presented by `ArtistDetailView` (`PixelAlbumSortMenuPanel`).
struct PixelArtistDetailAlbumSortMenu: View {
    @Binding var sort: AlbumSort
    @Binding var isPresented: Bool
    @Binding var anchorFrame: CGRect

    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)

        return Button {
            isPresented.toggle()
        } label: {
            PixelIcon(.sort, size: 24, color: accent)
                .frame(width: 34, height: 34)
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

// MARK: - Album cell

/// Pixel album cell for the artist discography (prototype `.album-cell`): pixel cover, title and
/// year, either filling a grid column or fixed at 160 pt in the horizontal two-row layout.
struct PixelArtistDetailAlbumCell: View {
    let album: AlbumID3
    let isGrid: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if isGrid {
                    PixelCoverArt(coverArtId: album.coverArt ?? album.id)
                        .aspectRatio(1, contentMode: .fit)
                } else {
                    PixelCoverArt(coverArtId: album.coverArt ?? album.id)
                        .frame(width: 160, height: 160)
                }
            }

            Text(album.name)
                .pixelFont(.label)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.top, 4)

            if let year = album.year {
                Text(verbatim: "\(year)")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .padding(.top, 1)
            }
        }
        .frame(width: isGrid ? nil : 160, alignment: .leading)
        .frame(maxWidth: isGrid ? .infinity : nil, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Similar artist cell

/// Pixel similar-artist cell (prototype `.sim-cell`): 64-pt circular pixelated avatar (or the
/// external image / initials placeholder) and two-line pixel name. Keeps the in-library link and
/// out-of-library tap behaviour of `SimilarArtistCell`.
struct PixelArtistDetailSimilarCell: View {
    let recommendation: SimilarArtistRecommendation
    let externalImageURL: URL?
    let onOutOfLibraryTap: () -> Void

    var body: some View {
        if recommendation.inLibrary {
            cellContent
        } else {
            Button(action: onOutOfLibraryTap) {
                cellContent
            }
            .buttonStyle(.plain)
        }
    }

    private var cellContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)

        return VStack(spacing: 4) {
            Group {
                if recommendation.inLibrary, let coverArt = recommendation.coverArt {
                    PixelCoverArt(coverArtId: coverArt)
                        .frame(width: 64, height: 64)
                        .clipShape(Circle())
                } else {
                    ExternalCoverView(url: externalImageURL) {
                        ArtistPlaceholderView(name: recommendation.name, size: 64)
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(line, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(width: 64, height: 64)

            Text(recommendation.name)
                .pixelFont(.caption)
                .foregroundStyle(text)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Out-of-library artist sheet

/// Pixel-styled out-of-library artist sheet (prototype `.sheet`): title + Done header, circular
/// avatar, artist name, "Not in your library" note and the external provider links.
struct PixelArtistDetailOutOfLibrarySheet: View {
    let artist: SimilarArtistRecommendation
    let imageURL: URL?
    let providers: [ExternalReleaseProvider]

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let line = Color(pixelHex: palette.line)

        return ZStack {
            PixelGridBackground()

            ScrollView {
                VStack(spacing: LoBitSpacing.l) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(artist.name)
                            .pixelFont(.body)
                            .foregroundStyle(text)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                        Button {
                            dismiss()
                        } label: {
                            Text("Done")
                                .pixelFont(.body)
                                .foregroundStyle(accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Done")
                    }

                    ExternalCoverView(url: imageURL) {
                        ArtistPlaceholderView(name: artist.name, size: 120)
                    }
                    .frame(width: 120, height: 120)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(line, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(0.4), radius: 0, x: 4, y: 4)
                    .padding(.top, 8)

                    VStack(spacing: 4) {
                        Text(artist.name)
                            .pixelFont(.title)
                            .foregroundStyle(text)
                            .multilineTextAlignment(.center)
                        Text("Not in your library")
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                    }

                    externalLinksSection
                }
                .padding(.horizontal, LoBitSpacing.l)
                .padding(.top, 14)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity)
                .pixelReadableWidth()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var externalLinksSection: some View {
        VStack(spacing: 8) {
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
        .padding(.top, 6)
    }

    private func externalLinkButton(title: LocalizedStringKey, url: URL, secondary: Bool) -> some View {
        Button {
            ExternalLinkOpener.open(url)
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
            }
        }
        .buttonStyle(PixelArtistDetailLinkButtonStyle(secondary: secondary))
    }
}

/// Outlined pixel external-link button style (prototype `.ext-link` / `.ext-link.secondary`).
struct PixelArtistDetailLinkButtonStyle: ButtonStyle {
    let secondary: Bool

    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)
        let foreground = secondary ? text : accent
        let background = secondary ? text.opacity(0.05) : accent.opacity(0.1)
        let border = secondary ? line : accent

        return configuration.label
            .pixelFont(.body)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background {
                PixelClippedRectangle(cut: 4)
                    .fill(background)
            }
            .overlay {
                PixelClippedRectangle(cut: 4)
                    .stroke(border, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
            .clipShape(PixelClippedRectangle(cut: 4))
            .offset(y: configuration.isPressed ? 2 : 0)
    }
}

#endif
