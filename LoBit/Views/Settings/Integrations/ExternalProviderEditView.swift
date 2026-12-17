// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct ExternalProviderEditView: View {

    enum Mode {
        case new
        case edit(ExternalReleaseProvider)

        var title: String {
            switch self {
            case .new:  return "New Provider"
            case .edit: return "Edit Provider"
            }
        }

        var existingID: UUID? {
            if case .edit(let p) = self { return p.id }
            return nil
        }
    }

    let mode: Mode
    let onSave: (ExternalReleaseProvider) -> Void
    var onDelete: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var urlTemplate: String
    @State private var showingDeleteConfirm = false

    init(mode: Mode, onSave: @escaping (ExternalReleaseProvider) -> Void, onDelete: (() -> Void)? = nil) {
        self.mode = mode
        self.onSave = onSave
        self.onDelete = onDelete
        switch mode {
        case .new:
            _name = State(initialValue: "")
            _urlTemplate = State(initialValue: "")
        case .edit(let provider):
            _name = State(initialValue: provider.name)
            _urlTemplate = State(initialValue: provider.urlTemplate)
        }
    }

    // MARK: - Computed validation

    private var urlValidation: ExternalReleaseProvider.ValidationResult? {
        guard !urlTemplate.isEmpty else { return nil }
        return ExternalReleaseProvider.validate(urlTemplate: urlTemplate)
    }

    private var urlErrorMessage: String? {
        switch urlValidation {
        case .missingPlaceholder:  return "URL must contain a %s placeholder"
        case .multiplePlaceholders: return "Only one %s placeholder is allowed"
        case .invalidScheme:       return "URL must start with http:// or https://"
        case .malformed:           return "URL is malformed"
        case .valid, nil:          return nil
        }
    }

    private var previewText: String? {
        guard urlValidation == .valid else { return nil }
        let provider = ExternalReleaseProvider(name: name, urlTemplate: urlTemplate)
        return provider.buildURL(artistName: "Daft Punk", albumTitle: "Random Access Memories")?.absoluteString
    }

    private var canSave: Bool {
        ExternalReleaseProvider.validate(name: name) && urlValidation == .valid
    }

    // MARK: - Body

    var body: some View {
        Group {
            #if os(iOS)
            pixelContent
            #else
            legacyForm
            #endif
        }
        .pixelConfirmationDialog(
            "Delete \"\(name)\"?",
            isPresented: $showingDeleteConfirm,
            message: "This action cannot be undone.",
            confirmTitle: "Delete",
            isDestructive: true,
            onConfirm: {
                onDelete?()
                dismiss()
            },
            style: .actionSheet
        )
    }

    private func saveProvider() {
        let provider = ExternalReleaseProvider(
            id: mode.existingID ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            urlTemplate: urlTemplate.trimmingCharacters(in: .whitespaces)
        )
        onSave(provider)
        dismiss()
    }

    // MARK: - Pixel form (iOS)

    #if os(iOS)
    private var nameErrorMessage: LocalizedStringKey? {
        guard !name.isEmpty, !ExternalReleaseProvider.validate(name: name) else { return nil }
        return "Name must be 1–50 characters"
    }

    private var pixelURLErrorMessage: LocalizedStringKey? {
        switch urlValidation {
        case .missingPlaceholder:  return "URL must contain a %s placeholder"
        case .multiplePlaceholders: return "Only one %s placeholder is allowed"
        case .invalidScheme:       return "URL must start with http:// or https://"
        case .malformed:           return "URL is malformed"
        case .valid, nil:          return nil
        }
    }

    private var pixelContent: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                pixelNavBar
                PixelSectionHeader("Provider Name")
                PixelPanel(padding: 0) {
                    PixelTextField(
                        nil,
                        text: $name,
                        placeholder: "Name",
                        error: nameErrorMessage
                    )
                }
                PixelSectionHeader("URL Template")
                PixelPanel(padding: 0) {
                    VStack(spacing: 0) {
                        PixelTextField(
                            nil,
                            text: $urlTemplate,
                            placeholder: "https://example.com/search?q=%s",
                            error: pixelURLErrorMessage,
                            keyboardType: .URL,
                            blockPadding: EdgeInsets(
                                top: 8,
                                leading: 12,
                                bottom: previewText == nil ? 10 : 4,
                                trailing: 12
                            )
                        )
                        if let preview = previewText {
                            PixelFormHintText("Example: \(preview)")
                                .lineLimit(3)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)
                        }
                    }
                }
                PixelFormHintText("Use %s as a placeholder — replaced by \"Artist Album\" when opening a release.")
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
                if case .edit = mode, onDelete != nil {
                    PixelPanel(padding: 0) {
                        Button {
                            showingDeleteConfirm = true
                        } label: {
                            HStack(spacing: 10) {
                                PixelFormGlyph(.trash, size: 24, color: accent2)
                                Text("Delete Provider")
                                    .pixelFont(.body)
                            }
                            .frame(maxWidth: .infinity, minHeight: 26)
                        }
                        .buttonStyle(.pixelDestructive)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                    .padding(.top, 16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
        .pixelScanlines()
        .miniPlayerBottomMargin()
        .loBitContentWidth()
        .tint(accent)
        .presentationBackground(Color(pixelHex: palette.bg))
        .toolbar(.hidden, for: .navigationBar)
    }

    private var pixelNavBar: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let text = Color(pixelHex: palette.text)

        return HStack(spacing: 0) {
            Button {
                dismiss()
            } label: {
                Text("Cancel")
                    .pixelFont(.body)
                    .foregroundStyle(accent)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(width: 88, alignment: .leading)

            Text(LocalizedStringKey(mode.title))
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)

            Button {
                saveProvider()
            } label: {
                Text("Save")
                    .pixelFont(.body)
                    .foregroundStyle(accent.opacity(canSave ? 1 : 0.35))
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            .frame(width: 88, alignment: .trailing)
        }
        .frame(height: 46)
    }
    #endif

    // MARK: - Legacy form (macOS)

    #if os(macOS)
    private var legacyForm: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                if !name.isEmpty && !ExternalReleaseProvider.validate(name: name) {
                    Text("Name must be 1–50 characters")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Provider Name")
            }

            Section {
                TextField("https://example.com/search?q=%s", text: $urlTemplate, axis: .vertical)
                    .autocorrectionDisabled()

                if let error = urlErrorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let preview = previewText {
                    Text("Example: \(preview)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            } header: {
                Text("URL Template")
            } footer: {
                Text("Use %s as a placeholder — replaced by \"Artist Album\" when opening a release.")
            }

            if case .edit = mode, onDelete != nil {
                Section {
                    Button("Delete Provider", role: .destructive) {
                        showingDeleteConfirm = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(mode.title)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    saveProvider()
                }
                .disabled(!canSave)
            }
        }
    }
    #endif
}
