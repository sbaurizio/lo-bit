// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import Foundation
import SwiftSonic
import SwiftUI

// MARK: - Empty state

/// Pixel-styled empty/error state (prototype `.empty-state`): 56-pt pixel icon, big title with
/// the accent2 drop shadow, dim hint and optional Retry button. Same content as `EmptyStateView`.
struct PixelDownloadsRadioEmptyState: View {
    let icon: PixelIconName
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    var action: EmptyStateView.Action? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: 12) {
            PixelIcon(icon, size: 56, color: dim)

            Text(title)
                .pixelFont(.title)
                .foregroundStyle(text)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .multilineTextAlignment(.center)

            Text(subtitle)
                .pixelFont(.label)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 286)

            if let action {
                Button(action.label, action: action.handler)
                    .buttonStyle(.pixel)
                    .padding(.top, 4)
            }
        }
        .padding(.top, 44)
        .padding(.horizontal, 12)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Loading spinner

/// Pixel-art loading spinner (prototype `.spinner`): 3x3 grid of 10-pt cells with a 4-pt gap,
/// one hidden centre cell and a stepped accent fade chasing around the ring. Static when motion
/// is reduced (theme switch or system setting).
struct PixelDownloadsRadioSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private nonisolated static let delays: [[Int]] = [
        [0, 1, 2],
        [7, -1, 3],
        [6, 5, 4]
    ]
    private nonisolated static let fadeTable: [Double] = [1.0, 0.7, 0.4, 0.18]

    var body: some View {
        let store = ThemeStore.shared
        let accent = Color(pixelHex: store.palette.accent)
        let isStatic = store.reduceMotion || systemReduceMotion

        Group {
            if isStatic {
                grid(accent: accent, tick: 0, isStatic: true)
            } else {
                TimelineView(.periodic(from: .now, by: 0.1125)) { timeline in
                    let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.1125)
                    grid(accent: accent, tick: tick, isStatic: false)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading"))
    }

    private func grid(accent: Color, tick: Int, isStatic: Bool) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        let delay = Self.delays[row][column]
                        Rectangle()
                            .fill(accent)
                            .frame(width: 10, height: 10)
                            .opacity(cellOpacity(delay: delay, tick: tick, isStatic: isStatic))
                    }
                }
            }
        }
    }

    private func cellOpacity(delay: Int, tick: Int, isStatic: Bool) -> Double {
        guard delay >= 0 else { return 0 }
        if isStatic { return 0.55 }
        let local = ((tick + delay) % 8 + 8) % 8
        return Self.fadeTable[min(local / 2, Self.fadeTable.count - 1)]
    }
}

// MARK: - Download row

/// One row of the Downloads panel (prototype `.lrow`): 56-pt pixel cover, title and subtitle.
struct PixelDownloadsRadioDownloadRow: View, Equatable {
    let title: String
    let subtitle: Text
    /// Short stable description of `subtitle`, used by `==` so unchanged rows skip body updates.
    let subtitleIdentity: String
    let coverArtId: String?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.title == rhs.title
            && lhs.subtitleIdentity == rhs.subtitleIdentity
            && lhs.coverArtId == rhs.coverArtId
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(spacing: 10) {
            PixelCoverArt(coverArtId: coverArtId)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                subtitle
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: - Radio station row

/// One row of the Internet Radio panel (prototype `.lrow.radio-row`): 56-pt pixel cover or
/// checkered radio placeholder, station name, optional home page and the accent play cue.
struct PixelDownloadsRadioStationRow: View {
    let station: InternetRadioStation

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        HStack(spacing: 10) {
            if let coverArt = station.coverArt, !coverArt.isEmpty {
                PixelCoverArt(coverArtId: coverArt)
                    .frame(width: 56, height: 56)
            } else {
                PixelPanel(padding: 0) {
                    PixelIcon(.radioOn, size: 32, color: accent)
                        .frame(width: 56, height: 56)
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(station.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let homePageUrl = station.homePageUrl, !homePageUrl.isEmpty {
                    Text(homePageUrl)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PixelIcon(.play, size: 32, color: accent)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
#endif
