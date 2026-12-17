// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct EditServerView: View {
    @Bindable var viewModel: EditServerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showDiscardAlert = false
    @State private var isPasswordRevealed = false
    @State private var isHeadersExpanded = false

    var body: some View {
        Group {
            if viewModel.isLoadingCredentials {
                loadingView
            } else {
                #if os(iOS)
                pixelScreen
                #else
                form
                #endif
            }
        }
        #if os(iOS)
        .loBitContentWidth()
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        #else
        .navigationTitle("Server Configuration")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") {
                    if viewModel.hasUnsavedChanges {
                        showDiscardAlert = true
                    } else {
                        dismiss()
                    }
                }
            }
        }
        #endif
        .pixelConfirmationDialog(
            "Discard Changes?",
            isPresented: $showDiscardAlert,
            message: "Your unsaved changes will be lost.",
            confirmTitle: "Discard",
            isDestructive: true,
            onConfirm: { dismiss() },
            cancelTitle: "Keep Editing"
        )
        .task {
            await viewModel.loadCredentials()
        }
    }

    @ViewBuilder
    private var loadingView: some View {
        #if os(iOS)
        ZStack {
            PixelGridBackground()
            ProgressView()
        }
        .pixelBackButton()
        #else
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    // MARK: - Pixel screen (iOS)

    #if os(iOS)
    /// Uses the shared pixel back button while clean; with unsaved changes the toolbar chevron
    /// opens the discard confirmation instead of popping, as before.
    @ViewBuilder
    private var pixelScreen: some View {
        if viewModel.hasUnsavedChanges {
            pixelScroll
                .navigationBarBackButtonHidden(true)
                .disablesSwipeBack()
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button {
                            showDiscardAlert = true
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
        } else {
            pixelScroll
                .pixelBackButton()
        }
    }

    private var pixelScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Server Configuration")
                pixelServerSection
                pixelCredentialsSection
                pixelErrorSection
                pixelCustomHeadersSection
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            pixelSaveBar
        }
    }

    private var pixelServerSection: some View {
        PixelSettingsSection("Server") {
            PixelTextField(
                "Server URL",
                text: $viewModel.serverURL,
                placeholder: "https://music.example.com",
                error: pixelInvalidURLError,
                warning: pixelHTTPWarning,
                keyboardType: .URL
            )
        }
    }

    private var pixelCredentialsSection: some View {
        PixelSettingsSection("Credentials") {
            PixelTextField(
                "Username",
                text: $viewModel.username,
                placeholder: "Username"
            )
            PixelDivider()
            PixelTextField(
                "Password",
                text: $viewModel.password,
                placeholder: "Password",
                isSecure: true
            )
        }
    }

    private var pixelInvalidURLError: LocalizedStringKey? {
        if case .invalidURL = viewModel.connectionError {
            return "Enter a valid URL, including http:// or https://"
        }
        return nil
    }

    private var pixelHTTPWarning: LocalizedStringKey? {
        if viewModel.isHTTP {
            return "Unencrypted connection — make sure you are on a trusted network."
        }
        return nil
    }

    @ViewBuilder
    private var pixelErrorSection: some View {
        let accent2 = Color(pixelHex: ThemeStore.shared.palette.accent2)
        if let error = viewModel.connectionError, error != .invalidURL {
            PixelEditServerConnectionErrorCard(error: error)
                .padding(.top, 16)
        }
        if let error = viewModel.saveError {
            PixelPanel(padding: 12) {
                HStack(alignment: .top, spacing: 6) {
                    PixelFormGlyph(.warning, size: 16, color: accent2)
                        .padding(.top, 1)
                    Text(verbatim: error)
                        .pixelFont(.caption)
                        .foregroundStyle(accent2)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .overlay {
                PixelClippedRectangle()
                    .stroke(accent2, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
            .padding(.top, 16)
        }
    }

    private var pixelCustomHeadersSection: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)

        return PixelSettingsSection(
            "Custom Headers",
            footer: "Optional headers sent with every request — useful for Cloudflare Access or other reverse-proxy authentication."
        ) {
            VStack(spacing: 0) {
                Button {
                    isHeadersExpanded.toggle()
                } label: {
                    HStack(spacing: 0) {
                        Text("Custom Headers")
                            .pixelFont(.body)
                            .foregroundStyle(text)
                        Spacer(minLength: 8)
                        PixelIcon(isHeadersExpanded ? .chevronDown : .chevronRight, size: 16, color: line)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isHeadersExpanded {
                    PixelDivider()
                    ForEach($viewModel.customHeaders) { $header in
                        PixelEditServerHeaderRow(
                            key: $header.key,
                            value: $header.value,
                            onRemove: { viewModel.removeCustomHeader(id: header.id) }
                        )
                        PixelDivider()
                    }
                    Button(action: viewModel.addCustomHeader) {
                        HStack(spacing: 10) {
                            PixelFormGlyph(.plus, size: 32, color: accent)
                            Text("Add Header")
                                .pixelFont(.body)
                                .foregroundStyle(accent)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 52)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var pixelSaveBar: some View {
        Button {
            Task {
                await viewModel.save()
                if viewModel.connectionError == nil,
                   viewModel.saveError == nil,
                   !viewModel.hasUnsavedChanges {
                    dismiss()
                }
            }
        } label: {
            Group {
                if viewModel.isSaving {
                    ProgressView()
                } else {
                    Text("Save Changes")
                        .pixelFont(.body)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.pixel)
        .disabled(!viewModel.canSave || viewModel.isSaving)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Color(pixelHex: ThemeStore.shared.palette.bg))
    }
    #endif

    // MARK: - Form (macOS)

    private var form: some View {
        Form {
            serverSection
            credentialsSection
            errorSection
            customHeadersSection
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            saveButton
        }
    }

    private var saveButton: some View {
        Button {
            Task {
                await viewModel.save()
                if viewModel.connectionError == nil,
                   viewModel.saveError == nil,
                   !viewModel.hasUnsavedChanges {
                    dismiss()
                }
            }
        } label: {
            if viewModel.isSaving {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else {
                Text("Save Changes")
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!viewModel.canSave || viewModel.isSaving)
        .padding(.horizontal)
        .padding(.vertical, LoBitSpacing.m)
        .background(.regularMaterial)
    }

    private var serverSection: some View {
        Section("Server") {
            TextField("https://music.example.com", text: $viewModel.serverURL)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                #endif
            invalidURLHint
            httpWarning
        }
    }

    private var credentialsSection: some View {
        Section("Credentials") {
            TextField("Username", text: $viewModel.username)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif

            HStack(spacing: 8) {
                passwordField
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    isPasswordRevealed.toggle()
                } label: {
                    Image(systemName: isPasswordRevealed ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var passwordField: some View {
        if isPasswordRevealed {
            TextField("Password", text: $viewModel.password)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
        } else {
            SecureField("Password", text: $viewModel.password)
        }
    }

    @ViewBuilder
    private var httpWarning: some View {
        if viewModel.isHTTP {
            Label("Unencrypted connection — make sure you are on a trusted network.", systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.orange)
        }
    }

    @ViewBuilder
    private var invalidURLHint: some View {
        if case .invalidURL = viewModel.connectionError {
            Text("Enter a valid URL, including http:// or https://")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    @ViewBuilder
    private var errorSection: some View {
        if let error = viewModel.connectionError, error != .invalidURL {
            Section {
                ConnectionErrorView(error: error)
                    .padding(.vertical, LoBitSpacing.xs)
            }
        }
        if let error = viewModel.saveError {
            Section {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var customHeadersSection: some View {
        Section {
            DisclosureGroup("Custom Headers") {
                ForEach($viewModel.customHeaders) { $header in
                    CustomHeaderRowView(
                        key: $header.key,
                        value: $header.value,
                        onRemove: { viewModel.removeCustomHeader(id: header.id) }
                    )
                }
                Button(action: viewModel.addCustomHeader) {
                    Label("Add Header", systemImage: "plus")
                }
            }
        } footer: {
            Text("Optional headers sent with every request — useful for Cloudflare Access or other reverse-proxy authentication.")
                .font(.footnote)
        }
    }

}

#if os(iOS)
// MARK: - Pixel custom header row

/// Pixel counterpart of `CustomHeaderRowView` (iOS only): header name field, secure value field
/// with the eye toggle and copy / remove accessory buttons, plus the same RFC 7230 validation hints.
private struct PixelEditServerHeaderRow: View {
    @Binding var key: String
    @Binding var value: String
    let onRemove: () -> Void

    @State private var justCopied = false
    @State private var copyFeedbackTask: Task<Void, Never>?

    private var nameError: LocalizedStringKey? {
        guard !key.isEmpty, !HeaderValidator.isValidName(key) else { return nil }
        return "Name '\(key)' contains characters not allowed by RFC 7230."
    }

    private var valueError: LocalizedStringKey? {
        guard !value.isEmpty, !HeaderValidator.isValidValue(value) else { return nil }
        return "Value contains CR, LF, or NUL — not allowed in HTTP headers."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PixelTextField(
                "Header name",
                text: $key,
                placeholder: "e.g. CF-Access-Client-Id",
                error: nameError,
                blockPadding: EdgeInsets()
            )
            PixelTextField(
                "Value",
                text: $value,
                placeholder: "Value",
                error: valueError,
                isSecure: true,
                showSecureLabel: "Show value",
                hideSecureLabel: "Hide value",
                blockPadding: EdgeInsets()
            ) {
                HStack(spacing: 0) {
                    copyButton
                    removeButton
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
    }

    private var copyButton: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        return Button {
            copyValue()
        } label: {
            Group {
                if justCopied {
                    PixelIcon(.check, size: 16, color: accent)
                } else {
                    PixelFormGlyph(.copy, size: 16, color: dim)
                }
            }
            .frame(width: 34, height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(value.isEmpty)
        .opacity(value.isEmpty ? 0.35 : 1)
        .accessibilityLabel(justCopied ? "Copied" : "Copy value")
    }

    private var removeButton: some View {
        let accent2 = Color(pixelHex: ThemeStore.shared.palette.accent2)

        return Button(role: .destructive) {
            onRemove()
        } label: {
            PixelIcon(.minusCircle, size: 16, color: accent2)
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove header")
    }

    private func copyValue() {
        guard !value.isEmpty else { return }
        PlatformPasteboard.copy(value)
        copyFeedbackTask?.cancel()
        justCopied = true
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            justCopied = false
        }
    }
}

// MARK: - Pixel connection error card

/// Pixel counterpart of `ConnectionErrorView` (iOS only): accent2-bordered checkered panel with
/// glyph, title, description and a copyable technical-code chip.
private struct PixelEditServerConnectionErrorCard: View {
    let error: ConnectionTestError

    @State private var justCopied = false
    @State private var copyFeedbackTask: Task<Void, Never>?

    private var glyphName: PixelFormGlyphName {
        if case .unauthorized = error { return .lock }
        return .warning
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let bg = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)
        let presentation = error.presentation

        return PixelPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 0) {
                PixelFormGlyph(glyphName, size: 32, color: accent2)
                    .padding(.bottom, 6)

                Text(presentation.title)
                    .pixelFont(.body)
                    .foregroundStyle(accent2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 2)

                Text(presentation.description)
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)

                Button {
                    copyCode(presentation.technicalCode)
                } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: presentation.technicalCode)
                            .pixelFont(.caption)
                            .foregroundStyle(text)
                        Group {
                            if justCopied {
                                PixelIcon(.check, size: 16, color: accent2)
                            } else {
                                PixelFormGlyph(.copy, size: 16, color: dim)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(minHeight: 26)
                    .background(bg)
                    .overlay {
                        PixelClippedRectangle(cut: 2)
                            .stroke(line, lineWidth: 2)
                            .padding(1)
                            .allowsHitTesting(false)
                    }
                    .clipShape(PixelClippedRectangle(cut: 2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy error code")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            PixelClippedRectangle()
                .stroke(accent2, lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
    }

    private func copyCode(_ code: String) {
        PlatformPasteboard.copy(code)
        copyFeedbackTask?.cancel()
        justCopied = true
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            justCopied = false
        }
    }
}
#endif

// MARK: - Navigation destination wrapper

/// Owns the ViewModel lifetime so it is created exactly once per navigation push.
struct EditServerDestinationView: View {
    let server: ServerSnapshot
    let serverService: any ServerServiceProtocol
    @State private var viewModel: EditServerViewModel

    init(server: ServerSnapshot, serverService: any ServerServiceProtocol) {
        self.server = server
        self.serverService = serverService
        self._viewModel = State(initialValue: EditServerViewModel(server: server, serverService: serverService))
    }

    var body: some View {
        EditServerView(viewModel: viewModel)
    }
}
