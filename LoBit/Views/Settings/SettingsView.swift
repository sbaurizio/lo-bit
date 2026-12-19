// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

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
        #if os(iOS)
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .pixelBackButton()
        #else
        .navigationTitle("Settings")
        #endif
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
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Settings")
                AppearanceSettingsSection()
                DownloadsSectionView(vm: downloadsVM)
                CacheSectionView()
                ReplayGainSettingsSection()
                CrossfadeSettingsSection()
                serverSection()
                integrationsSection()
                aboutSection()
            }
            .padding(.horizontal, LoBitSpacing.l)
            .padding(.top, LoBitSpacing.m)
            .padding(.bottom, LoBitSpacing.xl)
            .pixelReadableWidth()
        }
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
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

    @ViewBuilder
    private func serverSection() -> some View {
        #if os(iOS)
        PixelSettingsSection("Server") {
            serverRows
        }
        #else
        Section {
            serverRows
        } header: {
            PixelSettingsSectionHeader("Server")
        }
        #endif
    }

    @ViewBuilder
    private var serverRows: some View {
        if let server = container?.serverState.activeServer,
           let serverService = container?.serverService {
            #if os(iOS)
            PixelSettingsNavLink {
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
            #else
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
            #endif
        } else {
            PixelSettingsMessageText("No server configured.")
                .pixelSettingsRow()
        }
        // TODO(v1.x): multi-server management (add / remove / switch servers)
    }

    @ViewBuilder
    private func integrationsSection() -> some View {
        #if os(iOS)
        PixelSettingsSection("Integrations") {
            integrationsRows
        }
        #else
        Section {
            integrationsRows
        } header: {
            PixelSettingsSectionHeader("Integrations")
        }
        #endif
    }

    @ViewBuilder
    private var integrationsRows: some View {
        #if os(iOS)
        PixelSettingsNavLink {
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

        PixelSettingsNavLink {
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
        .pixelSettingsRowDivider()

        PixelSettingsNavLink {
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
        .pixelSettingsRowDivider()
        #else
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
        #endif
    }

    @ViewBuilder
    private func aboutSection() -> some View {
        #if os(iOS)
        PixelSettingsSection("About") {
            aboutRows
        }
        #else
        Section {
            aboutRows
        } header: {
            PixelSettingsSectionHeader("About")
        }
        #endif
    }

    @ViewBuilder
    private var aboutRows: some View {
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
        .pixelSettingsRowDivider()

        LabeledContent {
            PixelSettingsValue(macStyle: .automatic) {
                Text("Mozilla Public License 2.0")
            }
        } label: {
            PixelSettingsRowText("License")
        }
        .pixelSettingsRow()
        .pixelSettingsRowDivider()

        LabeledContent {
            PixelSettingsValue(macStyle: .automatic) {
                Text("MIT License — MathieuDubart")
            }
        } label: {
            PixelSettingsRowText("SwiftSonic")
        }
        .pixelSettingsRow()
        .pixelSettingsRowDivider()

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
        .pixelSettingsRowDivider()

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
        .pixelSettingsRowDivider()

        Button {
            ExternalLinkOpener.open(LoBitURLs.repository)
        } label: {
            PixelSettingsRowText("View on GitHub")
        }
        .pixelSettingsRow()
        .pixelSettingsRowDivider()

        Link(destination: LoBitURLs.issues) {
            PixelSettingsRowText("Send Feedback / Report a Bug")
        }
        .pixelSettingsRow()
        .pixelSettingsRowDivider()
    }
}

#if os(iOS)
// MARK: - Appearance section

/// First section of the iOS Settings screen: readability switches and the pixel theme gallery.
private struct AppearanceSettingsSection: View {
    @Environment(\.openURL) private var openURL

    /// Name of the language the app is running in, in that language (e.g. "Italiano").
    private static var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let locale = Locale(identifier: code)
        let name = locale.localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    var body: some View {
        @Bindable var store = ThemeStore.shared
        PixelSettingsSection(
            "Appearance",
            footer: "Theme colours maps covers to the palette; Pixel keeps the cover's own colours; Original shows them untouched."
        ) {
            PixelSettingsNavLink {
                PixelThemeScreenHost()
            } label: {
                HStack(spacing: 6) {
                    PixelSettingsRowLabel(
                        "Theme",
                        icon: .palette,
                        systemImage: "paintpalette",
                        legacyColor: .purple
                    )
                    Spacer(minLength: 8)
                    PixelSettingsValue(macStyle: .secondary) {
                        Text(verbatim: store.theme.name)
                    }
                    .lineLimit(1)
                }
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            PixelSettingsNavLink {
                PixelPilotScreen()
            } label: {
                HStack(spacing: 6) {
                    PixelSettingsRowLabel(
                        "Pilot",
                        icon: .face,
                        systemImage: "person.crop.circle",
                        legacyColor: .pink
                    )
                    Spacer(minLength: 8)
                    PixelSettingsValue(macStyle: .secondary) {
                        Text(verbatim: store.pilotDisplayName)
                    }
                    .lineLimit(1)
                }
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            Button {
                // iOS shows its per-app language picker on the app's Settings page.
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                HStack(spacing: 6) {
                    PixelSettingsRowLabel(
                        "Language",
                        icon: .textA,
                        systemImage: "globe",
                        legacyColor: .blue,
                        subtitle: "Opens iOS Settings for Lo-Bit"
                    )
                    Spacer(minLength: 8)
                    PixelSettingsValue(macStyle: .secondary) {
                        Text(verbatim: Self.currentLanguageName)
                    }
                    .lineLimit(1)
                    PixelIcon(.chevronRight, size: 16, color: Color(pixelHex: store.palette.line))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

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
            .pixelSettingsRowDivider()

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
            .disabled(!store.showsPilot)
            .opacity(store.showsPilot ? 1 : 0.5)
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            PixelSettingsPickerRow(
                selection: $store.coverStyle,
                options: Array(CoverStyle.allCases),
                optionTitle: { style in
                    switch style {
                    case .theme:
                        return LocalizedStringKey("Theme colours")
                    case .pixelOriginal:
                        return LocalizedStringKey("Pixel, original colours")
                    case .original:
                        return LocalizedStringKey("Original")
                    }
                }
            ) {
                PixelSettingsRowLabel(
                    "Covers",
                    icon: .album,
                    systemImage: "photo",
                    legacyColor: .teal
                )
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            PixelSettingsNavLink {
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
            .pixelSettingsRowDivider()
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
        Group {
            #if os(iOS)
            PixelSettingsSection(
                "Cache",
                footer: "Cached tracks let recently-played music load instantly without re-fetching from the server. Cache is automatic, sliding window — the oldest track is replaced when the limit is reached."
            ) {
                cacheRows(maxTracks: maxTracks)
            }
            #else
            Section {
                cacheRows(maxTracks: maxTracks)
            } header: {
                PixelSettingsSectionHeader("Cache")
            } footer: {
                Text("Cached tracks let recently-played music load instantly without re-fetching from the server. Cache is automatic, sliding window — the oldest track is replaced when the limit is reached.")
                    .pixelSettingsFooter()
            }
            #endif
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

    @ViewBuilder
    private func cacheRows(maxTracks: Int) -> some View {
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
            .pixelSettingsRowDivider()
        }

        if let cacheSettings {
            PixelSettingsPickerRow(
                selection: Binding<CacheFormat>(
                    get: { cacheSettings.cacheFormat },
                    set: { newValue in cacheSettings.cacheFormat = newValue }
                ),
                options: Array(CacheFormat.allCases),
                optionTitle: { format in
                    LocalizedStringKey(format.displayName)
                }
            ) {
                PixelSettingsRowLabel(
                    "Format",
                    icon: .speaker,
                    systemImage: "waveform",
                    legacyColor: .purple
                )
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()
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
            .pixelSettingsRowDivider()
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
        .pixelSettingsRowDivider()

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
        .pixelSettingsRowDivider()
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
    @State private var albumsExpanded = false
    @State private var playlistsExpanded = false

    private var cacheSettings: CacheSettings? { container?.cacheSettings }

    var body: some View {
        Group {
            #if os(iOS)
            PixelSettingsSection(
                "Downloads",
                footer: "Downloaded tracks are stored permanently and available offline. Format sets the quality new downloads are fetched at."
            ) {
                pixelDownloadsRows
            }
            #else
            Section {
                downloadsRows
            } header: {
                PixelSettingsSectionHeader("Downloads")
            } footer: {
                Text("Downloaded tracks are stored permanently and available offline. Format sets the quality new downloads are fetched at.")
                    .pixelSettingsFooter()
            }
            #endif
        }
    }

    #if os(iOS)
    private var pixelDownloadsRows: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(spacing: 0) {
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
                PixelDivider()
                PixelSettingsPickerRow(
                    selection: Binding<DownloadFormat>(
                        get: { cacheSettings.downloadFormat },
                        set: { newValue in cacheSettings.downloadFormat = newValue }
                    ),
                    options: Array(DownloadFormat.allCases),
                    optionTitle: { format in
                        LocalizedStringKey(format.displayName)
                    }
                ) {
                    PixelSettingsRowLabel(
                        "Format",
                        icon: .speaker,
                        systemImage: "waveform",
                        legacyColor: .purple
                    )
                }
                .pixelSettingsRow()

                if cacheSettings.downloadFormat != .original {
                    PixelDivider()
                    Toggle(isOn: Binding<Bool>(
                        get: { cacheSettings.downloadConvertsOnlyFLAC },
                        set: { newValue in cacheSettings.downloadConvertsOnlyFLAC = newValue }
                    )) {
                        PixelSettingsRowLabel(
                            "Convert only FLAC",
                            icon: .speaker,
                            systemImage: "waveform.badge.minus",
                            legacyColor: .purple,
                            subtitle: "Other files are downloaded as the original"
                        )
                    }
                    .pixelSettingsToggle()
                    .pixelSettingsRow()
                }
            }

            if !vm.displayAlbums.isEmpty {
                PixelDivider()
                pixelDisclosureButton(
                    title: "Albums (\(vm.displayAlbums.count))",
                    icon: .album,
                    systemImage: "music.note.list",
                    legacyColor: Color.loBitAccent,
                    isExpanded: albumsExpanded,
                    chevronColor: line
                ) {
                    albumsExpanded.toggle()
                }
                if albumsExpanded {
                    ForEach(vm.displayAlbums) { album in
                        PixelDivider()
                        pixelAlbumRow(album, accent2: accent2)
                    }
                }
            }

            if !vm.downloadedPlaylists.isEmpty {
                PixelDivider()
                pixelDisclosureButton(
                    title: "Playlists (\(vm.downloadedPlaylists.count))",
                    icon: .playlist,
                    systemImage: "list.bullet",
                    legacyColor: .indigo,
                    isExpanded: playlistsExpanded,
                    chevronColor: line
                ) {
                    playlistsExpanded.toggle()
                }
                if playlistsExpanded {
                    ForEach(vm.downloadedPlaylists) { playlist in
                        PixelDivider()
                        pixelPlaylistRow(playlist, accent2: accent2)
                    }
                }
            }

            if vm.displayAlbums.isEmpty && vm.downloadedPlaylists.isEmpty {
                PixelDivider()
                PixelSettingsMessageText("No downloaded content.", macFootnote: true)
                    .pixelSettingsRow()
            }

            PixelDivider()
            Button {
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
        }
    }

    private func pixelDisclosureButton(
        title: LocalizedStringKey,
        icon: PixelIconName,
        systemImage: String,
        legacyColor: Color,
        isExpanded: Bool,
        chevronColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                PixelSettingsRowLabel(
                    title,
                    icon: icon,
                    systemImage: systemImage,
                    legacyColor: legacyColor
                )
                Spacer(minLength: 8)
                PixelIcon(isExpanded ? .chevronDown : .chevronRight, size: 16, color: chevronColor)
            }
            .pixelSettingsRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
    }

    private func pixelAlbumRow(_ album: DownloadedAlbumDisplay, accent2: Color) -> some View {
        HStack(spacing: 8) {
            PixelCoverArt(coverArtId: album.coverArtId ?? album.albumId)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                PixelSettingsNestedTitle(Text(album.name))
                if let total = album.totalTracksCount {
                    PixelSettingsNestedSubtitle(Text("\(album.downloadedTracksCount)/\(total) tracks"))
                } else {
                    PixelSettingsNestedSubtitle(Text("\(album.downloadedTracksCount) tracks"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task { await vm.removeAlbum(album) }
            } label: {
                PixelFormGlyph(.trash, size: 24, color: accent2)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Remove \(album.name)"))
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(minHeight: 62)
    }

    private func pixelPlaylistRow(_ playlist: DownloadedPlaylistDTO, accent2: Color) -> some View {
        HStack(spacing: 8) {
            PixelCoverArt(coverArtId: playlist.playlistId)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                PixelSettingsNestedTitle(Text(playlist.name))
                PixelSettingsNestedSubtitle(Text("\(playlist.tracksCount)/\(playlist.totalTracksCount) tracks"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task { await vm.removePlaylist(playlist) }
            } label: {
                PixelFormGlyph(.trash, size: 24, color: accent2)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Remove \(playlist.name)"))
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(minHeight: 62)
    }
    #else
    @ViewBuilder
    private var downloadsRows: some View {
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
            PixelSettingsPickerRow(
                selection: Binding<DownloadFormat>(
                    get: { cacheSettings.downloadFormat },
                    set: { newValue in cacheSettings.downloadFormat = newValue }
                ),
                options: Array(DownloadFormat.allCases),
                optionTitle: { format in
                    LocalizedStringKey(format.displayName)
                }
            ) {
                PixelSettingsRowLabel(
                    "Format",
                    icon: .speaker,
                    systemImage: "waveform",
                    legacyColor: .purple
                )
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()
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
                    .pixelSettingsRowDivider()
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
            .pixelSettingsRowDivider()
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
                    .pixelSettingsRowDivider()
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
            .pixelSettingsRowDivider()
        }

        if vm.displayAlbums.isEmpty && vm.downloadedPlaylists.isEmpty {
            PixelSettingsMessageText("No downloaded content.", macFootnote: true)
                .pixelSettingsRow()
                .pixelSettingsRowDivider()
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
        .pixelSettingsRowDivider()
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
    #endif
}

/// Observes the store so the Theme screen updates live after an import or a removal.
private struct PixelThemeScreenHost: View {
    var body: some View {
        let store = ThemeStore.shared
        PixelThemeScreen(
            themes: store.installed,
            selectedId: store.theme.id,
            onSelect: { store.select($0) },
            onImported: { store.addInstalledTheme($0) },
            onRemove: { store.removeInstalledTheme(id: $0) }
        )
    }
}
