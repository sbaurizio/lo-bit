// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftSonic
import SwiftUI

/// Segmented seek bar with drag-to-seek and +/- 5 s accessibility adjustment.
struct PixelScrubberSection: View {
    let playerState: PlayerState
    let playerService: (any PlayerServiceProtocol)?

    @State private var draggingPosition: TimeInterval? = nil
    @State private var seekOverride: TimeInterval? = nil
    @State private var seekTask: Task<Void, Never>? = nil

    private var effectiveDuration: TimeInterval {
        playerState.duration > 0 ? playerState.duration : (playerState.currentTrack?.duration ?? 1)
    }

    private var shownPosition: TimeInterval {
        draggingPosition ?? seekOverride ?? playerState.position
    }

    private var shownFraction: Double {
        let duration = effectiveDuration
        guard duration > 0 else { return 0 }
        return min(max(shownPosition / duration, 0), 1)
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)
        let duration = effectiveDuration

        VStack(spacing: 6) {
            GeometryReader { geometry in
                let width = geometry.size.width
                PixelSegmentBar(value: shownFraction)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                guard playerState.isPlaybackAvailable, width > 0 else { return }
                                if draggingPosition == nil {
                                    seekTask?.cancel()
                                    seekTask = nil
                                    seekOverride = nil
                                    HapticFeedback.light.trigger()
                                }
                                let ratio = max(0, min(1, gesture.location.x / width))
                                draggingPosition = effectiveDuration * ratio
                            }
                            .onEnded { _ in
                                guard playerState.isPlaybackAvailable, let target = draggingPosition else {
                                    draggingPosition = nil
                                    return
                                }
                                draggingPosition = nil
                                beginSeek(to: target)
                            }
                    )
            }
            .frame(height: 12)

            HStack(spacing: 0) {
                Text(Duration.seconds(max(shownPosition, 0)).formatted(.time(pattern: .minuteSecond)))
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                Spacer(minLength: 4)
                Text(Duration.seconds(max(duration, 0)).formatted(.time(pattern: .minuteSecond)))
                    .pixelFont(.label)
                    .foregroundStyle(dim)
            }
            .overlay {
                if let format = playerState.currentSourceFormat ?? playerState.currentTrack?.audioFormat, !format.isEmpty {
                    Text(format.uppercased())
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue(Duration.seconds(max(shownPosition, 0)).formatted(.time(pattern: .minuteSecond)))
        .accessibilityAdjustableAction { direction in
            guard playerState.isPlaybackAvailable else { return }
            let base = draggingPosition ?? seekOverride ?? playerState.position
            switch direction {
            case .increment:
                beginSeek(to: min(base + 5, effectiveDuration))
            case .decrement:
                beginSeek(to: max(base - 5, 0))
            @unknown default:
                break
            }
        }
        .disabled(!playerState.isPlaybackAvailable)
        .opacity(playerState.isPlaybackAvailable ? 1 : 0.4)
        .onChange(of: playerState.currentTrack?.id) { _, _ in
            seekTask?.cancel()
            seekTask = nil
            seekOverride = nil
            draggingPosition = nil
        }
        .onDisappear {
            seekTask?.cancel()
        }
    }

    private func beginSeek(to target: TimeInterval) {
        seekTask?.cancel()
        let clamped = max(0, target)
        seekOverride = clamped
        let service = playerService
        let state = playerState
        seekTask = Task {
            await service?.seek(to: clamped)
            let deadline = Date().addingTimeInterval(1.5)
            while !Task.isCancelled {
                if abs(state.position - clamped) < 0.75 { break }
                if Date() >= deadline { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            seekOverride = nil
        }
    }
}

/// Shuffle, previous, play/pause, next and repeat controls.
struct PixelPlaybackControls: View {
    let playerState: PlayerState
    let playerService: (any PlayerServiceProtocol)?

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let text = Color(pixelHex: palette.text)
        let background = Color(pixelHex: palette.bg)
        let isLive = playerState.isLiveStream
        // Loading (e.g. right after next/previous) counts as playing, so the icon and Anna do not flicker.
        let isPlaying = playerState.playbackState == .playing || playerState.playbackState == .loading

        HStack(spacing: 0) {
            if isLive {
                Spacer(minLength: 0)
            } else {
                Button {
                    HapticFeedback.light.trigger()
                    Task { await playerService?.toggleShuffle() }
                } label: {
                    PixelIcon(.shuffle, size: 32, color: playerState.isShuffled ? accent2 : text)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shuffle")

                Spacer(minLength: 0)

                Button {
                    HapticFeedback.light.trigger()
                    Task { try? await playerService?.skipToPrevious() }
                } label: {
                    PixelIcon(.prev, size: 32, color: text)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!playerState.isPlaybackAvailable)
                .accessibilityLabel("Previous")

                Spacer(minLength: 0)
            }

            Button {
                HapticFeedback.medium.trigger()
                Task {
                    // The origin tag only labels audio-session diagnostic lines.
                    await PlaybackCommandOrigin.$current.withValue(.ui) {
                        if playerState.playbackState == .playing {
                            await playerService?.pause()
                        } else {
                            await playerService?.resume()
                        }
                    }
                }
            } label: {
                PixelIcon(isPlaying ? .pause : .play, size: 48, color: background)
            }
            .buttonStyle(.pixelPlay)
            .disabled(!playerState.isPlaybackAvailable)
            .opacity(playerState.isPlaybackAvailable ? 1 : 0.4)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")

            if isLive {
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)

                Button {
                    HapticFeedback.light.trigger()
                    Task { try? await playerService?.skipToNext() }
                } label: {
                    PixelIcon(.next, size: 32, color: text)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!playerState.isPlaybackAvailable)
                .accessibilityLabel("Next")

                Spacer(minLength: 0)

                Button {
                    HapticFeedback.light.trigger()
                    Task { await playerService?.setRepeatMode(playerState.repeatMode.next) }
                } label: {
                    PixelIcon(.`repeat`, size: 32, color: playerState.repeatMode != .off ? accent2 : text)
                        .overlay(alignment: .bottomTrailing) {
                            if playerState.repeatMode == .one {
                                // A filled badge pushed off the icon's corner, so the "1" reads apart from the arrows.
                                Text(verbatim: "1")
                                    .pixelFont(.caption)
                                    .foregroundStyle(background)
                                    .padding(.horizontal, 3)
                                    .background(accent2)
                                    .offset(x: 10, y: 8)
                            }
                        }
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Repeat")
            }
        }
        .padding(4)
    }
}
