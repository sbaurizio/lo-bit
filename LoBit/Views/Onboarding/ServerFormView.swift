// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct ServerFormView: View {
    @Bindable var viewModel: OnboardingViewModel

    #if os(iOS)
    @State private var isHeadersExpanded = false
    #endif

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyForm
        #endif
    }

    // MARK: - Pixel server sheet (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let connectTitle: LocalizedStringKey = viewModel.isLoading ? "Connecting…" : "Connect & Save"

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sheetHandle
                sheetTitle
                PixelOnboardingStepIndicator(step: 1)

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

                pixelErrorSection

                pixelCustomHeadersSection

                PixelOnboardingPrimaryButton(
                    title: connectTitle,
                    isWorking: viewModel.isLoading
                ) {
                    Task { await viewModel.addServer() }
                }
                .disabled(viewModel.isLoading || !viewModel.canSubmit)
                .padding(.top, 16)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
        .pixelScanlines()
        .tint(Color(pixelHex: palette.accent))
        .toolbar(.hidden, for: .navigationBar)
        .presentationBackground(Color(pixelHex: palette.bg))
    }

    private var sheetHandle: some View {
        Rectangle()
            .fill(Color(pixelHex: ThemeStore.shared.palette.line))
            .frame(width: 42, height: 5)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
    }

    private var sheetTitle: some View {
        Text("Add Server")
            .pixelFont(.body)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.text))
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .accessibilityAddTraits(.isHeader)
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
        if let error = viewModel.connectionError, error != .invalidURL {
            ConnectionErrorView(error: error)
                .padding(.top, 10)
        }
    }

    private var pixelCustomHeadersSection: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)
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
                    .padding(.vertical, 6)
                    .frame(minHeight: 52)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Custom Headers"))
                .accessibilityValue(isHeadersExpanded ? Text("Expanded") : Text("Collapsed"))

                if isHeadersExpanded {
                    PixelDivider()
                    ForEach($viewModel.customHeaders) { $header in
                        CustomHeaderRowView(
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
                        .padding(.vertical, 6)
                        .frame(minHeight: 52)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
    #endif

    // MARK: - Legacy Form (macOS)

    #if os(macOS)
    private var legacyForm: some View {
        Form {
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

            Section("Credentials") {
                TextField("Username", text: $viewModel.username)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                SecureField("Password", text: $viewModel.password)
            }

            errorSection

            customHeadersSection

            Section {
                Button {
                    Task { await viewModel.addServer() }
                } label: {
                    if viewModel.isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Connecting…")
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Text("Connect & Save")
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(viewModel.isLoading || !viewModel.canSubmit)
            }
        }
        .navigationTitle("Add Server")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: - Error / warning helpers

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
    #endif
}

// MARK: - CustomHeaderRowView

struct CustomHeaderRowView: View {
    @Binding var key: String
    @Binding var value: String
    let onRemove: () -> Void

    @State private var justCopied: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    #if os(macOS)
    @State private var isRevealed: Bool = false
    #endif

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    // MARK: - Pixel header row (iOS)

    #if os(iOS)
    private var nameError: LocalizedStringKey? {
        guard !key.isEmpty, !HeaderValidator.isValidName(key) else { return nil }
        return "Name '\(key)' contains characters not allowed by RFC 7230."
    }

    private var valueError: LocalizedStringKey? {
        guard !value.isEmpty, !HeaderValidator.isValidValue(value) else { return nil }
        return "Value contains CR, LF, or NUL — not allowed in HTTP headers."
    }

    private var pixelBody: some View {
        VStack(alignment: .leading, spacing: 0) {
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
            .padding(.top, 8)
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
            copyValueToClipboard()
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
    #endif

    // MARK: - Legacy row (macOS)

    #if os(macOS)
    private var legacyBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Header name")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("e.g. CF-Access-Client-Id", text: $key)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif

            Text("Value")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, LoBitSpacing.xs)
            HStack(spacing: 0) {
                valueField
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    isRevealed.toggle()
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .foregroundStyle(isRevealed ? LoBitColors.accent : LoBitColors.textTertiary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .animation(.easeInOut(duration: 0.15), value: isRevealed)

                Button {
                    copyValueToClipboard()
                } label: {
                    Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(value.isEmpty ? LoBitColors.textTertiary : LoBitColors.accent)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .disabled(value.isEmpty)
                .animation(.easeInOut(duration: 0.15), value: justCopied)

                Button(role: .destructive) {
                    onRemove()
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(.red)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
            }

            if !key.isEmpty && !HeaderValidator.isValidName(key) {
                Text("Name '\(key)' contains characters not allowed by RFC 7230.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            if !value.isEmpty && !HeaderValidator.isValidValue(value) {
                Text("Value contains CR, LF, or NUL — not allowed in HTTP headers.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .labelsHidden()
        .padding(.vertical, LoBitSpacing.xs)
        .onDisappear {
            isRevealed = false
            copyFeedbackTask?.cancel()
        }
    }

    @ViewBuilder
    private var valueField: some View {
        if isRevealed {
            TextField("Value", text: $value)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
        } else {
            SecureField("Value", text: $value)
        }
    }
    #endif

    private func copyValueToClipboard() {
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
