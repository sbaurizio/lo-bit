// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Horizontal scroll card showing personalized fresh releases from ListenBrainz.
/// Shows an empty state when releases are unavailable instead of collapsing.
struct FreshReleasesCard: View {
    let releases: [AlbumRecommendation]
    let isLoading: Bool
    let isListenBrainzConnected: Bool
    let onSeeAll: () -> Void
    /// macOS only — tapped release to present in a sheet.
    var onTap: ((AlbumRecommendation) -> Void)? = nil
    /// iOS only — namespace for zoom matched-transition source on each cell.
    var zoomNamespace: Namespace.ID? = nil

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    #if os(iOS)
    private var pixelBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            PixelDiscoverSectionHeaderRow("Fresh Releases") {
                Group {
                    if !releases.isEmpty {
                        Button(action: onSeeAll) {
                            PixelDiscoverTextLinkLabel("See all")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)

            if isLoading {
                PixelDiscoverSkeletonScroll()
            } else if !releases.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(Array(releases.enumerated()), id: \.offset) { _, release in
                            FreshReleaseAlbumCell(
                                release: release,
                                zoomSourceId: release.id ?? "\(release.artistName)-\(release.title)",
                                zoomNamespace: zoomNamespace
                            )
                            .frame(width: 140)
                        }
                        PixelDiscoverSeeAllCell(onSeeAll: onSeeAll)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                }
            } else if !isListenBrainzConnected {
                PixelDiscoverFreshPlaceholder(
                    icon: .waveformCircle,
                    message: "Connect ListenBrainz in Settings to discover fresh releases based on your listening history."
                )
            } else {
                PixelDiscoverFreshPlaceholder(
                    icon: .note,
                    message: "No fresh releases found based on your recent listening history."
                )
            }
        }
    }
    #endif

    private var legacyBody: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack {
                Text("Fresh Releases")
                    .font(.loBitSectionTitle)
                Spacer(minLength: 0)
                if !releases.isEmpty {
                    Button(action: onSeeAll) {
                        Text("See all")
                            .font(.loBitCaption)
                            .foregroundStyle(Color.loBitAccent)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LoBitSpacing.m)

            if isLoading {
                skeletonScroll
            } else if !releases.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: LoBitSpacing.s) {
                        ForEach(Array(releases.enumerated()), id: \.offset) { _, release in
                            #if os(iOS)
                            FreshReleaseAlbumCell(
                                release: release,
                                zoomSourceId: release.id ?? "\(release.artistName)-\(release.title)",
                                zoomNamespace: zoomNamespace
                            )
                            .frame(width: 140)
                            #else
                            FreshReleaseAlbumCell(release: release, onTap: { onTap?(release) })
                                .frame(width: 140)
                            #endif
                        }
                        seeAllCell
                    }
                    .padding(.horizontal, LoBitSpacing.m)
                }
            } else if !isListenBrainzConnected {
                emptyStatePlaceholder(
                    icon: "waveform.circle",
                    message: "Connect ListenBrainz in Settings to discover fresh releases based on your listening history."
                )
            } else {
                emptyStatePlaceholder(
                    icon: "music.note.list",
                    message: "No fresh releases found based on your recent listening history."
                )
            }
        }
    }

    private func emptyStatePlaceholder(icon: String, message: LocalizedStringKey) -> some View {
        VStack(spacing: LoBitSpacing.s) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(message)
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 168)
        .padding(.horizontal, LoBitSpacing.m)
    }

    private var seeAllCell: some View {
        Button(action: onSeeAll) {
            VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        ZStack {
                            RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous)
                                .fill(Color.loBitAccent.opacity(0.08))
                            VStack(spacing: LoBitSpacing.xs) {
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.title)
                                    .foregroundStyle(Color.loBitAccent)
                                Text("See all")
                                    .font(.loBitCellTitle)
                                    .foregroundStyle(Color.loBitAccent)
                            }
                        }
                    }
                Text("Past 90 days")
                    .font(.loBitCaption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 140)
        }
        .buttonStyle(.plain)
    }

    private var skeletonScroll: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: LoBitSpacing.s) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                        SkeletonBlock(width: 140, height: 140, cornerRadius: LoBitCornerRadius.standard)
                        SkeletonBlock(width: 110, height: 12)
                        SkeletonBlock(width: 80, height: 10)
                    }
                    .frame(width: 140)
                }
            }
            .padding(.horizontal, LoBitSpacing.m)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Cell

struct FreshReleaseAlbumCell: View {
    let release: AlbumRecommendation
    /// macOS only — called when the cell is tapped.
    var onTap: (() -> Void)? = nil
    /// iOS only — zoom matched-transition source ID.
    var zoomSourceId: String? = nil
    /// iOS only — zoom matched-transition namespace.
    var zoomNamespace: Namespace.ID? = nil

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    var body: some View {
        #if os(iOS)
        NavigationLink(value: release) {
            cellContent
        }
        .buttonStyle(.plain)
        .loBitMatchedTransitionSource(id: zoomSourceId, in: zoomNamespace)
        #else
        Button(action: { onTap?() }) {
            cellContent
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private var cellContent: some View {
        #if os(iOS)
        pixelCellContent
        #else
        legacyCellContent
        #endif
    }

    #if os(iOS)
    private var pixelCellContent: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return VStack(alignment: .leading, spacing: 0) {
            PixelDiscoverExternalCover(url: release.coverArtURL)
                .aspectRatio(1, contentMode: .fit)

            Text(release.title)
                .pixelFont(.label)
                .foregroundStyle(text)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)

            Text(release.artistName)
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let date = release.releaseDate {
                Text(verbatim: Self.relativeFormatter.localizedString(for: date, relativeTo: Date()))
                    .pixelFont(.caption)
                    .foregroundStyle(dim.opacity(0.85))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    #endif

    private var legacyCellContent: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    ExternalCoverView(url: release.coverArtURL) {
                        Color.secondary.opacity(0.2)
                    }
                }
                .loBitCoverStyle()

            Text(release.title)
                .font(.loBitCellTitle)
                .lineLimit(1)

            Text(release.artistName)
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let date = release.releaseDate {
                Text(Self.relativeFormatter.localizedString(for: date, relativeTo: Date()))
                    .font(.loBitCaption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
