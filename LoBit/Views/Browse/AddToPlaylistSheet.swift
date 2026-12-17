// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import SwiftSonic

struct AddToPlaylistSheet: View {
    let song: DisplayableSong

    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var vm: AddToPlaylistViewModel?
    @State private var showCreateSheet = false
    @State private var pendingDuplicate: DuplicateConfirmation?

    var body: some View {
        let pending = pendingDuplicate
        let duplicateMessage: LocalizedStringKey = { () -> LocalizedStringKey in
            guard let dup = pending else { return "" }
            return "\"\(dup.songName)\" is already in \"\(dup.playlistName)\". Add it again?"
        }()

        Group {
            #if os(macOS)
            macOSContent
            #else
            pixelContent
            #endif
        }
        .onAppear {
            guard vm == nil,
                  let svc = container?.playlistService,
                  let toast = container?.toastService else { return }
            let newVM = AddToPlaylistViewModel(
                song: song,
                playlistService: svc,
                toastService: toast
            )
            vm = newVM
            Task { @MainActor in
                await newVM.load()
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            CreatePlaylistSheet { playlist in
                Task {
                    if await vm?.handleNewPlaylistCreated(playlist) == true {
                        dismiss()
                    }
                }
            }
        }
        .pixelConfirmationDialog(
            "Already in Playlist",
            isPresented: Binding(
                get: { pendingDuplicate != nil },
                set: { if !$0 { pendingDuplicate = nil } }
            ),
            message: duplicateMessage,
            confirmTitle: "Add Anyway",
            isDestructive: false,
            onConfirm: {
                guard let vm, let dup = pending else { return }
                let playlist = dup.playlist
                pendingDuplicate = nil
                Task {
                    if await vm.forceAdd(to: playlist) {
                        dismiss()
                    }
                }
            }
        )
    }

    #if os(macOS)
    private var macOSContent: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Add to Playlist")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
            }
            .padding()
            Divider()
            Group {
                if let vm {
                    content(vm)
                } else {
                    ProgressView()
                }
            }
        }
        .frame(minWidth: 400, minHeight: 380)
    }
    #endif

    #if os(iOS)
    // MARK: - Pixel sheet (prototype 08, phone 13)

    /// Pixel-art add-to-playlist sheet: grab bar, Cancel / Add to Playlist nav row, a New Playlist
    /// panel row and the playlist panel rows with pixel covers, track counts and add spinner.
    private var pixelContent: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        return ZStack {
            PixelGridBackground()
            VStack(spacing: 0) {
                PixelPlaylistSheetsGrabHandle()
                PixelPlaylistSheetsSheetNavBar(
                    "Add to Playlist",
                    leading: {
                        PixelPlaylistSheetsTextButton("Cancel", action: { dismiss() })
                    },
                    trailing: {
                        Color.clear
                            .frame(width: 1, height: 1)
                    }
                )

                if let vm {
                    pixelList(vm)
                } else {
                    Spacer(minLength: 0)
                    ProgressView()
                        .tint(accent)
                    Spacer(minLength: 0)
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .tint(accent)
        .presentationBackground(Color(pixelHex: palette.bg))
        .presentationCornerRadius(0)
    }

    @ViewBuilder
    private func pixelList(_ vm: AddToPlaylistViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)

        if vm.isLoading && vm.playlists.isEmpty {
            Spacer(minLength: 0)
            ProgressView()
                .tint(accent)
            Spacer(minLength: 0)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    PixelPanel(padding: 0) {
                        Button {
                            showCreateSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                PixelPlaylistSheetsGlyph(.plusCircle, size: 24, color: accent)
                                Text("New Playlist")
                                    .pixelFont(.body)
                                    .foregroundStyle(accent)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("New Playlist")
                    }

                    Spacer()
                        .frame(height: 14)

                    if vm.playlists.isEmpty {
                        Text("No playlists yet. Create one above.")
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 8)
                    } else {
                        PixelPanel(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(vm.playlists.enumerated()), id: \.element.id) { index, playlist in
                                    pixelPlaylistRow(playlist, vm: vm)
                                    if index < vm.playlists.count - 1 {
                                        PixelDivider()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func pixelPlaylistRow(_ playlist: Playlist, vm: AddToPlaylistViewModel) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let isAdding = vm.addingToPlaylistIds.contains(playlist.id)

        return Button {
            HapticFeedback.light.trigger()
            Task {
                let result = await vm.checkAndAdd(to: playlist)
                switch result {
                case .added:
                    dismiss()
                case .duplicate:
                    pendingDuplicate = DuplicateConfirmation(
                        playlist: playlist,
                        songName: song.title
                    )
                case .failed:
                    break
                }
            }
        } label: {
            HStack(spacing: 12) {
                PixelCoverArt(coverArtId: playlist.coverArt ?? playlist.id)
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("\(playlist.songCount) tracks")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isAdding {
                    ProgressView()
                        .controlSize(.small)
                        .tint(accent)
                        .frame(width: 22, height: 22)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAdding)
    }
    #endif

    @ViewBuilder
    private func content(_ vm: AddToPlaylistViewModel) -> some View {
        if vm.isLoading && vm.playlists.isEmpty {
            ProgressView()
        } else {
            List {
                Section {
                    Button {
                        showCreateSheet = true
                    } label: {
                        Label("New Playlist", systemImage: "plus.circle")
                            .foregroundStyle(Color.loBitAccent)
                    }
                }

                if vm.playlists.isEmpty {
                    Section {
                        Text("No playlists yet. Create one above.")
                            .font(.loBitCaption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        ForEach(vm.playlists) { playlist in
                            Button {
                                HapticFeedback.light.trigger()
                                Task {
                                    let result = await vm.checkAndAdd(to: playlist)
                                    switch result {
                                    case .added:
                                        dismiss()
                                    case .duplicate:
                                        pendingDuplicate = DuplicateConfirmation(
                                            playlist: playlist,
                                            songName: song.title
                                        )
                                    case .failed:
                                        break
                                    }
                                }
                            } label: {
                                AddToPlaylistRow(playlist: playlist, vm: vm)
                            }
                            .buttonStyle(.plain)
                            .disabled(vm.addingToPlaylistIds.contains(playlist.id))
                        }
                    }
                }
            }
            .loBitSheetListStyle()
        }
    }
}

// MARK: - Duplicate alert data

private struct DuplicateConfirmation {
    let playlist: Playlist
    let songName: String
    var playlistName: String { playlist.name }
}

// MARK: - Row (label-only, no tap logic)

private struct AddToPlaylistRow: View {
    let playlist: Playlist
    let vm: AddToPlaylistViewModel

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var coverImage: PlatformImage?

    private var isAdding: Bool { vm.addingToPlaylistIds.contains(playlist.id) }

    var body: some View {
        HStack(spacing: LoBitSpacing.m) {
            PlaylistCoverThumbnail(playlistId: playlist.id, serverId: nil, coverArtId: playlist.coverArt ?? playlist.id, title: playlist.name, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.loBitCellTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(playlist.songCount) tracks")
                    .font(.loBitCaption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if isAdding {
                ProgressView()
                    .scaleEffect(0.8)
                    .frame(width: 22, height: 22)
            }
        }
        .padding(.vertical, LoBitSpacing.xs)
        .contentShape(Rectangle())
        .task(id: playlist.id) {
            coverImage = await artworkImageCache.load(coverArtId: playlist.coverArt ?? playlist.id)
        }
    }
}
