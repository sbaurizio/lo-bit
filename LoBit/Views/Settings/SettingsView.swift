// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct SettingsView: View {
    @Environment(\.appContainer) private var container
    @State private var downloadsVM: DownloadsViewModel?

    var body: some View {
        Group {
            if let downloadsVM {
                form(downloadsVM: downloadsVM)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .loBitContentWidth()
        .navigationTitle("Settings")
        .task {
            guard let container else { return }
            if downloadsVM == nil {
                downloadsVM = DownloadsViewModel(
                    modelContainer: container.modelContainer,
                    downloadService: container.downloadService,
                    serverState: container.serverState
                )
            }
            await downloadsVM?.loadData()
        }
    }

    private func form(downloadsVM: DownloadsViewModel) -> some View {
        #if os(iOS)
        pixelForm(downloadsVM: downloadsVM)
        #else
        legacyForm(downloadsVM: downloadsVM)
        #endif
    }

    #if os(iOS)
    private func pixelForm(downloadsVM: DownloadsViewModel) -> some View {
        Form {
            AppearanceSettingsSection()
            DownloadsSectionView(vm: downloadsVM)
            CacheSectionView()
            ReplayGainSettingsSection()
            CrossfadeSettingsSection()
            serverSection()
            integrationsSection()
            aboutSection()
        }
        .formStyle(.grouped)
        .pixelScreenBackground()
        .scrollContentBackground(.hidden)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .miniPlayerBottomMargin()
        .refreshable {
            await downloadsVM.loadData()
        }
    }
    #else
    private func legacyForm(downloadsVM: DownloadsViewModel) -> some View {
        Form {
            Section {
                NavigationLink {
                    ThemeGalleryView()
                } label: {
                    Text(verbatim: "Pixel theme gallery")
                }
            } header: {
                Text(verbatim: "Lo-Bit theme (preview)")
            }
            DownloadsSectionView(vm: downloadsVM)
            CacheSectionView()
            ReplayGainSettingsSection()
            CrossfadeSettingsSection()
            serverSection()
            integrationsSection()
            aboutSection()
        }
        .formStyle(.grouped)
        .refreshable {
            await downloadsVM.loadData()
        }
    }
    #endif

    // MARK: - Sections

    private func serverSection() -> some View {
        Section {
            if let server = container?.serverState.activeServer,
               let serverService = container?.serverService {
                NavigationLink {
                    EditServerDestinationView(server: server, serverService: serverService)
                } label: {
                    PixelSettingsRowLabel(
                        "Server Configuration",
                        icon: .server,
                        systemImage: "server.rack",
                        legacyColor: Color.loBitAccent
                    )
                }
                .pixelSettingsRow()
            } else {
                PixelSettingsMessageText("No server configured.")
                    .pixelSettingsRow()
            }
            // TODO(v1.x): multi-server management (add / remove / switch servers)
        } header: {
            PixelSettingsSectionHeader("Server")
        }
    }

    private func integrationsSection() -> some View {
        Section {
            NavigationLink {
                ListenBrainzSettingsView()
            } label: {
                PixelSettingsRowLabel(
                    "ListenBrainz",
                    icon: .sparkles,
                    systemImage: "link.circle",
                    legacyColor: .indigo
                )
            }
            .pixelSettingsRow()

            NavigationLink {
                AudioMuseSettingsView()
            } label: {
                PixelSettingsRowLabel(
                    "AudioMuse",
                    icon: .sparkles,
                    systemImage: "waveform.badge.magnifyingglass",
                    legacyColor: .teal
                )
            }
            .pixelSettingsRow()

            NavigationLink {
                ExternalProvidersSettingsView()
            } label: {
                PixelSettingsRowLabel(
                    "Open Releases In",
                    icon: nil,
                    systemImage: "arrow.up.right.square",
                    legacyColor: .orange
                )
            }
            .pixelSettingsRow()
        } header: {
            PixelSettingsSectionHeader("Integrations")
        }
    }

    private func aboutSection() -> some View {
        Section {
            LabeledContent {
                PixelSettingsValue(macStyle: .automatic) {
                    Text("Lo-Bit")
                }
            } label: {
                PixelSettingsRowLabel(
                    "App",
                    icon: .info,
                    systemImage: "info.circle.fill",
                    legacyColor: .blue
                )
            }
            .pixelSettingsRow()

            LabeledContent {
                PixelSettingsValue(macStyle: .automatic) {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                }
            } label: {
                PixelSettingsRowText("Version")
            }
            .pixelSettingsRow()

            LabeledContent {
                PixelSettingsValue(macStyle: .automatic) {
                    Text("Mozilla Public License 2.0")
                }
            } label: {
                PixelSettingsRowText("License")
            }
            .pixelSettingsRow()

            LabeledContent {
                PixelSettingsValue(macStyle: .automatic) {
                    Text("MIT License — MathieuDubart")
                }
            } label: {
                PixelSettingsRowText("SwiftSonic")
            }
            .pixelSettingsRow()

            LabeledContent {
                Button("MIT License — dimitris-c") {
                    ExternalLinkOpener.open(LoBitURLs.audioStreaming)
                }
                .buttonStyle(.plain)
                .pixelSettingsLinkStyle()
            } label: {
                PixelSettingsRowText("AudioStreaming")
            }
            .pixelSettingsRow()

            LabeledContent {
                Button {
                    ExternalLinkOpener.open(LoBitURLs.upstreamProject)
                } label: {
                    Text(verbatim: "Cassette — Mathieu Dubart")
                }
                .buttonStyle(.plain)
                .pixelSettingsLinkStyle()
            } label: {
                PixelSettingsRowText("Based on")
            }
            .pixelSettingsRow()

            Button {
                ExternalLinkOpener.open(LoBitURLs.repository)
            } label: {
                PixelSettingsRowText("View on GitHub")
            }
            .pixelSettingsRow()

            Link(destination: LoBitURLs.issues) {
                PixelSettingsRowText("Send Feedback / Report a Bug")
            }
            .pixelSettingsRow()
        } header: {
            PixelSettingsSectionHeader("About")
        }
    }
}

#if os(iOS)
// MARK: - Appearance section

/// First section of the iOS Settings screen: readability switches and the pixel theme gallery.
private struct AppearanceSettingsSection: View {
    var body: some View {
        @Bindable var store = ThemeStore.shared
        Section {
            Toggle(isOn: $store.readableFont) {
                PixelSettingsRowLabel(
                    "Readable font",
                    icon: .textA,
                    systemImage: "textformat",
                    legacyColor: .blue,
                    subtitle: "System font instead of the pixel font"
                )
            }
            .pixelSettingsToggle()
            .pixelSettingsRow()

            Toggle(isOn: $store.reduceMotion) {
                PixelSettingsRowLabel(
                    "Reduce motion",
                    icon: .motion,
                    systemImage: "slowmo",
                    legacyColor: .purple,
                    subtitle: "No scanline sweep, no animated bars"
                )
            }
            .pixelSettingsToggle()
            .pixelSettingsRow()

            Toggle(isOn: $store.miniPlayerShowsPilot) {
                PixelSettingsRowLabel(
                    "Pilot in mini player",
                    icon: .face,
                    systemImage: "person.crop.circle",
                    legacyColor: .pink,
                    subtitle: "Show Anna instead of the cover"
                )
            }
            .pixelSettingsToggle()
            .pixelSettingsRow()

            NavigationLink {
                ThemeGalleryView()
            } label: {
                PixelSettingsRowLabel(
                    "Pixel theme gallery",
                    icon: .palette,
                    systemImage: "paintpalette",
                    legacyColor: .purple
                )
            }
            .pixelSettingsRow()
        } header: {
            PixelSettingsSectionHeader("Appearance")
        }
    }
}
#endif

// MARK: - Shared icon component

struct SettingsIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 14))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Cache section

struct CacheSectionView: View {
    @Environment(\.appContainer) private var container
    @State private var usedBytes: Int64 = 0
    @State private var trackCount: Int = 0
    @State private var isClearing: Bool = false
    @State private var isClearingArtwork: Bool = false

    private var cacheSettings: CacheSettings? { container?.cacheSettings }

    var body: some View {
        let maxTracks = cacheSettings?.maxTracks ?? 10

        return Section {
            LabeledContent {
                PixelSettingsValue(macStyle: .secondaryMonospaced) {
                    Text(usageDescription(maxTracks: maxTracks))
                }
            } label: {
                PixelSettingsRowLabel(
                    "Used",
                    icon: .cache,
                    systemImage: "externaldrive.fill",
                    legacyColor: .green
                )
            }
            .pixelSettingsRow()

            if let cacheSettings {
                Stepper(
                    value: Binding(
                        get: { cacheSettings.maxTracks },
                        set: { cacheSettings.maxTracks = max(1, min(10, $0)) }
                    ),
                    in: 1...10
                ) {
                    HStack {
                        PixelSettingsRowLabel(
                            "Max tracks",
                            icon: .queue,
                            systemImage: "tray.full.fill",
                            legacyColor: Color.loBitAccent
                        )
                        Spacer()
                        PixelSettingsValue(macStyle: .emphasized) {
                            Text("\(maxTracks)")
                        }
                    }
                }
                .pixelSettingsTint()
                .pixelSettingsRow()
            }

            if let cacheSettings {
                Picker(selection: Binding<CacheFormat>(
                    get: { cacheSettings.cacheFormat },
                    set: { newValue in cacheSettings.cacheFormat = newValue }
                )) {
                    ForEach(CacheFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                } label: {
                    PixelSettingsRowLabel(
                        "Format",
                        icon: .speaker,
                        systemImage: "waveform",
                        legacyColor: .purple
                    )
                }
                .pickerStyle(.menu)
                .pixelSettingsRow()
            }

            if let cacheSettings {
                Toggle(isOn: Binding(
                    get: { cacheSettings.cacheOverCellular },
                    set: { cacheSettings.cacheOverCellular = $0 }
                )) {
                    PixelSettingsRowLabel(
                        "Use cellular data",
                        icon: .signal,
                        systemImage: "antenna.radiowaves.left.and.right",
                        legacyColor: .blue
                    )
                }
                .pixelSettingsToggle()
                .pixelSettingsRow()
            }

            Button(role: .destructive) {
                Task { await clearCache() }
            } label: {
                PixelSettingsDestructiveLabel(
                    title: "Clear cache",
                    systemImage: "trash.fill",
                    isWorking: isClearing
                )
            }
            .disabled(isClearing || (usedBytes == 0 && trackCount == 0))
            .pixelSettingsRow()

            Button(role: .destructive) {
                Task { await clearArtworkCache() }
            } label: {
                PixelSettingsDestructiveLabel(
                    title: "Clear artwork cache",
                    systemImage: "photo.badge.arrow.down",
                    isWorking: isClearingArtwork
                )
            }
            .disabled(isClearingArtwork)
            .pixelSettingsRow()

        } header: {
            PixelSettingsSectionHeader("Cache")
        } footer: {
            Text("Cached tracks let recently-played music load instantly without re-fetching from the server. Cache is automatic, sliding window — the oldest track is replaced when the limit is reached.")
                .pixelSettingsFooter()
        }
        .task {
            await refreshUsage()
        }
        .onChange(of: cacheSettings?.maxTracks) { _, newValue in
            guard let newValue else { return }
            Task {
                await container?.audioStreamCache.setMaxTracks(newValue)
                await refreshUsage()
            }
        }
    }

    // MARK: - Helpers

    private func usageDescription(maxTracks: Int) -> String {
        let bytesString = ByteCountFormatter.string(fromByteCount: usedBytes, countStyle: .file)
        return "\(bytesString) · \(trackCount)/\(maxTracks) tracks"
    }

    private func refreshUsage() async {
        guard let container else { return }
        let bytes = await container.audioStreamCache.usedBytes
        let count = await container.audioStreamCache.trackCount
        usedBytes = bytes
        trackCount = count
    }

    private func clearCache() async {
        guard let container else { return }
        isClearing = true
        defer { isClearing = false }
        await container.audioStreamCache.clearAll()
        container.dominantColorExtractor.clearCache()
        await refreshUsage()
    }

    private func clearArtworkCache() async {
        guard let container else { return }
        isClearingArtwork = true
        defer { isClearingArtwork = false }
        await container.artworkImageCache.clearAllCovers()
        container.dominantColorExtractor.clearCache()
    }
}

// MARK: - Downloads section

struct DownloadsSectionView: View {
    @Environment(\.appContainer) private var container
    let vm: DownloadsViewModel

    private var cacheSettings: CacheSettings? { container?.cacheSettings }

    var body: some View {
        Section {
            LabeledContent {
                PixelSettingsValue(macStyle: .secondary) {
                    Text(vm.usedBytesFormatted)
                }
            } label: {
                PixelSettingsRowLabel(
                    "Used",
                    icon: .download,
                    systemImage: "arrow.down.circle.fill",
                    legacyColor: .green
                )
            }
            .pixelSettingsRow()

            if let cacheSettings {
                Picker(selection: Binding<DownloadFormat>(
                    get: { cacheSettings.downloadFormat },
                    set: { newValue in cacheSettings.downloadFormat = newValue }
                )) {
                    ForEach(DownloadFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                } label: {
                    PixelSettingsRowLabel(
                        "Format",
                        icon: .speaker,
                        systemImage: "waveform",
                        legacyColor: .purple
                    )
                }
                .pickerStyle(.menu)
                .pixelSettingsRow()
            }

            if !vm.displayAlbums.isEmpty {
                DisclosureGroup {
                    ForEach(vm.displayAlbums) { album in
                        HStack(spacing: LoBitSpacing.m) {
                            CoverArtCard(id: album.coverArtId ?? album.albumId, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                PixelSettingsNestedTitle(Text(album.name))
                                if let total = album.totalTracksCount {
                                    PixelSettingsNestedSubtitle(Text("\(album.downloadedTracksCount)/\(total) tracks"))
                                } else {
                                    PixelSettingsNestedSubtitle(Text("\(album.downloadedTracksCount) tracks"))
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                Task { await vm.removeAlbum(album) }
                            } label: {
                                trashIcon
                            }
                            .buttonStyle(.borderless)
                        }
                        .pixelSettingsRow()
                    }
                } label: {
                    PixelSettingsRowLabel(
                        "Albums (\(vm.displayAlbums.count))",
                        icon: .album,
                        systemImage: "music.note.list",
                        legacyColor: Color.loBitAccent
                    )
                }
                .pixelSettingsRow()
            }

            if !vm.downloadedPlaylists.isEmpty {
                DisclosureGroup {
                    ForEach(vm.downloadedPlaylists) { playlist in
                        HStack(spacing: LoBitSpacing.m) {
                            CoverArtCard(id: playlist.playlistId, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                PixelSettingsNestedTitle(Text(playlist.name))
                                PixelSettingsNestedSubtitle(Text("\(playlist.tracksCount)/\(playlist.totalTracksCount) tracks"))
                            }
                            Spacer()
                            Button(role: .destructive) {
                                Task { await vm.removePlaylist(playlist) }
                            } label: {
                                trashIcon
                            }
                            .buttonStyle(.borderless)
                        }
                        .pixelSettingsRow()
                    }
                } label: {
                    PixelSettingsRowLabel(
                        "Playlists (\(vm.downloadedPlaylists.count))",
                        icon: .playlist,
                        systemImage: "list.bullet",
                        legacyColor: .indigo
                    )
                }
                .pixelSettingsRow()
            }

            if vm.displayAlbums.isEmpty && vm.downloadedPlaylists.isEmpty {
                PixelSettingsMessageText("No downloaded content.", macFootnote: true)
                    .pixelSettingsRow()
            }

            Button(role: .destructive) {
                Task { await vm.clearAll() }
            } label: {
                PixelSettingsDestructiveLabel(
                    title: "Clear all downloads",
                    systemImage: "trash.fill",
                    isWorking: vm.isClearingAll
                )
            }
            .disabled(vm.isClearingAll || (vm.displayAlbums.isEmpty && vm.downloadedPlaylists.isEmpty))
            .pixelSettingsRow()

        } header: {
            PixelSettingsSectionHeader("Downloads")
        } footer: {
            Text("Downloaded tracks are stored permanently and available offline. Format sets the quality new downloads are fetched at.")
                .pixelSettingsFooter()
        }
    }

    private var trashIcon: some View {
        #if os(iOS)
        Image(systemName: "trash")
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.accent2))
        #else
        Image(systemName: "trash")
            .foregroundStyle(.red)
        #endif
    }
}
