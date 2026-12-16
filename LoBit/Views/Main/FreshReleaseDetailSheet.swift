// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import OSLog

struct FreshReleaseDetailView: View {
    let release: AlbumRecommendation
    let providers: [ExternalReleaseProvider]

    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .long
        f.timeStyle = .none
        return f
    }()

    var body: some View {
        #if os(iOS)
        pixelBody
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .enableSwipeBack()
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button {
                        dismiss()
                    } label: {
                        PixelIcon(.chevronLeft, size: 24, color: Color(pixelHex: ThemeStore.shared.palette.text))
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                }
                .loBitSharedBackgroundVisibility(.hidden)
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
            .task { validateProviders() }
        #else
        legacyBody
            .navigationTitle(release.title)
            .task { validateProviders() }
        #endif
    }

    private func validateProviders() {
        for provider in providers {
            if provider.buildURL(artistName: release.artistName, albumTitle: release.title) == nil {
                Logger.integrations.warning("buildURL returned nil for provider '\(provider.name, privacy: .public)'")
            }
        }
    }

    // MARK: - Pixel (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return ScrollView {
            VStack(spacing: 0) {
                PixelDiscoverExternalCover(url: release.coverArtURL)
                    .frame(width: 248, height: 248)
                    .pixelBrackets()
                    .padding(.top, 6)

                Text(release.title)
                    .pixelFont(.title)
                    .foregroundStyle(text)
                    .multilineTextAlignment(.center)
                    .shadow(color: accent2, radius: 0, x: 2, y: 2)
                    .padding(.top, 14)
                    .padding(.bottom, 5)
                    .frame(maxWidth: .infinity)

                Text(release.artistName)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                if let date = release.releaseDate {
                    Text(verbatim: Self.dateFormatter.string(from: date))
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        .frame(maxWidth: .infinity)
                }

                pixelExternalLinksSection
                    .padding(.top, 16)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .pixelScreenBackground()
        .miniPlayerBottomMargin()
    }

    @ViewBuilder
    private var pixelExternalLinksSection: some View {
        if providers.isEmpty {
            if let id = release.id,
               let lbURL = URL(string: "https://listenbrainz.org/release-group/\(id)") {
                pixelExternalLinkButton(title: "View on ListenBrainz", url: lbURL)
            }
        } else {
            VStack(spacing: 10) {
                ForEach(providers) { provider in
                    if let url = provider.buildURL(artistName: release.artistName, albumTitle: release.title) {
                        pixelExternalLinkButton(title: "View on \(provider.name)", url: url)
                    }
                }
            }
        }
    }

    private func pixelExternalLinkButton(title: String, url: URL) -> some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)

        return Button {
            ExternalLinkOpener.open(url)
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(accent)
                    .lineLimit(1)
                Spacer(minLength: 0)
                PixelDiscoverGlyph(.arrowUpRight, size: 24, color: accent)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pixelPanel(padding: 0)
    }
    #endif

    // MARK: - Legacy (macOS)

    private var legacyBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LoBitSpacing.l) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        ExternalCoverView(url: release.coverArtURL) {
                            Color.secondary.opacity(0.2)
                        }
                    }
                    .loBitCoverStyle(cornerRadius: LoBitCornerRadius.large)
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity, alignment: .center)

                VStack(alignment: .leading, spacing: LoBitSpacing.s) {
                    Text(release.title)
                        .font(.title2.bold())

                    Text(release.artistName)
                        .font(.loBitCellTitle)
                        .foregroundStyle(.secondary)

                    if let date = release.releaseDate {
                        Text(Self.dateFormatter.string(from: date))
                            .font(.loBitCaption)
                            .foregroundStyle(.secondary)
                    }
                }

                externalLinksSection
            }
            .padding(LoBitSpacing.l)
        }
    }

    @ViewBuilder
    private var externalLinksSection: some View {
        if providers.isEmpty {
            if let id = release.id,
               let lbURL = URL(string: "https://listenbrainz.org/release-group/\(id)") {
                externalLinkButton(title: "View on ListenBrainz", url: lbURL)
            }
        } else {
            VStack(spacing: LoBitSpacing.s) {
                ForEach(providers) { provider in
                    if let url = provider.buildURL(artistName: release.artistName, albumTitle: release.title) {
                        externalLinkButton(title: "View on \(provider.name)", url: url)
                    }
                }
            }
        }
    }

    private func externalLinkButton(title: String, url: URL) -> some View {
        Button {
            ExternalLinkOpener.open(url)
        } label: {
            HStack {
                Text(title)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
            }
            .font(.loBitCellTitle)
            .padding(LoBitSpacing.m)
            .frame(maxWidth: .infinity)
            .background(Color.loBitAccent.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous))
            .foregroundStyle(Color.loBitAccent)
        }
        .buttonStyle(.plain)
    }
}
