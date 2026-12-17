// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
import OSLog
#if os(iOS)
import UniformTypeIdentifiers
#endif

/// Apple-Music-style modal playlist editor: X (cancel) / ✓ (commit), a cover-picker carousel
/// (`PlaylistCoverPicker`, pre-selected from the stored gradient choice), title, description (↔ playlist
/// `comment`), the track list, and a trash (delete) action. Phase 2b/A: metadata + cover re-pick; the track
/// list is read-only here (reorder + multi-select remove land in Phase B). Cross-platform-ready; only the
/// photo-picker plumbing and the bottom-bar placement are iOS-gated.
struct EditPlaylistSheet: View {
    let playlistId: String
    let serverId: UUID
    let currentName: String
    let currentComment: String
    let currentCoverArtId: String?
    let songs: [DisplayableSong]
    /// Called after a successful commit so the detail view reloads + refreshes its cover.
    var onCommitted: () -> Void = {}
    /// Called after a successful delete so the detail view can pop.
    var onDeleted: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.appContainer) private var container
    @Environment(DominantColorExtractor.self) private var colorExtractor

    @State private var editName: String = ""
    @State private var editComment: String = ""
    /// Local, mutable working copy of the track list — reorder (drag) and multi-select remove both mutate this;
    /// the commit does ONE atomic full-list replace (createPlaylist replace) if it differs from `songs`.
    @State private var editSongs: [DisplayableSong] = []
    /// Multi-select set (song ids) for the remove action.
    @State private var selectedSongIds: Set<String> = []
    @State private var selectedGradient: PlaylistGradientShape?
    /// Whether the PHOTO is the chosen cover (separate from "a photo is picked" so the preview survives).
    @State private var photoIsCover = false
    @State private var coverDirty = false
    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @State private var showAddMusic = false
    @State private var loaded = false

    #if os(iOS)
    @State private var pendingImage: UIImage?
    @State private var showImageOptions = false
    @State private var showImagePicker = false
    @State private var showCamera = false
    @State private var showFilePicker = false
    @State private var imageToCrop: CroppableImage?
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            pixelContent
            #else
            legacyContent
            #endif
        }
        .sheet(isPresented: $showAddMusic) {
            if let c = container {
                // The "+" adds to the LOCAL working list (Apple-Music style); the sheet's Done persists
                // everything (reorder + remove + add) in one atomic replace, and derives the first-track
                // color if this add filled a previously-empty playlist.
                AddMusicSheet(
                    playlistName: currentName,
                    existingTrackIds: editSongs.map(\.id)
                ) { added in
                    editSongs.append(contentsOf: added)
                }
                .environment(colorExtractor)
                .environment(c.artworkImageCache)
                .environment(\.appContainer, c)
            }
        }
        .pixelMenuActionSheet(
            "Delete \"\(currentName)\"?",
            isPresented: $showDeleteConfirm,
            message: "This removes the playlist everywhere, including any downloaded copy.",
            actions: [
                PixelMenuAction("Delete", role: .destructive) {
                    Task { await deletePlaylist() }
                }
            ]
        )
        #if os(iOS)
        .pixelMenuActionSheet(
            "Cover Art",
            isPresented: $showImageOptions,
            actions: editCoverArtActions
        )
        .fullScreenCover(isPresented: $showImagePicker) {
            ImagePickerController(sourceType: .photoLibrary, allowsEditing: false, onPick: { presentCrop($0) }, onCancel: {})
                .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showCamera) {
            ImagePickerController(sourceType: .camera, allowsEditing: false, onPick: { presentCrop($0) }, onCancel: {})
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $imageToCrop) { croppable in
            SquareCropView(image: croppable.image, onCrop: { pendingImage = $0; imageToCrop = nil }, onCancel: { imageToCrop = nil })
        }
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.jpeg, .png, .heic, .webP], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) { presentCrop(img) }
        }
        #endif
        .task {
            guard !loaded else { return }
            loaded = true
            editName = currentName
            editComment = currentComment
            editSongs = songs
            loadCurrentChoice()
        }
    }

    #if os(iOS)
    /// Actions of the pixel "Cover Art" bottom sheet: pickers stay system, only the chooser is pixel.
    private var editCoverArtActions: [PixelMenuAction] {
        var actions: [PixelMenuAction] = [
            PixelMenuAction("Choose from Library") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showImagePicker = true }
            }
        ]
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            actions.append(PixelMenuAction("Take a Photo") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showCamera = true }
            })
        }
        actions.append(PixelMenuAction("Browse Files") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showFilePicker = true }
        })
        return actions
    }

    // MARK: - Pixel editor (iOS, prototype 08 phone 12)

    /// Pixel-art edit sheet: grab bar, close / Edit Playlist / check nav row, snapping cover
    /// carousel, editable title + description, selectable/reorderable track rows and the bottom
    /// bar (trash, plus / Remove N). Keeps the List selection + onMove behaviour intact.
    private var pixelContent: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let canSave = !editName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let addDisabled = isSaving || container?.serverState.isOnline != true

        return ZStack {
            PixelGridBackground()
            VStack(spacing: 0) {
                PixelPlaylistSheetsGrabHandle()
                PixelPlaylistSheetsSheetNavBar(
                    "Edit Playlist",
                    leading: {
                        PixelPlaylistSheetsCircleButton(
                            isEnabled: !isSaving,
                            action: { dismiss() }
                        ) { color in
                            PixelIcon(.close, size: 16, color: color)
                        }
                        .accessibilityLabel("Cancel")
                    },
                    trailing: {
                        if isSaving {
                            ProgressView()
                                .controlSize(.small)
                                .tint(accent)
                        } else {
                            PixelPlaylistSheetsCircleButton(
                                isFilled: canSave,
                                isEnabled: canSave,
                                action: { Task { await commit() } }
                            ) { color in
                                PixelIcon(.check, size: 16, color: color)
                            }
                            .accessibilityLabel("Save")
                        }
                    }
                )

                List(selection: $selectedSongIds) {
                    pixelCarouselRow
                    pixelFieldsRow

                    ForEach(Array(editSongs.enumerated()), id: \.element.id) { index, song in
                        pixelTrackRow(song, showsDivider: index < editSongs.count - 1)
                            .tag(song.id)
                    }
                    .onMove { from, to in
                        editSongs.move(fromOffsets: from, toOffset: to)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
                // Always-on edit mode so the rows keep drag-reorder handles and selection circles.
                .environment(\.editMode, .constant(.active))
                .tint(accent)

                pixelBottomBar(addDisabled: addDisabled)
            }
        }
        .environment(\.colorScheme, .dark)
        .tint(accent)
        .presentationBackground(Color(pixelHex: palette.bg))
        .presentationCornerRadius(0)
    }

    private var pixelCarouselRow: some View {
        PixelPlaylistSheetsCoverCarousel(
            title: editName,
            selectedGradient: selectedGradient,
            isPhotoSelected: photoIsCover,
            photoPreview: photoPreviewImage,
            showsPhotoOption: showsPhotoOption,
            leadingLabel: "Current",
            leadingCoverArtId: currentCoverArtId ?? playlistId,
            onSelectLeading: {
                selectedGradient = nil
                photoIsCover = false
                coverDirty = true
            },
            onSelectPhoto: {
                selectedGradient = nil
                photoIsCover = true
                coverDirty = true
            },
            onRequestPhotoPicker: {
                selectedGradient = nil
                photoIsCover = true
                coverDirty = true
                showImageOptions = true
            },
            onSelectGradient: { shape in
                selectedGradient = shape
                photoIsCover = false
                coverDirty = true
            }
        )
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var pixelFieldsRow: some View {
        VStack(spacing: 6) {
            TextField("Playlist Title", text: $editName)
                .pixelPlaylistSheetsField(isTitle: true, isFocused: false)
            TextField("Description", text: $editComment, axis: .vertical)
                .lineLimit(1...4)
                .pixelPlaylistSheetsField(isTitle: false, isFocused: false)
        }
        .padding(.horizontal, 18)
        .padding(.top, 2)
        .padding(.bottom, 10)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func pixelTrackRow(_ song: DisplayableSong, showsDivider: Bool) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                PixelCoverArt(coverArtId: song.coverArtId ?? song.id)
                    .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let artist = song.artist, !artist.isEmpty {
                        Text(artist)
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 7)

            if showsDivider {
                PixelDivider()
            }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .contentShape(Rectangle())
    }

    private func pixelBottomBar(addDisabled: Bool) -> some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let text = Color(pixelHex: palette.text)
        let bg = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)

        return VStack(spacing: 0) {
            Rectangle()
                .fill(line)
                .frame(height: 2)

            HStack(spacing: 0) {
                Button {
                    showDeleteConfirm = true
                } label: {
                    PixelPlaylistSheetsGlyph(.trash, size: 32, color: accent2)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                        .opacity(isSaving ? 0.35 : 1)
                }
                .buttonStyle(.plain)
                .disabled(isSaving)
                .accessibilityLabel("Delete playlist")

                Spacer(minLength: 0)

                if selectedSongIds.isEmpty {
                    Button {
                        showAddMusic = true
                    } label: {
                        PixelPlaylistSheetsGlyph(.plus, size: 32, color: text)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                            .opacity(addDisabled ? 0.35 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(addDisabled)
                    .accessibilityLabel("Add music")
                } else {
                    PixelPlaylistSheetsTextButton(
                        "Remove \(selectedSongIds.count)",
                        isDanger: true,
                        isEnabled: !isSaving,
                        action: { removeSelectedTracks() }
                    )
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
        }
        .background(bg)
    }
    #else
    /// macOS keeps the original system editor appearance.
    private var legacyContent: some View {
        NavigationStack {
            List(selection: $selectedSongIds) {
                Section {
                    coverCarousel
                        .listRowInsets(EdgeInsets(top: LoBitSpacing.s, leading: 0, bottom: LoBitSpacing.s, trailing: 0))
                        .listRowSeparator(.hidden)
                }

                Section {
                    // Editorial centered title + discreet description, no field chrome / labels (AM style).
                    TextField("Playlist Title", text: $editName)
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, LoBitSpacing.xs)
                    TextField("Description", text: $editComment, axis: .vertical)
                        .multilineTextAlignment(.center)
                        .lineLimit(1...4)
                }
                .listRowSeparator(.hidden)

                Section {
                    ForEach(editSongs) { song in
                        trackRow(song)
                            .tag(song.id)
                    }
                    .onMove { from, to in
                        editSongs.move(fromOffsets: from, toOffset: to)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Edit Playlist")
            .navigationBarTitleDisplayModeInline()
            .toolbar { toolbar }
        }
    }
    #endif

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { dismiss() } label: { CircleToolbarLabel(systemName: "xmark") }
                .buttonStyle(.plain)
                .disabled(isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
            if isSaving {
                ProgressView().controlSize(.small)
            } else {
                let canSave = !editName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button { Task { await commit() } } label: { CircleToolbarLabel(systemName: "checkmark", filled: canSave) }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
            }
        }
        #if os(iOS)
        ToolbarItemGroup(placement: .bottomBar) {
            Button(role: .destructive) { showDeleteConfirm = true } label: {
                Image(systemName: "trash")
            }
            .disabled(isSaving)
            Spacer()
            // Bottom-right: add music when nothing is selected, else multi-select REMOVE TRACKS (distinct from
            // the trash = delete the whole playlist). Both mutate only the local working list; the commit
            // persists via the one atomic replace.
            if selectedSongIds.isEmpty {
                Button { showAddMusic = true } label: { Image(systemName: "plus") }
                    .disabled(isSaving || container?.serverState.isOnline != true)
            } else {
                Button(role: .destructive) { removeSelectedTracks() } label: {
                    Text("Remove \(selectedSongIds.count)")
                }
                .disabled(isSaving)
            }
        }
        #endif
    }


    private func trackRow(_ song: DisplayableSong) -> some View {
        HStack(spacing: LoBitSpacing.m) {
            CoverArtView(id: song.coverArtId ?? song.id, size: 80, cornerRadius: LoBitCornerRadius.standard)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.loBitCellTitle).lineLimit(1)
                if let artist = song.artist {
                    Text(artist).font(.loBitCellSubtitle).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }

    /// Multi-select remove: drop the selected tracks from the local working list. NO per-index server delete —
    /// the commit replaces the whole list atomically (final list = `editSongs` minus the selection), so it's
    /// immune to index drift. Distinct from the detail-view swipe-remove (Phase 1) and the trash (delete
    /// playlist).
    private func removeSelectedTracks() {
        editSongs.removeAll { selectedSongIds.contains($0.id) }
        selectedSongIds.removeAll()
    }

    /// Edit-flow cover carousel (Apple-Music direction): leading "Current" card + photo + gradients, live title.
    private var coverCarousel: some View {
        PlaylistCoverCarousel(
            title: editName,
            selectedGradient: selectedGradient,
            isPhotoSelected: photoIsCover,
            photoPreview: photoPreviewImage,
            showsPhotoOption: showsPhotoOption,
            leadingLabel: "Current",
            leadingCoverArtId: currentCoverArtId ?? playlistId,
            onSelectLeading: {
                selectedGradient = nil
                photoIsCover = false
                coverDirty = true
            },
            onSelectPhoto: {
                selectedGradient = nil
                photoIsCover = true
                coverDirty = true
            },
            onRequestPhotoPicker: {
                selectedGradient = nil
                photoIsCover = true
                coverDirty = true
                #if os(iOS)
                showImageOptions = true
                #endif
            },
            onSelectGradient: { shape in
                selectedGradient = shape
                photoIsCover = false
                coverDirty = true
            }
        )
    }

    // MARK: - State

    private var hasPhoto: Bool {
        #if os(iOS)
        return pendingImage != nil
        #else
        return false
        #endif
    }
    private var showsPhotoOption: Bool {
        #if os(iOS)
        return true
        #else
        return false
        #endif
    }
    private var photoPreviewImage: PlatformImage? {
        #if os(iOS)
        return pendingImage
        #else
        return nil
        #endif
    }

    #if os(iOS)
    /// Defer presenting the crop screen so the picker fully dismisses first (sequential full-screen covers).
    private func presentCrop(_ image: UIImage) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            imageToCrop = CroppableImage(image: image)
        }
    }
    #endif

    private func loadCurrentChoice() {
        guard let c = container else { return }
        if let choice = PlaylistCoverStore(modelContainer: c.modelContainer).choice(playlistId: playlistId, serverId: serverId),
           choice.isUserPicked, let spec = choice.spec {
            selectedGradient = spec.shape
        }
    }

    // MARK: - Commit / cover / delete

    private func commit() async {
        guard let c = container else { return }
        isSaving = true
        defer { isSaving = false }

        // Compare trimmed-vs-trimmed so incidental whitespace (e.g. a server name with a trailing space, or
        // a whitespace-only description edit) never triggers a no-op server write.
        let trimmedName = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedComment = editComment.trimmingCharacters(in: .whitespacesAndNewlines)
        let commentChanged = trimmedComment != currentComment.trimmingCharacters(in: .whitespacesAndNewlines)
        let songsChanged = editSongs.map(\.id) != songs.map(\.id)

        if !trimmedName.isEmpty && trimmedName != currentName.trimmingCharacters(in: .whitespacesAndNewlines) {
            try? await c.playlistService.renamePlaylist(id: playlistId, newName: trimmedName)
        }
        // Atomic full-list replace — the SINGLE track-mutation path (reorder + multi-select remove). The
        // replace carries only playlistId + songIds: the name is preserved (omitted), comment is NOT a param.
        if songsChanged {
            try? await c.playlistService.reorderTracks(playlistId: playlistId, orderedSongIds: editSongs.map(\.id))
        }
        // R1 guard: re-assert the comment AFTER the replace (it doesn't survive createPlaylist). Re-assert a
        // non-empty comment even if unchanged; always write a changed comment (edit/clear). One write covers
        // the guard + a simultaneous description edit. NO name re-assert (omitted = unchanged).
        if (songsChanged && !trimmedComment.isEmpty) || commentChanged {
            try? await c.playlistService.updateDescription(id: playlistId, description: trimmedComment)
        }
        if coverDirty {
            await applyCover(container: c)
        }
        // First-track derivation: if "Add Music" filled a previously-empty playlist, derive the gradient color
        // from the new first track — the SAME hook the add-music detail flow uses (Phase 3). Runs after
        // applyCover so a simultaneous re-pick (which resolves from the OLD empty first track = neutral) is
        // corrected to the real first track. No-op unless the playlist was empty.
        await AddMusicCommitter.deriveFirstTrackCoverIfNeeded(
            wasEmpty: songs.isEmpty,
            firstSong: editSongs.first,
            playlistId: playlistId,
            serverId: serverId,
            container: c,
            colorExtractor: colorExtractor
        )
        // Dismiss first, then notify — mirrors deletePlaylist(). The sheet's dismiss and the detail view's
        // dismiss (inside onCommitted/onDeleted) are independent environments, so this ordering is safe.
        dismiss()
        onCommitted()
    }

    private func applyCover(container c: AppContainer) async {
        let manager = PlaylistCoverManager(
            serverState: c.serverState,
            serverService: c.serverService,
            downloadService: c.downloadService,
            artworkImageCache: c.artworkImageCache
        )
        let store = PlaylistCoverStore(modelContainer: c.modelContainer)
        if let shape = selectedGradient {
            // Re-pick → resolve the color from the CURRENT first track (neutral if the playlist is empty).
            let spec = await PlaylistGradientResolver.resolve(
                form: shape,
                firstTrackCoverArtId: songs.first?.coverArtId,
                artworkImageCache: c.artworkImageCache,
                colorExtractor: colorExtractor
            )
            await manager.applyGradientCover(spec, playlistId: playlistId)
            store.save(spec, playlistId: playlistId, serverId: serverId, isUserPicked: true)
            return
        }
        #if os(iOS)
        if photoIsCover, let image = pendingImage, let data = image.jpegData(compressionQuality: 0.85) {
            await manager.applyImageCover(data, playlistId: playlistId)
            // A photo supersedes any gradient choice → drop the stored gradient.
            store.remove(playlistId: playlistId, serverId: serverId)
        }
        #endif
        // Leading "Current" with no photo → no cover change (no cover-delete API exists).
    }

    private func deletePlaylist() async {
        guard let c = container else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await c.playlistService.deletePlaylist(id: playlistId, purgeDownloads: true)
            dismiss()
            onDeleted()
        } catch {
            Logger.playlist.error("EditPlaylistSheet: delete failed: \(error)")
            c.toastService.showError("Failed to delete playlist")
        }
    }
}
