// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftSonic
import OSLog

struct RadioListView: View {
    @Environment(\.appContainer) private var container
    @State private var stations: [InternetRadioStation] = []
    @State private var isLoading = false
    @State private var error: Error?

    var body: some View {
        Group {
            if isLoading && stations.isEmpty {
                #if os(iOS)
                pixelLoadingState
                #else
                LoadingStateView()
                #endif
            } else if let error, stations.isEmpty {
                // Mapped rather than shown raw: localizedDescription on a transport error is
                // written for a developer, and it can't say whether retrying is worth offering.
                let userError = UserFacingError.from(error)
                #if os(iOS)
                pixelStateScreen(
                    icon: .radioOff,
                    title: "Unable to Load Radios",
                    subtitle: LocalizedStringKey(userError.displayMessage),
                    action: userError.retryAction { Task { await load(forceRefresh: true) } }
                )
                #else
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Unable to Load Radios",
                    subtitle: LocalizedStringKey(userError.displayMessage),
                    action: userError.retryAction { Task { await load(forceRefresh: true) } }
                )
                #endif
            } else if stations.isEmpty {
                #if os(iOS)
                pixelStateScreen(
                    icon: .radioOn,
                    title: "No Radio Stations",
                    subtitle: "No internet radio stations are configured on this server."
                )
                #else
                EmptyStateView(
                    systemImage: "antenna.radiowaves.left.and.right",
                    title: "No Radio Stations",
                    subtitle: "No internet radio stations are configured on this server."
                )
                #endif
            } else {
                #if os(iOS)
                pixelStationsList
                #else
                List(stations, id: \.id) { station in
                    Button {
                        Task { await play(station) }
                    } label: {
                        RadioStationRow(station: station)
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
                .miniPlayerBottomMargin()
                .refreshable { await load(forceRefresh: true) }
                #endif
            }
        }
        #if os(iOS)
        .loBitContentWidth()
        .navigationTitle("")
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .pixelScreenBackground()
        .pixelBackButton()
        #else
        .loBitContentWidth()
        .navigationTitle("Radio")
        #endif
        .task(id: container?.serverState.isOnline) {
            guard container?.serverState.isOnline == true else { return }
            await load(forceRefresh: false)
        }
    }

    #if os(iOS)
    /// Pixel-styled loading state: big "Radio" title and the pixel spinner (prototype `.spinner-wrap`).
    private var pixelLoadingState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Radio")
                PixelDownloadsRadioSpinner()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 96)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .miniPlayerBottomMargin()
    }

    /// Pixel-styled empty/error state screen: big "Radio" title and the pixel empty state with
    /// the same content as `EmptyStateView`.
    private func pixelStateScreen(
        icon: PixelIconName,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        action: EmptyStateView.Action? = nil
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Radio")
                PixelDownloadsRadioEmptyState(icon: icon, title: title, subtitle: subtitle, action: action)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .miniPlayerBottomMargin()
    }

    /// Pixel-styled stations list (prototype `.pbox.list` of `.lrow.radio-row` rows): same tap
    /// action and pull-to-refresh as the legacy list.
    private var pixelStationsList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Radio")
                PixelPanel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(stations.enumerated()), id: \.element.id) { index, station in
                            VStack(spacing: 0) {
                                Button {
                                    Task { await play(station) }
                                } label: {
                                    PixelDownloadsRadioStationRow(station: station)
                                }
                                .buttonStyle(.plain)

                                if index < stations.count - 1 {
                                    PixelDivider()
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
        .miniPlayerBottomMargin()
        .refreshable { await load(forceRefresh: true) }
    }
    #endif

    private func load(forceRefresh: Bool) async {
        guard let radioService = container?.radioService else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            stations = try await radioService.listStations(forceRefresh: forceRefresh)
            error = nil
        } catch {
            self.error = error
        }
    }

    private func play(_ station: InternetRadioStation) async {
        guard let playerService = container?.playerService else { return }
        HapticFeedback.medium.trigger()
        do {
            try await playerService.playRadio(station)
        } catch {
            container?.toastService.showError("Unable to play this radio station.")
            Logger.player.error("[RADIO] play failed: \(error, privacy: .public)")
        }
    }
}

// MARK: - Row

#if os(macOS)
private struct RadioStationRow: View {
    let station: InternetRadioStation

    var body: some View {
        HStack(spacing: LoBitSpacing.m) {
            if let coverArt = station.coverArt, !coverArt.isEmpty {
                CoverArtCard(id: coverArt, size: 56)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: LoBitCornerRadius.standard, style: .continuous)
                        .fill(Color.loBitAccent.opacity(0.15))
                        .frame(width: 56, height: 56)
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.title2)
                        .foregroundStyle(Color.loBitAccent)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(station.name)
                    .font(.loBitCellTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let homePageUrl = station.homePageUrl, !homePageUrl.isEmpty {
                    Text(homePageUrl)
                        .font(.loBitCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundStyle(Color.loBitAccent)
        }
        .padding(.vertical, LoBitSpacing.xs)
        .contentShape(Rectangle())
    }
}
#endif
