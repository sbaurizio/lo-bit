// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftData
import SwiftSonic
import SwiftUI

/// Media row of the player: pilot panel on the left and cover, equalizer and telemetry column on
/// the right. Without a pilot the cover stands alone, larger and centred; the swap setting mirrors
/// the pilot and cover columns. In cover-first layout the cover takes the large square card and the
/// pilot moves to a narrow instrument rail sized to the cover height.
struct PixelMediaRow: View {
    let playerState: PlayerState
    let coverImage: CGImage?
    let availableWidth: CGFloat

    var body: some View {
        let store = ThemeStore.shared
        let isPlaying = playerState.playbackState == .playing || playerState.playbackState == .loading
        let panelWidth = max(120, min(200, availableWidth - 154))
        let largeCoverSide = min(availableWidth, 256)
        let pilotPanel = PixelPilotPanel(isPlaying: isPlaying, width: panelWidth)
        let coverColumn = VStack(spacing: 10) {
            coverArtwork(side: 144)
            PixelEqualizerPanel(isPlaying: isPlaying, width: 144)
            PixelStatusPanel(isPlaying: isPlaying)
        }
        .frame(width: 144)

        if !store.showsPilot {
            VStack(spacing: 10) {
                coverArtwork(side: largeCoverSide)
                PixelEqualizerPanel(isPlaying: isPlaying, width: largeCoverSide)
            }
            .frame(maxWidth: .infinity)
        } else if store.playerCoverFirst {
            coverFirstRow(store: store, isPlaying: isPlaying)
        } else {
            HStack(alignment: .top, spacing: 10) {
                if store.pilotOnLeft {
                    pilotPanel
                    coverColumn
                } else {
                    coverColumn
                    pilotPanel
                }
            }
        }
    }

    /// Option C of prototype 16: square cover card in the large slot and a 104-pt instrument rail
    /// (mini pilot card, equalizer, compact telemetry) sized to the cover height.
    private func coverFirstRow(store: ThemeStore, isPlaying: Bool) -> some View {
        let railWidth = PixelInstrumentRail.width
        let gap: CGFloat = 10
        let coverSide = max(availableWidth - railWidth - gap, 0)
        let railHeight = max(coverSide, PixelInstrumentRail.minimumHeight)
        let cover = coverCard(side: coverSide)
        let rail = PixelInstrumentRail(isPlaying: isPlaying, height: railHeight)

        return HStack(alignment: .top, spacing: gap) {
            if store.pilotOnLeft {
                rail
                cover
            } else {
                cover
                rail
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func coverArtwork(side: CGFloat) -> some View {
        PixelatedImage(cgImage: coverImage, respectsOriginalCovers: true)
            .frame(width: side, height: side)
            .overlay(HoloBand())
            .pixelBrackets()
    }

    /// Cover-first cover card: checkered pixel frame, clipped corners, brackets and holo band
    /// (prototype `.cover-card.pbox.brackets`).
    private func coverCard(side: CGFloat) -> some View {
        PixelPanel(padding: 0) {
            PixelatedImage(cgImage: coverImage, respectsOriginalCovers: true)
                .frame(width: side, height: side)
                .overlay(HoloBand())
        }
        .frame(width: side, height: side)
        .pixelBrackets()
    }
}

/// Mini pilot card of the cover-first instrument rail (prototype `.pilot.mini`): 104 pt wide,
/// pilot name and activity dot header, and the sprite at its native 95×127 pt size (1 sprite pixel
/// = 1 pt, no fractional resampling). Reused by the Pilot screen preview.
struct PixelMiniPilotCard: View {
    let isPlaying: Bool

    var body: some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        PixelPanel(padding: 0) {
            VStack(spacing: 2) {
                HStack(spacing: 0) {
                    Text(verbatim: store.pilotDisplayName)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .textCase(.uppercase)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(verbatim: isPlaying ? "●" : "○")
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                }
                .padding(.horizontal, 1)

                PilotPortrait(isActive: isPlaying)
                    .frame(width: 95, height: 127)
            }
            .padding(.top, 2)
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity)
        }
        .frame(width: 104)
    }
}

/// Instrument rail of the cover-first layout (prototype `.media.c .rail`): 104 pt wide with
/// 4-pt gaps, holding the mini pilot card, the equalizer strip and the compact telemetry panel.
private struct PixelInstrumentRail: View {
    static let width: CGFloat = 104
    /// 153 (pilot card) + 4 + 28 (equalizer) + 4 + 55 (telemetry) = 244.
    static let minimumHeight: CGFloat = 244

    let isPlaying: Bool
    let height: CGFloat

    var body: some View {
        VStack(spacing: 4) {
            PixelMiniPilotCard(isPlaying: isPlaying)
            PixelEqualizerPanel(isPlaying: isPlaying, width: Self.width)
            PixelRailTelemetryPanel(isPlaying: isPlaying)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: Self.width, height: max(height, Self.minimumHeight), alignment: .top)
    }
}

/// Compact 3-line telemetry of the cover-first rail (prototype `.rail-tel`): PILOT name, SYNC
/// value and LINK dot, filling the rest of the rail below the equalizer.
private struct PixelRailTelemetryPanel: View {
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let accent2 = Color(pixelHex: palette.accent2)
        let live = isPlaying && !store.reduceMotion && !systemReduceMotion

        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
            let syncValue = live ? "\(94 + ((tick % 5) + 5) % 5)%" : "--"
            let linkDot = isPlaying ? "●" : "○"

            PixelPanel(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(verbatim: "PILOT")
                            .foregroundStyle(dim)
                        Text(verbatim: store.pilotDisplayName)
                            .foregroundStyle(text)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Text(verbatim: "SYNC")
                            .foregroundStyle(dim)
                        Text(verbatim: syncValue)
                            .foregroundStyle(accent2)
                    }
                    HStack(spacing: 4) {
                        Text(verbatim: "LINK")
                            .foregroundStyle(dim)
                        Text(verbatim: linkDot)
                            .foregroundStyle(accent2)
                    }
                }
                .pixelFont(.caption)
                .textCase(.uppercase)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
                .padding(.horizontal, 5)
                .frame(minHeight: 55, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct PixelPilotPanel: View {
    let isPlaying: Bool
    let width: CGFloat

    var body: some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        PixelPanel(padding: 5) {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Text(verbatim: store.pilotDisplayName)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .textCase(.uppercase)
                    Spacer(minLength: 0)
                    Text(verbatim: isPlaying ? "●" : "○")
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                }
                .padding(.horizontal, 5)
                .padding(.top, 3)

                PilotPortrait(isActive: isPlaying)
                    .frame(
                        width: max(width - 10, 0),
                        height: max(width - 10, 0) * 127.0 / 95.0
                    )
            }
        }
        .frame(width: width)
    }
}

private struct PixelEqualizerPanel: View {
    let isPlaying: Bool
    let width: CGFloat

    @Environment(\.appContainer) private var container
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private static let barCount = 12

    var body: some View {
        let store = ThemeStore.shared
        let accent = Color(pixelHex: store.palette.accent)
        let live = isPlaying && !store.reduceMotion && !systemReduceMotion
        // Read the observed levels in the body so updates only re-render this panel.
        let audioLevels = container?.audioLevels
        let measuredBands = audioLevels?.bands ?? []
        let hasMeasuredBands = audioLevels?.isLive == true && measuredBands.count == Self.barCount

        PixelPanel(padding: 4) {
            if live && hasMeasuredBands {
                bars(tick: 0, live: true, usesMeasured: true, bands: measuredBands, accent: accent)
            } else {
                TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                    let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
                    bars(tick: tick, live: live, usesMeasured: false, bands: measuredBands, accent: accent)
                }
            }
        }
        .frame(width: width, height: 28)
    }

    private func bars(tick: Int, live: Bool, usesMeasured: Bool, bands: [Float], accent: Color) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<Self.barCount, id: \.self) { index in
                let level = barLevel(
                    index: index,
                    tick: tick,
                    live: live,
                    usesMeasured: usesMeasured,
                    bands: bands
                )
                Rectangle()
                    .fill(accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: CGFloat(min(20, 3 * level)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 20, alignment: .bottom)
    }

    private func barLevel(index: Int, tick: Int, live: Bool, usesMeasured: Bool, bands: [Float]) -> Int {
        guard live else { return 1 }
        if usesMeasured {
            let clamped = min(max(bands[index], 0), 1)
            return 1 + Int(clamped * 6.999)
        }
        return 1 + ((index * 5 + tick * (index % 3 + 2)) % 7)
    }
}

private struct PixelStatusPanel: View {
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let accent2 = Color(pixelHex: palette.accent2)
        let live = isPlaying && !store.reduceMotion && !systemReduceMotion

        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
            let syncValue = live ? "\(94 + ((tick % 5) + 5) % 5)%" : "--"
            let linkDot = isPlaying ? "●" : "○"

            PixelPanel(padding: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "PILOT")
                        .foregroundStyle(dim)
                    Text(verbatim: store.pilotDisplayName)
                        .foregroundStyle(text)
                    HStack(spacing: 4) {
                        Text(verbatim: "SYNC")
                            .foregroundStyle(dim)
                        Text(verbatim: syncValue)
                            .foregroundStyle(accent2)
                    }
                    HStack(spacing: 4) {
                        Text(verbatim: "LINK")
                            .foregroundStyle(dim)
                        Text(verbatim: linkDot)
                            .foregroundStyle(accent2)
                    }
                }
                .pixelFont(.label)
                .textCase(.uppercase)
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .padding(.horizontal, 10)
            }
        }
    }
}

/// Track title, artist, album and the favourite button (its own SwiftData query).
struct PixelTrackBlock: View {
    let playerState: PlayerState
    let container: AppContainer?
    /// Opens the playing track's artist / album page (closing the player). Nil leaves the line as
    /// plain text, e.g. when the track has nothing to open.
    var onArtistTap: (() -> Void)? = nil
    var onAlbumTap: (() -> Void)? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let dim = Color(pixelHex: palette.dim)
        let track = playerState.currentTrack
        let trackId = track?.id ?? ""

        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(playerState.isLiveStream ? (playerState.currentRadio?.name ?? "") : (track?.title ?? ""))
                    .pixelFont(.title)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .shadow(color: accent2, radius: 0, x: 2, y: 2)

                if playerState.isLiveStream {
                    Text(verbatim: "LIVE")
                        .pixelFont(.body)
                        .foregroundStyle(accent)
                } else {
                    if let artist = track?.artist, !artist.isEmpty {
                        tappableLine(action: onArtistTap, hint: "Opens the artist") {
                            Text(artist)
                                .pixelFont(.body)
                                .foregroundStyle(accent)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    if let album = track?.albumName, !album.isEmpty {
                        tappableLine(action: onAlbumTap, hint: "Opens the album") {
                            Text(album)
                                .pixelFont(.label)
                                .foregroundStyle(dim)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !playerState.isLiveStream {
                PixelFavoriteButton(
                    playerState: playerState,
                    container: container,
                    textColor: text,
                    accent2Color: accent2
                )
                .id(trackId)
            }
        }
    }

    /// A plain button around the line when there is somewhere to go, so the text keeps its look.
    @ViewBuilder
    private func tappableLine<Label: View>(
        action: (() -> Void)?,
        hint: LocalizedStringKey,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if let action {
            Button(action: action) {
                label().contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(hint))
        } else {
            label()
        }
    }
}

private struct PixelFavoriteButton: View {
    let playerState: PlayerState
    let container: AppContainer?
    let textColor: Color
    let accent2Color: Color

    @Query private var favoriteMatches: [FavoriteRecord]

    init(
        playerState: PlayerState,
        container: AppContainer?,
        textColor: Color,
        accent2Color: Color
    ) {
        self.playerState = playerState
        self.container = container
        self.textColor = textColor
        self.accent2Color = accent2Color
        let cid = "song:\(playerState.currentTrack?.id ?? "")"
        _favoriteMatches = Query(filter: #Predicate<FavoriteRecord> { $0.id == cid })
    }

    private var isFavorite: Bool { !favoriteMatches.isEmpty }
    private var isOnline: Bool { container?.serverState.isOnline == true }

    var body: some View {
        Button {
            HapticFeedback.light.trigger()
            let fav = isFavorite
            let songId = playerState.currentTrack?.id ?? ""
            Task {
                if fav {
                    try? await container?.favoritesService.unstar(itemType: .song, itemId: songId)
                } else {
                    try? await container?.favoritesService.star(itemType: .song, itemId: songId)
                }
            }
        } label: {
            PixelIcon(.heart, size: 32, color: isFavorite ? accent2Color : textColor)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOnline)
        .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
    }
}
