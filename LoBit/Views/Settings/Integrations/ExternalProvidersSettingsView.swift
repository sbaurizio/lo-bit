// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

// MARK: - ViewModel

@Observable
@MainActor
final class ExternalProvidersSettingsViewModel {
    private let store: ExternalProvidersStore
    private(set) var providers: [ExternalReleaseProvider] = []

    init(store: ExternalProvidersStore) {
        self.store = store
        self.providers = store.load()
    }

    func save(_ provider: ExternalReleaseProvider) {
        if providers.contains(where: { $0.id == provider.id }) {
            store.update(provider)
        } else {
            store.add(provider)
        }
        providers = store.load()
    }

    func delete(_ provider: ExternalReleaseProvider) {
        store.remove(id: provider.id)
        providers = store.load()
    }
}

// MARK: - View

struct ExternalProvidersSettingsView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var vm: ExternalProvidersSettingsViewModel?
    @State private var showingAdd = false
    @State private var editingProvider: ExternalReleaseProvider?
    #if os(iOS)
    @State private var swipeGroup = SwipeRevealGroup()
    #endif

    var body: some View {
        Group {
            if let vm {
                #if os(iOS)
                pixelContent(vm: vm)
                #else
                content(vm: vm)
                #endif
            } else {
                loadingView
            }
        }
        #if os(iOS)
        .loBitContentWidth()
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .pixelBackButton()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingAdd = true
                } label: {
                    PixelFormGlyph(.plus, size: 32, color: Color(pixelHex: ThemeStore.shared.palette.accent))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add provider")
            }
            .loBitSharedBackgroundVisibility(.hidden)
        }
        #else
        .navigationTitle("Open Releases In")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        #endif
        .sheet(isPresented: $showingAdd) {
            if let vm {
                #if os(macOS)
                ExternalProviderEditView(mode: .new) { vm.save($0) }
                    .frame(minWidth: 400, minHeight: 300)
                #else
                NavigationStack {
                    ExternalProviderEditView(mode: .new) { vm.save($0) }
                        .enableSwipeBack()
                }
                #endif
            }
        }
        .sheet(item: $editingProvider) { provider in
            if let vm {
                #if os(macOS)
                ExternalProviderEditView(mode: .edit(provider), onSave: { vm.save($0) }) {
                    vm.delete(provider)
                }
                .frame(minWidth: 400, minHeight: 300)
                #else
                NavigationStack {
                    ExternalProviderEditView(mode: .edit(provider), onSave: { vm.save($0) }) {
                        vm.delete(provider)
                    }
                    .enableSwipeBack()
                }
                #endif
            }
        }
        .onAppear {
            if vm == nil, let store = container?.externalProvidersStore {
                vm = ExternalProvidersSettingsViewModel(store: store)
            }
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

    // MARK: - Pixel screen (iOS)

    #if os(iOS)
    private func pixelContent(vm: ExternalProvidersSettingsViewModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Open Releases In")
                if vm.providers.isEmpty {
                    pixelEmptyState
                } else {
                    pixelProvidersPanel(vm: vm)
                }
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
        .environment(swipeGroup)
    }

    private var pixelEmptyState: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return VStack(spacing: 10) {
            PixelFormGlyph(.external, size: 48, color: accent)
            Text("No Providers Configured")
                .pixelFont(.body)
                .foregroundStyle(text)
                .multilineTextAlignment(.center)
            Text("Add a custom search provider to open releases in your service of choice. Without a provider, releases fall back to ListenBrainz.")
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showingAdd = true
            } label: {
                Text("Add Provider")
                    .pixelFont(.body)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.pixel)
            .padding(.top, 6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 58)
        .frame(maxWidth: .infinity)
    }

    private func pixelProvidersPanel(vm: ExternalProvidersSettingsViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(alignment: .leading, spacing: 0) {
            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(vm.providers.enumerated()), id: \.element.id) { index, provider in
                        providerRow(provider, vm: vm, accent2: accent2, text: text, line: line)
                        if index < vm.providers.count - 1 {
                            PixelDivider()
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            PixelFormHintText("URL template must contain %s — replaced by \"Artist Album\" when opening a release.")
                .padding(.horizontal, 4)
                .padding(.top, 6)
            PixelPanel(padding: 0) {
                Button {
                    showingAdd = true
                } label: {
                    HStack(spacing: 10) {
                        PixelFormGlyph(.plus, size: 32, color: accent)
                        Text("Add Provider")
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
                .padding(.vertical, 2)
            }
            .padding(.top, 12)
        }
    }

    private func providerRow(
        _ provider: ExternalReleaseProvider,
        vm: ExternalProvidersSettingsViewModel,
        accent2: Color,
        text: Color,
        line: Color
    ) -> some View {
        let deleteAction = SongSwipeAction(
            id: "delete",
            title: "Delete",
            systemImage: "trash",
            tint: accent2,
            isDestructive: true,
            perform: { vm.delete(provider) }
        )

        return Button {
            editingProvider = provider
        } label: {
            HStack(spacing: 8) {
                Text(verbatim: provider.name)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                PixelIcon(.chevronRight, size: 16, color: line)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit") { editingProvider = provider }
            Button("Delete", role: .destructive) { vm.delete(provider) }
        }
        .modifier(SwipeRevealModifier(leading: [], trailing: [deleteAction]))
    }
    #endif

    #if os(macOS)
    @ViewBuilder
    private func content(vm: ExternalProvidersSettingsViewModel) -> some View {
        if vm.providers.isEmpty {
            ContentUnavailableView {
                Label("No Providers Configured", systemImage: "arrow.up.right.square")
            } description: {
                Text("Add a custom search provider to open releases in your service of choice. Without a provider, releases fall back to ListenBrainz.")
            } actions: {
                Button("Add Provider") { showingAdd = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            List {
                Section {
                    ForEach(vm.providers) { provider in
                        Button {
                            editingProvider = provider
                        } label: {
                            HStack {
                                Text(provider.name)
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit") { editingProvider = provider }
                            Button("Delete", role: .destructive) { vm.delete(provider) }
                        }
                    }
                    .onDelete { indexSet in
                        for i in indexSet { vm.delete(vm.providers[i]) }
                    }
                } footer: {
                    Text("URL template must contain %s — replaced by \"Artist Album\" when opening a release.")
                }

                Section {
                    Button("Add Provider") { showingAdd = true }
                }
            }
        }
    }
    #endif
}
