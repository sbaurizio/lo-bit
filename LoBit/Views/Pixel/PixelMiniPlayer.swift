// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftSonic
import SwiftUI

/// Pixel-art mini player for iPhone (prototype `.mini`): Anna avatar, track info, play/pause,
/// next, bottom progress line. Same behaviour as `MiniPlayerAccessoryView`.
struct PixelMiniPlayer: View {
    @Binding var showingFullPlayer: Bool
    @Environment(\.appContainer) private var container
    @State private var dragOffset: CGFloat = 0
    @State private var isAnimatingSwipe = false

    private let swipeThreshold: CGFloat = 100
    private let velocityThreshold: CGFloat = 200

    /// Wide-window cap: iPad shows the bar as a phone-width panel centred in the bottom bar area
    /// instead of stretching it across the screen. On iPhone the proposed width is already
    /// narrower, so the flexible frame clamps to the same width as before.
    private static let maximumBarWidth: CGFloat = 600

    /// Anna's face, cropped from the cached still sprite (computed: the cache is main-actor state).
    private var croppedAvatar: CGImage? {
        PilotSpriteCache.faceImage()
    }

    var body: some View {
        if let playerState = container?.playerState {
            playerContent(playerState)
        }
    }

    private func playerContent(_ playerState: PlayerState) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let track = Color(pixelHex: palette.bg2)

        let isLiveStream = playerState.isLiveStream
        let title = isLiveStream ? (playerState.currentRadio?.name ?? "") : (playerState.currentTrack?.title ?? "")
        let artist: String? = isLiveStream ? String(localized: "Live Radio") : playerState.currentTrack?.artist
        // Loading (e.g. right after next/previous) counts as playing for the icon, as in PixelPlayerControls.
        let isPlaying = playerState.playbackState == .playing || playerState.playbackState == .loading
        let isAvailable = playerState.isPlaybackAvailable
        // While the full player covers the mini bar, skip reading position — that read drives the
        // per-tick re-render, and the bar is off-screen so its value can't be seen.
        let progress: Double = {
            guard !showingFullPlayer, playerState.duration > 0 else { return 0 }
            return min(max(playerState.position / playerState.duration, 0), 1)
        }()

        return PixelPanel(padding: 0) {
            HStack(spacing: 0) {
                // Everything but play/pause and next opens the full player: this button fills the panel
                // (margins included) up to the transport buttons, which keep their own taps.
                Button {
                    showingFullPlayer = true
                } label: {
                    HStack(spacing: 10) {
                        miniArtwork(playerState)
                        trackText(title: title, artist: artist, isAvailable: isAvailable, text: text, dim: dim)
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Open player"))
                playPauseButton(playerState, isPlaying: isPlaying, isAvailable: isAvailable, color: text)
                if isAvailable && !isLiveStream {
                    nextButton(color: text)
                }
                Button {
                    showingFullPlayer = true
                } label: {
                    Color.clear
                        .frame(width: 8)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
            .frame(height: 60)
        }
        .overlay(alignment: .bottom) {
            progressLine(fraction: progress, accent: accent, track: track)
                .padding(.horizontal, 2)
                .allowsHitTesting(false)
        }
        .pixelBrackets()
        .frame(maxWidth: Self.maximumBarWidth)
        .offset(x: dragOffset)
        .opacity(1.0 - min(abs(dragOffset) / 200, 0.4))
        .contentShape(Rectangle())
        .gesture(isAvailable && !isLiveStream ? swipeSkipGesture : nil)
        .accessibilityAction(named: Text("Open player")) { showingFullPlayer = true }
        .frame(maxWidth: .infinity)
    }

    private func trackText(title: String, artist: String?, isAvailable: Bool, text: Color, dim: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
            if !isAvailable {
                Text("Reconnect to resume")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            } else if let artist, !artist.isEmpty {
                Text(artist)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var annaAvatar: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)

        return Group {
            if let avatar = croppedAvatar {
                Image(decorative: avatar, scale: 1)
                    .resizable()
                    .interpolation(.none)
            } else {
                Color(pixelHex: palette.bg2)
            }
        }
        .frame(width: 48, height: 48)
        .overlay {
            Rectangle()
                .strokeBorder(line, lineWidth: 2)
        }
        .accessibilityHidden(true)
    }

    /// The current track's cover, or Anna's avatar when a pilot is selected and "Pilot in mini
    /// player" is on. Without a pilot the cover is always shown.
    @ViewBuilder
    private func miniArtwork(_ playerState: PlayerState) -> some View {
        let line = Color(pixelHex: ThemeStore.shared.palette.line)
        if ThemeStore.shared.showsPilot && ThemeStore.shared.miniPlayerShowsPilot {
            annaAvatar
        } else {
            PixelCoverArt(coverArtId: playerState.currentTrack?.coverArtId)
                .frame(width: 48, height: 48)
                .overlay {
                    Rectangle()
                        .strokeBorder(line, lineWidth: 2)
                        .allowsHitTesting(false)
                }
                .accessibilityHidden(true)
        }
    }

    private func progressLine(fraction: Double, accent: Color, track: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(track)
                Rectangle()
                    .fill(accent)
                    .frame(width: geometry.size.width * CGFloat(fraction))
            }
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }

    private func playPauseButton(
        _ playerState: PlayerState,
        isPlaying: Bool,
        isAvailable: Bool,
        color: Color
    ) -> some View {
        Button {
            HapticFeedback.medium.trigger()
            Task {
                // The origin tag only labels audio-session diagnostic lines.
                await PlaybackCommandOrigin.$current.withValue(.ui) {
                    if playerState.playbackState == .playing {
                        await container?.playerService.pause()
                    } else {
                        await container?.playerService.resume()
                    }
                }
            }
        } label: {
            PixelIcon(isPlaying ? .pause : .play, size: 32, color: color)
                .frame(width: 44, height: 60)
                .contentShape(Rectangle())
                .opacity(isAvailable ? 1 : 0.3)
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
    }

    private func nextButton(color: Color) -> some View {
        Button {
            HapticFeedback.light.trigger()
            Task { try? await container?.playerService.skipToNext() }
        } label: {
            PixelIcon(.next, size: 32, color: color)
                .frame(width: 44, height: 60)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip to next")
    }

    private var swipeSkipGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isAnimatingSwipe else { return }
                let h = value.translation.width
                guard abs(h) > abs(value.translation.height) else { return }
                withAnimation(.interactiveSpring()) {
                    dragOffset = h
                }
            }
            .onEnded { value in
                guard !isAnimatingSwipe else { return }
                let h = value.translation.width
                let velocity = value.velocity.width
                guard abs(h) > abs(value.translation.height) else {
                    bounceback()
                    return
                }

                let triggeredNext = h < -swipeThreshold || velocity < -velocityThreshold
                let triggeredPrev = h > swipeThreshold || velocity > velocityThreshold

                if triggeredNext || triggeredPrev {
                    commitSwipe(goNext: triggeredNext)
                } else {
                    bounceback()
                }
            }
    }

    private func commitSwipe(goNext: Bool) {
        isAnimatingSwipe = true
        HapticFeedback.medium.trigger()

        let exitOffset: CGFloat = goNext ? -300 : 300
        withAnimation(.easeIn(duration: 0.18)) {
            dragOffset = exitOffset
        }

        Task {
            if goNext {
                try? await container?.playerService.skipToNext()
            } else {
                try? await container?.playerService.skipToPrevious()
            }

            let entryOffset: CGFloat = goNext ? 300 : -300
            await MainActor.run {
                dragOffset = entryOffset
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    dragOffset = 0
                }
                isAnimatingSwipe = false
            }
        }
    }

    private func bounceback() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            dragOffset = 0
        }
    }
}
