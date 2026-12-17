// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftMuse
import OSLog

/// Connects the active server to its AudioMuse-AI instance, which is what powers the weekly mood
/// playlists.
///
/// Per server rather than global: AudioMuse returns the media server's own track ids, so an
/// instance analysing a different library would hand back ids that resolve to nothing here.
struct AudioMuseSettingsView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var urlInput = ""
    @State private var tokenInput = ""
    @State private var isTesting = false
    @State private var testResult: TestResult?
    @State private var lastRefresh: Date?
    @State private var lastSource: MoodSourceKind?
    @State private var showDisconnectAlert = false
    @State private var isRebuilding = false
    @State private var didLoad = false

    private enum TestResult: Equatable {
        case success(trackCount: Int)
        case failure(String)
    }

    private var activeServer: ServerSnapshot? { container?.serverState.activeServer }
    private var isConnected: Bool { activeServer?.audioMuseURL?.isEmpty == false }

    var body: some View {
        Group {
            #if os(iOS)
            pixelContent
            #else
            legacyForm
            #endif
        }
        .pixelConfirmationDialog(
            "Disconnect AudioMuse?",
            isPresented: $showDisconnectAlert,
            message: "The mood playlists already on your server are left untouched. They will keep updating from your library tags instead.",
            confirmTitle: "Disconnect",
            isDestructive: true,
            onConfirm: { Task { await disconnect() } }
        )
        #if os(iOS)
        .loBitContentWidth()
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .pixelBackButton()
        #else
        .navigationTitle("AudioMuse")
        .navigationBarTitleDisplayModeInline()
        #endif
        .task {
            guard !didLoad else { return }
            didLoad = true
            urlInput = activeServer?.audioMuseURL ?? ""
            tokenInput = (try? await container?.serverService.activeCredentials())??.audioMuseToken ?? ""
            await loadLastRefresh()
        }
    }

    // MARK: - Pixel screen (iOS)

    #if os(iOS)
    private var pixelContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("AudioMuse")
                pixelAboutCard
                if activeServer == nil {
                    pixelNoServerPanel
                } else {
                    pixelConnectionSection
                    pixelStatusSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
        .pixelScanlines()
        .miniPlayerBottomMargin()
        .loBitContentWidth()
    }

    private var pixelAboutCard: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        return PixelPanel(padding: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("AudioMuse-AI analyses how your music actually sounds, which lets Lo-Bit build a playlist for a mood rather than for a tag.")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                // Said up front, because the moods appear whether or not the user connects anything, and
                // somebody seeing them without AudioMuse deserves to know they are on the weaker path.
                Text("Without it, mood playlists still work, built from your library's genre, BPM and mood tags. The match is rougher.")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                // Pre-empts a common confusion: Instant Mix looks like it should use this connection but
                // does not. It goes through the server's own AudioMuse plugin (getSimilarSongs), so it
                // works — and is unaffected by whether this is connected.
                Text("This connection is only for mood playlists. Instant Mix and similar-song features use your server's own AudioMuse plugin, separately.")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: URL(string: "https://github.com/NeptuneHub/AudioMuse-AI")!) {
                    Text("Learn about AudioMuse-AI →")
                        .pixelFont(.caption)
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private var pixelNoServerPanel: some View {
        PixelPanel(padding: 0) {
            Text("No server configured.")
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
                .pixelSettingsRow()
        }
        .padding(.top, 16)
    }

    private var pixelConnectionSection: some View {
        let palette = ThemeStore.shared.palette
        let bg = Color(pixelHex: palette.bg)
        let buttonLabel: LocalizedStringKey = isConnected ? "Test and Update" : "Connect"

        return PixelSettingsSection(
            "Server",
            footer: "Leave the token empty if your AudioMuse instance runs without authentication."
        ) {
            VStack(spacing: 0) {
                // `verbatim` placeholder so the sample address is not extracted as a translatable key —
                // a URL reads the same in every language.
                PixelTextField(
                    "Server URL",
                    text: $urlInput,
                    placeholder: "http://nas.local:8000",
                    keyboardType: .URL,
                    textContentType: .URL
                )
                PixelDivider()
                PixelTextField(
                    "API token (optional)",
                    text: $tokenInput,
                    placeholder: "API token (optional)",
                    isSecure: true,
                    textContentType: .password
                )
                PixelDivider()
                Button {
                    Task { await testAndSave() }
                } label: {
                    HStack(spacing: 8) {
                        Text(buttonLabel)
                            .pixelFont(.body)
                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                                .tint(bg)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.pixel)
                .disabled(urlInput.trimmingCharacters(in: .whitespaces).isEmpty || isTesting)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
                if let testResult {
                    PixelDivider()
                    pixelTestResult(testResult)
                }
            }
        }
    }

    @ViewBuilder
    private func pixelTestResult(_ result: TestResult) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        switch result {
        case .success(let count):
            HStack(alignment: .top, spacing: 8) {
                PixelIcon(.check, size: 24, color: accent)
                Text("Connected — \(count) tracks matched a test search.")
                    .pixelFont(.caption)
                    .foregroundStyle(accent)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
        case .failure(let message):
            HStack(alignment: .top, spacing: 8) {
                PixelFormGlyph(.warning, size: 24, color: accent2)
                Text(verbatim: message)
                    .pixelFont(.caption)
                    .foregroundStyle(accent2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
    }

    private var pixelStatusSection: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)
        let strongColor = isConnected ? text : dim

        return PixelSettingsSection(
            "Status",
            footer: "Mood playlists refresh once a week, from Wednesday onwards, the next time you open Lo-Bit."
        ) {
            VStack(spacing: 0) {
                pixelKVRow("Matching") {
                    Text(matchingLabel)
                        .pixelFont(.label)
                        .foregroundStyle(strongColor)
                        .lineLimit(1)
                }
                PixelDivider()
                pixelKVRow("Last refresh") {
                    lastRefreshValue(strongColor: strongColor)
                }
                if isConnected {
                    PixelDivider()
                    pixelDisconnectRow(accent2: accent2)
                }
            }
        }
    }

    private var matchingLabel: LocalizedStringKey {
        switch lastSource {
        case .sonic: return "Sonic analysis"
        case .tags: return "Library tags"
        case nil: return "Library tags"
        }
    }

    @ViewBuilder
    private func lastRefreshValue(strongColor: Color) -> some View {
        if isRebuilding {
            ProgressView()
                .controlSize(.small)
        } else if let lastRefresh {
            Text(lastRefresh, format: .relative(presentation: .named))
                .pixelFont(.label)
                .foregroundStyle(strongColor)
                .lineLimit(1)
        } else {
            Text("Not yet")
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
                .lineLimit(1)
        }
    }

    private func pixelKVRow<Value: View>(
        _ label: LocalizedStringKey,
        @ViewBuilder value: () -> Value
    ) -> some View {
        let text = Color(pixelHex: ThemeStore.shared.palette.text)
        return HStack(alignment: .center, spacing: 8) {
            Text(label)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
            Spacer(minLength: 8)
            value()
        }
        .pixelSettingsRow()
    }

    private func pixelDisconnectRow(accent2: Color) -> some View {
        Button {
            showDisconnectAlert = true
        } label: {
            HStack(spacing: 0) {
                Text("Disconnect")
                    .pixelFont(.body)
                    .foregroundStyle(accent2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    #endif

    // MARK: - Legacy form (macOS)

    #if os(macOS)
    private var legacyForm: some View {
        Form {
            aboutSection
            if activeServer == nil {
                Section { Text("No server configured.").foregroundStyle(.secondary) }
            } else {
                connectionSection
                statusSection
            }
        }
    }
    #endif

    // MARK: - Sections

    private var aboutSection: some View {
        Section {
            Text("AudioMuse-AI analyses how your music actually sounds, which lets Lo-Bit build a playlist for a mood rather than for a tag.")
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
            // Said up front, because the moods appear whether or not the user connects anything, and
            // somebody seeing them without AudioMuse deserves to know they are on the weaker path.
            Text("Without it, mood playlists still work, built from your library's genre, BPM and mood tags. The match is rougher.")
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
            // Pre-empts a common confusion: Instant Mix looks like it should use this connection but
            // does not. It goes through the server's own AudioMuse plugin (getSimilarSongs), so it
            // works — and is unaffected by whether this is connected.
            Text("This connection is only for mood playlists. Instant Mix and similar-song features use your server's own AudioMuse plugin, separately.")
                .font(.loBitCaption)
                .foregroundStyle(.secondary)
            Link("Learn about AudioMuse-AI →", destination: URL(string: "https://github.com/NeptuneHub/AudioMuse-AI")!)
                .font(.loBitCaption)
        }
    }

    private var connectionSection: some View {
        Section {
            // `verbatim` so the sample address is not extracted as a translatable key — a URL reads
            // the same in every language.
            TextField("", text: $urlInput, prompt: Text(verbatim: "http://nas.local:8000"))
                .textContentType(.URL)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                #endif
            SecureField("API token (optional)", text: $tokenInput)
                .textContentType(.password)
                .autocorrectionDisabled()

            Button {
                Task { await testAndSave() }
            } label: {
                HStack {
                    Text(isConnected ? "Test and Update" : "Connect")
                    if isTesting {
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .disabled(urlInput.trimmingCharacters(in: .whitespaces).isEmpty || isTesting)

            if let testResult {
                switch testResult {
                case .success(let count):
                    Label("Connected — \(count) tracks matched a test search.", systemImage: "checkmark.circle")
                        .font(.loBitCaption)
                        .foregroundStyle(.green)
                case .failure(let message):
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.loBitCaption)
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text("Server")
        } footer: {
            // The token is genuinely optional: an instance started with AUTH_ENABLED=false accepts
            // unauthenticated requests, and saying so saves the user hunting for a token they have not got.
            Text("Leave the token empty if your AudioMuse instance runs without authentication.")
        }
    }

    private var statusSection: some View {
        Section {
            LabeledContent("Matching") {
                switch lastSource {
                case .sonic: Text("Sonic analysis")
                case .tags:  Text("Library tags")
                case nil:    Text("Library tags").foregroundStyle(.secondary)
                }
            }
            LabeledContent("Last refresh") {
                if isRebuilding {
                    ProgressView().controlSize(.small)
                } else if let lastRefresh {
                    Text(lastRefresh, format: .relative(presentation: .named))
                } else {
                    Text("Not yet")
                        .foregroundStyle(.secondary)
                }
            }
            if isConnected {
                Button("Disconnect", role: .destructive) { showDisconnectAlert = true }
            }
        } footer: {
            // Not "every Wednesday": iOS decides when background work runs, so the honest promise is
            // the weekday it targets plus the fact that opening the app catches up.
            Text("Mood playlists refresh once a week, from Wednesday onwards, the next time you open Lo-Bit.")
        }
    }

    // MARK: - Actions

    /// Saves only after a successful round-trip, so a typo in the URL cannot silently disable the
    /// feature until the next Wednesday reveals it.
    private func testAndSave() async {
        guard let container, let server = activeServer else { return }
        isTesting = true
        testResult = nil
        defer { isTesting = false }

        let url = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let museConfig = SwiftMuseConfiguration(
            urlString: url,
            token: token.isEmpty ? nil : token,
            serverScoping: .defaultServer,
            logSubsystem: "com.sbaurizio.lobit.moodplaylists"
        ) else {
            testResult = .failure(String(localized: "That does not look like a valid address."))
            return
        }
        let client = SwiftMuseClient(configuration: museConfig)

        do {
            // Goes through the PROVIDER, not the bare client, so the test exercises exactly what the
            // weekly sync will do — including recovering tracks whose ids the music server cannot
            // match. Testing the client alone would pass on ids that later turn out unusable.
            let provider = AudioMuseTrackProvider(
                client: client,
                resolver: SubsonicTrackResolver(libraryService: container.libraryService)
            )
            let tracks = try await provider.trackIds(for: .chill, limit: 5)
            // Logged because the on-screen result says whether it worked, never why. The id format
            // is the one thing that decides between "connected" and "connected but useless".
            Logger.moodPlaylists.info("[AUDIOMUSE-TEST] \(tracks.count, privacy: .public) usable tracks, ids=\(tracks.prefix(3).joined(separator: ","), privacy: .public)")
            guard !tracks.isEmpty else {
                testResult = .failure(String(localized: "Connected, but the search returned nothing. Has the sonic analysis been run?"))
                return
            }
            try await container.serverService.setAudioMuseConfig(serverId: server.id, urlString: url, token: token)
            testResult = .success(trackCount: tracks.count)
            // Rebuild at once. The moods are already synced for this week, so without this the
            // playlists would keep their tag-built contents until Wednesday and the connection would
            // look like it had done nothing.
            await rebuildPlaylists()
        } catch MoodProviderError.internalIdsOnly {
            // Reached only when the by-name recovery ALSO found nothing, which points at the two
            // libraries genuinely holding different music rather than at the id mismatch.
            Logger.moodPlaylists.warning("[AUDIOMUSE-TEST] failed: internalIdsOnly")
            testResult = .failure(String(localized: "AudioMuse found tracks, but none of them exist in your music library. Is it analysing the same collection?"))
        } catch let error as SwiftMuseError {
            Logger.moodPlaylists.warning("[AUDIOMUSE-TEST] failed: \(String(describing: error), privacy: .public)")
            testResult = .failure(message(for: error))
        } catch {
            Logger.moodPlaylists.warning("[AUDIOMUSE-TEST] failed: \(error, privacy: .public)")
            testResult = .failure(error.localizedDescription)
        }
    }

    private func disconnect() async {
        guard let container, let server = activeServer else { return }
        try? await container.serverService.setAudioMuseConfig(serverId: server.id, urlString: nil, token: nil)
        urlInput = ""
        tokenInput = ""
        testResult = nil
        // Rebuild from tags rather than forgetting everything: the playlists stay, they just go back
        // to the weaker source. Clearing local state would strand them and create duplicates later.
        await rebuildPlaylists()
    }

    /// Regenerates all five playlists from whichever source is now configured.
    private func rebuildPlaylists() async {
        guard let container, let server = activeServer else { return }
        isRebuilding = true
        defer { isRebuilding = false }
        _ = await container.moodPlaylistService.rebuildNow(serverId: server.id.uuidString)
        await loadLastRefresh()
    }

    private func loadLastRefresh() async {
        guard let container, let server = activeServer else { return }
        lastRefresh = await container.moodPlaylistService.lastRefresh(serverId: server.id.uuidString)
        lastSource = await container.moodPlaylistService.lastSource(serverId: server.id.uuidString)
    }

    private func message(for error: SwiftMuseError) -> String {
        switch error {
        case .searchDisabled(let serverMessage):
            return serverMessage ?? String(localized: "Sonic search is switched off on this AudioMuse instance.")
        case .notAnalysed:
            return String(localized: "AudioMuse has not analysed your library yet. Run an analysis, then try again.")
        case .unauthorized:
            return String(localized: "The API token was rejected.")
        case .badURL:
            return String(localized: "That does not look like a valid address.")
        // Technical fallbacks, surfaced verbatim like the transport/decoding details below rather
        // than localised — they are diagnostics, not guidance.
        case .httpError(let statusCode):
            return "HTTP \(statusCode)"
        case .transport(let detail), .decoding(let detail):
            return detail
        }
    }
}
