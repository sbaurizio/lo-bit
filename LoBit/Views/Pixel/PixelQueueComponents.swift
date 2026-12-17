// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Mode toggle (Shuffle / Repeat / Endless)

/// One of the three 74-pt mode controls above Up Next (prototype `.ctrl`): icon, label and value
/// inside a checkered `PixelPanel`, filled `accent` when on.
struct PixelQueueModeButton: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    let value: LocalizedStringKey
    let isOn: Bool
    let showsOneBadge: Bool
    let action: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let foreground = Color(pixelHex: isOn ? palette.bg : palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        Button(action: action) {
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    PixelIcon(icon, size: 32, color: foreground)
                        .overlay(alignment: .bottomTrailing) {
                            if showsOneBadge {
                                Text(verbatim: "1")
                                    .pixelFont(.caption)
                                    .foregroundStyle(Color(pixelHex: palette.bg))
                                    .padding(.horizontal, 3)
                                    .background(accent2)
                                    .offset(x: 8, y: 2)
                            }
                        }
                    Text(title)
                        .pixelFont(.label)
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                    Text(value)
                        .pixelFont(.caption)
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                }
                .textCase(.uppercase)
                .frame(maxWidth: .infinity)
                .frame(height: 74)
                .background {
                    if isOn {
                        Color(pixelHex: palette.accent)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
    }
}

// MARK: - Now Playing

/// Bracketed panel at the top of the queue: the current track's 48-pt cover, "Now Playing" kicker
/// with the stepped equalizer, title and artist.
struct PixelQueueNowPlayingPanel: View {
    let song: DisplayableSong
    let isPlaying: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        PixelPanel(padding: 10) {
            HStack(spacing: 12) {
                PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text("Now Playing")
                            .pixelFont(.label)
                            .foregroundStyle(accent)
                            .textCase(.uppercase)
                            .lineLimit(1)
                        StepEqualizer(isActive: isPlaying)
                        Spacer(minLength: 0)
                    }
                    Text(song.title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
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
            }
        }
        .pixelBrackets()
    }
}

// MARK: - Up Next row

/// One row of the Up Next list (prototype `.q-row`): 40-pt pixel cover, title, artist, duration
/// and the trailing dim grip. Tapping opens the track actions; the parent List owns reorder and swipe.
struct PixelQueueUpNextRow: View {
    let song: DisplayableSong
    let showsDivider: Bool
    let onTap: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                    .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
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

                Text(verbatim: durationText)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)

                PixelIcon(.grip, size: 16, color: dim)
                    .frame(width: 28, height: 40)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 62)

            if showsDivider {
                PixelDivider()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }

    private var durationText: String {
        Duration.seconds(max(song.duration, 0)).formatted(.time(pattern: .minuteSecond))
    }
}

// MARK: - Smart Shuffle panel

/// Checkered panel introducing Smart Shuffle with Anna's mini avatar and a pixel button that
/// toggles the mode through the same control as the player menu.
struct PixelQueueSmartShufflePanel: View {
    let isActive: Bool
    let autoAddedCount: Int
    let onToggle: () -> Void

    /// Anna's face, cropped from the cached still sprite (same crop as the mini player).
    private var croppedAvatar: CGImage? {
        PilotSpriteCache
            .image(blink: false, sing: false, glow: false)?
            .cropping(to: CGRect(x: 22, y: 38, width: 40, height: 40))
    }

    private var autoAddedText: LocalizedStringKey {
        if autoAddedCount == 1 {
            return "1 track added automatically by Endless."
        }
        return "\(autoAddedCount) tracks added automatically by Endless."
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let bg = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)

        PixelPanel(padding: 10) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Group {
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

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Anna keeps the music going: similar tracks are added when the queue runs out.")
                            .pixelFont(.label)
                            .foregroundStyle(text)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(1)
                        if autoAddedCount > 0 {
                            Text(autoAddedText)
                                .pixelFont(.caption)
                                .foregroundStyle(dim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button(action: onToggle) {
                    HStack(spacing: 8) {
                        PixelIcon(.sparkles, size: 16, color: isActive ? bg : accent)
                        Text(isActive ? "Exit Smart Shuffle" : "Start Smart Shuffle")
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PixelButtonStyle(kind: isActive ? .primary : .secondary))
                .accessibilityLabel(isActive ? "Exit Smart Shuffle" : "Start Smart Shuffle")
            }
        }
    }
}

// MARK: - Toast

/// Floating pixel toast used for removal feedback: message plus an optional Undo button.
struct PixelQueueToastView: View {
    let message: LocalizedStringKey
    let showsUndo: Bool
    let onUndo: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent2 = Color(pixelHex: palette.accent2)

        PixelPanel(padding: 0) {
            HStack(spacing: 10) {
                Text(message)
                    .pixelFont(.label)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)

                if showsUndo {
                    Button(action: onUndo) {
                        Text("Undo")
                            .pixelFont(.label)
                            .foregroundStyle(accent2)
                            .textCase(.uppercase)
                            .padding(.horizontal, 8)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Undo")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .frame(minHeight: 48)
        }
        .pixelBrackets()
    }
}

// MARK: - Empty state

/// Empty-queue state (prototype phone 2): Anna in a bracketed panel, title and hint.
struct PixelQueueEmptyState: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: 0) {
            if ThemeStore.shared.showsPilot {
                PixelPanel(padding: 6) {
                    PilotPortrait(isActive: false)
                        .frame(width: 160, height: 160 * 127.0 / 95.0)
                }
                .pixelBrackets()
                .padding(.bottom, 18)
            }

            Text("Queue is empty")
                .pixelFont(.title)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .padding(.bottom, 6)

            Text("Start playing music to see your queue here.")
                .pixelFont(.body)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .padding(.bottom, 24)
    }
}

// MARK: - List row styling

extension View {
    /// Makes a row of the queue's plain `List` transparent, separator-free and inset by the
    /// screen's 16-pt horizontal margin (rows add their own vertical spacing).
    func pixelQueueListRow(
        insets: EdgeInsets = EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
    ) -> some View {
        self
            .listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
