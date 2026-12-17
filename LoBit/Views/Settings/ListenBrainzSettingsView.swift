// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct ListenBrainzSettingsView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ListenBrainzSettingsViewModel?
    @State private var showForgetAlert = false
    @State private var showForgetScrobblingAlert = false

    var body: some View {
        Group {
            if let vm = viewModel {
                #if os(iOS)
                pixelContent(vm: vm)
                #else
                legacyForm(vm: vm)
                #endif
            } else {
                loadingView
            }
        }
        .pixelConfirmationDialog(
            "Forget ListenBrainz Account?",
            isPresented: $showForgetAlert,
            message: "Your username will be removed. You can reconnect anytime.",
            confirmTitle: "Forget",
            isDestructive: true,
            onConfirm: {
                if let vm = viewModel {
                    Task { await vm.resetCredentials() }
                }
            }
        )
        .pixelConfirmationDialog(
            "Forget Scrobbling Credentials?",
            isPresented: $showForgetScrobblingAlert,
            message: "Your token will be removed and scrobbling disabled. You can reconnect anytime.",
            confirmTitle: "Forget",
            isDestructive: true,
            onConfirm: {
                if let vm = viewModel {
                    Task { await vm.resetScrobblingToken() }
                }
            }
        )
        #if os(iOS)
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .pixelBackButton()
        #else
        .navigationTitle("ListenBrainz")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        #endif
        .task {
            guard let container else { return }
            if viewModel == nil {
                viewModel = ListenBrainzSettingsViewModel(service: container.listenBrainzService)
            }
            await viewModel?.refreshSnapshot()
            await viewModel?.refreshScrobblingSnapshot()
        }
    }

    @ViewBuilder
    private var loadingView: some View {
        #if os(iOS)
        ZStack {
            PixelGridBackground()
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #else
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    // MARK: - Legacy form (macOS)

    #if os(macOS)
    private func legacyForm(vm: ListenBrainzSettingsViewModel) -> some View {
        Form {
            aboutSection()
            connectionSection(vm: vm)
            scrobblingToggleSection(vm: vm)
            scrobblingConfigSection(vm: vm)
        }
        .formStyle(.grouped)
    }
    #endif

    // MARK: - Pixel screen (iOS)

    #if os(iOS)
    private func pixelContent(vm: ListenBrainzSettingsViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("ListenBrainz")
                pixelAboutCard
                pixelConnectionSection(vm: vm)
                pixelScrobblingToggleSection(vm: vm)
                pixelScrobblingConfigSection(vm: vm)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("About ListenBrainz")
            PixelPanel(padding: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ListenBrainz is an open-source music scrobbling and recommendation service by the MetaBrainz Foundation. Lo-Bit can submit your listening history and surface personalized fresh releases and similar artists.")
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        ExternalLinkOpener.open(LoBitURLs.listenBrainz)
                    } label: {
                        Text("Visit ListenBrainz →")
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
    }

    @ViewBuilder
    private func pixelConnectionSection(vm: ListenBrainzSettingsViewModel) -> some View {
        let snap = vm.snapshot
        if snap.isEnabled, let username = snap.username {
            pixelConnectedSection(vm: vm, username: username, status: snap.validationStatus)
        } else if let username = snap.username {
            pixelPreviouslyConnectedSection(vm: vm, username: username)
        } else {
            pixelNotConnectedSection(vm: vm)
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

    private func pixelStrongValue(_ value: String) -> some View {
        Text(verbatim: value)
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.text))
            .lineLimit(1)
    }

    private func pixelActionRow(
        _ title: LocalizedStringKey,
        isDanger: Bool = false,
        isWorking: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let palette = ThemeStore.shared.palette
        let color = Color(pixelHex: isDanger ? palette.accent2 : palette.accent)
        return Button(action: action) {
            HStack(spacing: 8) {
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(color)
                }
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(color)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity((isDisabled && !isWorking) ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    private func pixelStatusBadge(for status: ValidationStatus) -> some View {
        let palette = ThemeStore.shared.palette
        let color: Color
        switch status {
        case .valid:
            color = Color(pixelHex: palette.accent)
        case .validating, .unknown:
            color = Color(pixelHex: palette.dim)
        case .invalid:
            color = Color(pixelHex: palette.accent2)
        }
        return HStack(spacing: 6) {
            Rectangle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(verbatim: statusLabel(for: status))
                .pixelFont(.label)
                .foregroundStyle(color)
                .lineLimit(1)
        }
    }

    private func pixelErrorFoot(_ text: String) -> some View {
        Text(verbatim: text)
            .pixelFont(.caption)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.accent2))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 6)
    }

    private func pixelNotConnectedSection(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        let palette = ThemeStore.shared.palette

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Recommendations Account")
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    PixelTextField(
                        "Username",
                        text: $vm.usernameInput,
                        placeholder: "Username",
                        keyboardType: .asciiCapable
                    )
                    .onChange(of: vm.usernameInput) { _, _ in
                        vm.validateUsernameInputLocally()
                    }
                    PixelDivider()
                    Button {
                        Task { await vm.connect() }
                    } label: {
                        HStack(spacing: 8) {
                            if vm.isProcessing {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(Color(pixelHex: palette.bg))
                            }
                            Text("Connect")
                                .pixelFont(.body)
                        }
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.pixel)
                    .disabled(vm.usernameInput.isEmpty || vm.usernameInputValidationError != nil || vm.isProcessing)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    if let error = vm.userFacingError {
                        PixelFormErrorText(verbatim: error)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 12)
                    }
                }
                .padding(.vertical, 2)
            }
            if let error = vm.usernameInputValidationError {
                pixelErrorFoot(error)
            } else {
                PixelFormHintText("Enter your ListenBrainz username to enable music recommendations.")
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
            }
        }
    }

    private func pixelConnectedSection(
        vm: ListenBrainzSettingsViewModel,
        username: String,
        status: ValidationStatus
    ) -> some View {
        let palette = ThemeStore.shared.palette

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Recommendations Account")
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    pixelKVRow("Connected as") {
                        pixelStrongValue(username)
                    }
                    PixelDivider()
                    pixelKVRow("Status") {
                        pixelStatusBadge(for: status)
                    }
                }
                .padding(.vertical, 2)
            }
            if let error = vm.userFacingError {
                pixelErrorFoot(error)
            }
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    if case .invalid = status {
                        pixelActionRow("Retry connection", isWorking: vm.isProcessing, isDisabled: vm.isProcessing) {
                            Task { await vm.revalidate() }
                        }
                        PixelDivider()
                    }
                    pixelActionRow("Disconnect", isWorking: vm.isProcessing, isDisabled: vm.isProcessing) {
                        Task { await vm.disconnect() }
                    }
                    PixelDivider()
                    pixelActionRow("Forget username", isDanger: true) {
                        showForgetAlert = true
                    }
                }
                .padding(.vertical, 2)
            }
            .padding(.top, 12)
        }
    }

    private func pixelPreviouslyConnectedSection(
        vm: ListenBrainzSettingsViewModel,
        username: String
    ) -> some View {
        let palette = ThemeStore.shared.palette

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Recommendations Account")
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    pixelKVRow("Previously connected as") {
                        pixelStrongValue(username)
                    }
                    PixelDivider()
                    Button {
                        vm.usernameInput = username
                        Task { await vm.connect() }
                    } label: {
                        HStack(spacing: 8) {
                            if vm.isProcessing {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(Color(pixelHex: palette.bg))
                            }
                            Text("Reconnect")
                                .pixelFont(.body)
                        }
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.pixel)
                    .disabled(vm.isProcessing)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    PixelDivider()
                    pixelActionRow("Forget username", isDanger: true) {
                        showForgetAlert = true
                    }
                }
                .padding(.vertical, 2)
            }
            if let error = vm.userFacingError {
                pixelErrorFoot(error)
            }
        }
    }

    private func pixelScrobblingToggleSection(vm: ListenBrainzSettingsViewModel) -> some View {
        PixelSettingsSection(
            "Scrobbling",
            footer: "If your server already relays listens to ListenBrainz, leave this disabled to avoid duplicate scrobbles."
        ) {
            Toggle(
                isOn: Binding(
                    get: { vm.isScrobblingToggleOn },
                    set: { on in Task { await vm.toggleScrobbling(on) } }
                )
            ) {
                Text("Submit listens to ListenBrainz")
                    .pixelFont(.body)
            }
            .pixelSettingsToggle()
            .pixelSettingsRow()
        }
    }

    @ViewBuilder
    private func pixelScrobblingConfigSection(vm: ListenBrainzSettingsViewModel) -> some View {
        if case .connected(let username) = vm.scrobblingConnectionState {
            pixelScrobblingConnectedSection(vm: vm, username: username)
        } else if vm.isScrobblingToggleOn {
            pixelScrobblingInputSection(vm: vm)
        }
    }

    private func pixelScrobblingConnectedSection(
        vm: ListenBrainzSettingsViewModel,
        username: String?
    ) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)
        let isActive = vm.scrobblingSnapshot.isEnabled

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Token")
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    pixelKVRow("Connected as") {
                        pixelStrongValue(username ?? "ListenBrainz")
                    }
                    PixelDivider()
                    pixelKVRow("Scrobbling") {
                        Text(isActive ? "Active" : "Paused")
                            .pixelFont(.label)
                            .foregroundStyle(isActive ? accent : dim)
                            .lineLimit(1)
                    }
                    PixelDivider()
                    pixelActionRow("Replace token") {
                        vm.startTokenReplacement()
                    }
                }
                .padding(.vertical, 2)
            }
            PixelPanel(padding: 0) {
                pixelActionRow(
                    "Forget credentials",
                    isDanger: true,
                    isDisabled: vm.isScrobblingProcessing
                ) {
                    showForgetScrobblingAlert = true
                }
                .padding(.vertical, 2)
            }
            .padding(.top, 12)
        }
    }

    private func pixelScrobblingInputSection(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        let palette = ThemeStore.shared.palette
        let bg = Color(pixelHex: palette.bg)

        return PixelSettingsSection(
            "Token",
            footer: "Find your user token at listenbrainz.org → Profile → Music Services & API."
        ) {
            VStack(spacing: 0) {
                PixelTextField(
                    "User token",
                    text: $vm.tokenInput,
                    placeholder: "User token",
                    isSecure: true,
                    showsSecureToggle: false,
                    textContentType: .password
                )
                PixelDivider()
                PixelTextField(
                    "Server URL",
                    text: $vm.serverURLInput,
                    placeholder: "Server URL",
                    keyboardType: .URL
                )
                PixelDivider()
                Button {
                    Task { await vm.validateScrobblingToken() }
                } label: {
                    HStack(spacing: 8) {
                        if case .validating = vm.scrobblingConnectionState {
                            ProgressView()
                                .controlSize(.small)
                                .tint(bg)
                        }
                        Text("Validate")
                            .pixelFont(.body)
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.pixel)
                .disabled(vm.tokenInput.isEmpty || vm.isScrobblingProcessing)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 12)
                if case .failed(let message) = vm.scrobblingConnectionState {
                    PixelFormErrorText(verbatim: message)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
        }
    }
    #endif

    // MARK: - Legacy sections

    private func aboutSection() -> some View {
        Section {
            Text("ListenBrainz is an open-source music scrobbling and recommendation service by the MetaBrainz Foundation. Lo-Bit can submit your listening history and surface personalized fresh releases and similar artists.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Visit ListenBrainz →") {
                ExternalLinkOpener.open(LoBitURLs.listenBrainz)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .font(.footnote)
        } header: {
            Text("About ListenBrainz")
        }
    }

    // MARK: - Recommendations connection

    @ViewBuilder
    private func connectionSection(vm: ListenBrainzSettingsViewModel) -> some View {
        let snap = vm.snapshot
        if snap.isEnabled, let username = snap.username {
            connectedSection(vm: vm, username: username, status: snap.validationStatus)
        } else if let username = snap.username {
            previouslyConnectedSection(vm: vm, username: username)
        } else {
            notConnectedSection(vm: vm)
        }
    }

    private func notConnectedSection(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        return Section {
            TextField("Username", text: $vm.usernameInput)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.asciiCapable)
                #endif
                .onChange(of: vm.usernameInput) { _, _ in
                    vm.validateUsernameInputLocally()
                }

            Button {
                Task { await vm.connect() }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    if vm.isProcessing {
                        ProgressView().scaleEffect(0.8)
                    }
                    Text("Connect")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LoBitColors.accent)
            .disabled(vm.usernameInput.isEmpty || vm.usernameInputValidationError != nil || vm.isProcessing)

            if let error = vm.userFacingError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Recommendations Account")
        } footer: {
            if let error = vm.usernameInputValidationError {
                Text(error).foregroundStyle(.red)
            } else {
                Text("Enter your ListenBrainz username to enable music recommendations.")
            }
        }
    }

    @ViewBuilder
    private func connectedSection(
        vm: ListenBrainzSettingsViewModel,
        username: String,
        status: ValidationStatus
    ) -> some View {
        Section {
            LabeledContent("Connected as") {
                Text(username).fontWeight(.medium)
            }
            LabeledContent("Status") {
                statusBadge(for: status)
            }
            if case .invalid = status {
                Button {
                    Task { await vm.revalidate() }
                } label: {
                    HStack(spacing: LoBitSpacing.s) {
                        if vm.isProcessing { ProgressView().scaleEffect(0.8) }
                        Text("Retry connection")
                    }
                }
                .disabled(vm.isProcessing)
            }
            if let error = vm.userFacingError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Recommendations Account")
        }

        Section {
            Button {
                Task { await vm.disconnect() }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    if vm.isProcessing { ProgressView().scaleEffect(0.8) }
                    Text("Disconnect")
                }
            }
            .disabled(vm.isProcessing)

            Button("Forget username", role: .destructive) {
                showForgetAlert = true
            }
        }
    }

    @ViewBuilder
    private func previouslyConnectedSection(vm: ListenBrainzSettingsViewModel, username: String) -> some View {
        Section {
            LabeledContent("Previously connected as") {
                Text(username).fontWeight(.medium)
            }

            Button {
                vm.usernameInput = username
                Task { await vm.connect() }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    if vm.isProcessing { ProgressView().scaleEffect(0.8) }
                    Text("Reconnect")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LoBitColors.accent)
            .disabled(vm.isProcessing)

            Button("Forget username", role: .destructive) {
                showForgetAlert = true
            }

            if let error = vm.userFacingError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Recommendations Account")
        }
    }

    // MARK: - Scrobbling

    private func scrobblingToggleSection(vm: ListenBrainzSettingsViewModel) -> some View {
        Section {
            Toggle(
                "Submit listens to ListenBrainz",
                isOn: Binding(
                    get: { vm.isScrobblingToggleOn },
                    set: { on in Task { await vm.toggleScrobbling(on) } }
                )
            )
        } header: {
            Text("Scrobbling")
        } footer: {
            Text("If your server already relays listens to ListenBrainz, leave this disabled to avoid duplicate scrobbles.")
        }
    }

    @ViewBuilder
    private func scrobblingConfigSection(vm: ListenBrainzSettingsViewModel) -> some View {
        if case .connected(let username) = vm.scrobblingConnectionState {
            scrobblingConnectedSection(vm: vm, username: username)
        } else if vm.isScrobblingToggleOn {
            scrobblingInputSection(vm: vm)
        }
    }

    private func scrobblingInputSection(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        return Section {
            SecureField("User token", text: $vm.tokenInput)
                .autocorrectionDisabled()
                #if os(iOS)
                .textContentType(.password)
                #endif

            TextField("Server URL", text: $vm.serverURLInput)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                #endif

            Button {
                Task { await vm.validateScrobblingToken() }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    if case .validating = vm.scrobblingConnectionState {
                        ProgressView().scaleEffect(0.8)
                    }
                    Text("Validate")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LoBitColors.accent)
            .disabled(vm.tokenInput.isEmpty || vm.isScrobblingProcessing)

            if case .failed(let message) = vm.scrobblingConnectionState {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Token")
        } footer: {
            Text("Find your user token at listenbrainz.org → Profile → Music Services & API.")
        }
    }

    @ViewBuilder
    private func scrobblingConnectedSection(vm: ListenBrainzSettingsViewModel, username: String?) -> some View {
        Section {
            LabeledContent("Connected as") {
                Text(username ?? "ListenBrainz").fontWeight(.medium)
            }
            LabeledContent("Scrobbling") {
                Text(vm.scrobblingSnapshot.isEnabled ? "Active" : "Paused")
                    .foregroundStyle(vm.scrobblingSnapshot.isEnabled ? .green : .secondary)
            }
            Button("Replace token") {
                vm.startTokenReplacement()
            }
        } header: {
            Text("Token")
        }

        Section {
            Button("Forget credentials", role: .destructive) {
                showForgetScrobblingAlert = true
            }
            .disabled(vm.isScrobblingProcessing)
        }
    }

    // MARK: - Status badge

    private func statusBadge(for status: ValidationStatus) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(statusColor(for: status))
                .frame(width: 8, height: 8)
            Text(statusLabel(for: status))
                .font(.caption)
                .foregroundStyle(statusColor(for: status))
        }
    }

    private func statusColor(for status: ValidationStatus) -> Color {
        switch status {
        case .valid:            .green
        case .validating, .unknown: .orange
        case .invalid:          .red
        }
    }

    private func statusLabel(for status: ValidationStatus) -> String {
        switch status {
        case .valid:      "Connected"
        case .validating: "Validating…"
        case .unknown:    "Validation pending"
        case .invalid:    "Connection issue"
        }
    }
}
