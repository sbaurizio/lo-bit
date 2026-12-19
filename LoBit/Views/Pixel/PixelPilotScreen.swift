// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Pixel-art Pilot screen (prototype 13): choose the pilot portrait shown in the player
/// (Anna, Susie, No pilot, or future slots), preview the selected pilot, and swap the pilot
/// and cover positions in the player.
struct PixelPilotScreen: View {
    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var errorMessage: String?
    @State private var showRemoveConfirm = false

    private static let pilotPackType = UTType(filenameExtension: "lobitpilot") ?? .zip
    private static let themePackType = UTType(filenameExtension: "lobittheme") ?? .zip

    var body: some View {
        @Bindable var store = ThemeStore.shared
        let palette = store.palette
        let accent2 = Color(pixelHex: palette.accent2)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Pilot")

                Text("Chosen separately from the theme")
                    .pixelFont(.label)
                    .foregroundStyle(Color(pixelHex: palette.dim))
                    .padding(.top, -4)
                    .padding(.bottom, 10)

                PixelSectionHeader("Choose pilot")
                pilotGrid(selectedId: store.pilotId)

                PixelSectionHeader("Selected pilot")
                selectedPreview(
                    pilotOnLeft: $store.pilotOnLeft,
                    pilotSings: $store.pilotSings,
                    pilotBlinks: $store.pilotBlinks,
                    pilotAnimates: $store.pilotAnimates
                )

                Button {
                    errorMessage = nil
                    showFileImporter = true
                } label: {
                    HStack(spacing: 10) {
                        PixelIcon(.download, size: 20, color: Color(pixelHex: palette.bg))
                        Text("Import pilot…")
                            .pixelFont(.body)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pixel)
                .disabled(isImporting)
                .padding(.top, 12)

                if let errorMessage {
                    Text(verbatim: errorMessage)
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .accessibilityLabel(Text(verbatim: errorMessage))
                }

                Text("Import a .lobitpilot file, or a theme pack that includes a pilot. See theme-packs/README.md for the format.")
                    .pixelFont(.caption)
                    .foregroundStyle(Color(pixelHex: palette.dim))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelReadableWidth()
        }
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
        .pixelScanlines()
        .pixelBackButton()
        .miniPlayerBottomMargin()
        .loBitContentWidth()
        .tint(Color(pixelHex: palette.accent))
        #if os(iOS)
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        #else
        .navigationTitle("Pilot")
        #endif
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [Self.pilotPackType, Self.themePackType],
            allowsMultipleSelection: false
        ) { result in
            handleImportSelection(result)
        }
        .pixelConfirmationDialog(
            "Remove pilot?",
            isPresented: $showRemoveConfirm,
            message: removePilotMessage,
            confirmTitle: "Remove",
            isDestructive: true,
            onConfirm: {
                removeSelectedPilot()
            },
            style: .actionSheet
        )
    }

    // MARK: - Pilot grid

    private func pilotGrid(selectedId: String) -> some View {
        // Adaptive columns: two on iPhone widths (the 130-pt minimum and 408-pt content width cap
        // still fit only two per row up to a 440-pt wide screen), more on iPad widths.
        let columns = [
            GridItem(.adaptive(minimum: 130, maximum: 200), spacing: 10)
        ]
        let packPilots = ThemeStore.shared.availablePilots.filter { !$0.isBuiltIn }

        return LazyVGrid(columns: columns, spacing: 10) {
            PixelPilotChoiceCard(
                title: Text(verbatim: PilotCatalog.anna.displayName),
                subtitle: Text("Built-in pilot"),
                art: .pilot(PilotCatalog.annaID),
                isSelected: selectedId == PilotCatalog.annaID,
                isLocked: false,
                action: { ThemeStore.shared.pilotId = PilotCatalog.annaID }
            )
            PixelPilotChoiceCard(
                title: Text(verbatim: PilotCatalog.susie.displayName),
                subtitle: Text("Built-in pilot"),
                art: .pilot(PilotCatalog.susieID),
                isSelected: selectedId == PilotCatalog.susieID,
                isLocked: false,
                action: { ThemeStore.shared.pilotId = PilotCatalog.susieID }
            )
            ForEach(packPilots) { pilot in
                PixelPilotChoiceCard(
                    title: Text(verbatim: pilot.displayName),
                    subtitle: Text("Theme pack pilot"),
                    art: .pilot(pilot.id),
                    isSelected: selectedId == pilot.id,
                    isLocked: false,
                    action: { ThemeStore.shared.pilotId = pilot.id }
                )
            }
            PixelPilotChoiceCard(
                title: Text("No pilot"),
                subtitle: Text("Hides the portrait"),
                art: .noPilot,
                isSelected: selectedId == ThemeStore.noPilotId,
                isLocked: false,
                action: { ThemeStore.shared.pilotId = ThemeStore.noPilotId }
            )
        }
    }

    // MARK: - Selected pilot preview

    @ViewBuilder
    private func selectedPreview(
        pilotOnLeft: Binding<Bool>,
        pilotSings: Binding<Bool>,
        pilotBlinks: Binding<Bool>,
        pilotAnimates: Binding<Bool>
    ) -> some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)
        let selectedPilot = PilotCatalog.pilot(id: store.pilotId)

        VStack(alignment: .leading, spacing: 10) {
            PixelPanel(padding: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    if store.showsPilot {
                        HStack(alignment: .center, spacing: 12) {
                            if store.pilotOnLeft {
                                pilotPreviewVisual
                                pilotPreviewInfo
                            } else {
                                pilotPreviewInfo
                                pilotPreviewVisual
                            }
                        }
                    } else {
                        HStack(alignment: .center, spacing: 12) {
                            PixelPanel(padding: 0) {
                                PixelPilotPixelGrid(rows: PixelPilotArt.noPilotRows, color: dim)
                                    .frame(width: 106.0 * 40.0 / 54.0, height: 106)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(width: 105, height: 161)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("No pilot")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text("Portrait hidden")
                                    .pixelFont(.label)
                                    .foregroundStyle(accent)
                                Text("The player shows the cover only; the mini player falls back to the track cover.")
                                    .pixelFont(.label)
                                    .foregroundStyle(dim)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 4)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if !selectedPilot.isBuiltIn {
                        PixelDivider()
                        Button {
                            errorMessage = nil
                            showRemoveConfirm = true
                        } label: {
                            HStack(spacing: 6) {
                                PixelIcon(.minusCircle, size: 16, color: accent2)
                                Text("Remove pilot")
                                    .pixelFont(.label)
                                    .foregroundStyle(accent2)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Remove \(selectedPilot.displayName)"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pixelBrackets()

            PixelPanel(padding: 0) {
                VStack(spacing: 0) {
                    playerLayoutRow(isEnabled: store.showsPilot)
                    if store.showsPilot {
                        PixelDivider()
                        Toggle(isOn: pilotOnLeft) {
                            HStack(spacing: 10) {
                                PixelIcon(.chevronLeft, size: 32, color: accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Pilot on the left")
                                        .pixelFont(.body)
                                        .foregroundStyle(text)
                                    Group {
                                        if store.playerCoverFirst {
                                            Text("Turn off to mirror the pilot rail and cover")
                                        } else {
                                            Text("Turn off to swap the pilot and cover in the player")
                                        }
                                    }
                                    .pixelFont(.caption)
                                    .foregroundStyle(dim)
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .toggleStyle(.pixel)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(minHeight: 52)
                    }
                    PixelDivider()
                    Toggle(isOn: pilotSingsBinding(pilotAnimates, isEnabled: store.showsPilot)) {
                        HStack(spacing: 10) {
                            PixelIcon(.motion, size: 32, color: accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Animate pilot")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text("Off: the portrait stays completely still")
                                    .pixelFont(.caption)
                                    .foregroundStyle(dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .toggleStyle(.pixel)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 52)
                    .disabled(!store.showsPilot)
                    .opacity(store.showsPilot ? 1 : 0.4)
                    PixelDivider()
                    Toggle(isOn: pilotSingsBinding(pilotSings, isEnabled: store.showsPilot && store.pilotAnimates)) {
                        HStack(spacing: 10) {
                            PixelIcon(.mic, size: 32, color: accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pilot sings")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text("Mouth moves with the music")
                                    .pixelFont(.caption)
                                    .foregroundStyle(dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .toggleStyle(.pixel)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 52)
                    .disabled(!(store.showsPilot && store.pilotAnimates))
                    .opacity(store.showsPilot && store.pilotAnimates ? 1 : 0.4)
                    PixelDivider()
                    Toggle(isOn: pilotSingsBinding(pilotBlinks, isEnabled: store.showsPilot && store.pilotAnimates)) {
                        HStack(spacing: 10) {
                            PixelIcon(.face, size: 32, color: accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pilot blinks")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text("Eyes close every few seconds")
                                    .pixelFont(.caption)
                                    .foregroundStyle(dim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .toggleStyle(.pixel)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 52)
                    .disabled(!(store.showsPilot && store.pilotAnimates))
                    .opacity(store.showsPilot && store.pilotAnimates ? 1 : 0.4)
                }
            }
        }
    }

    /// Visual of the selected pilot preview: the large pilot panel in Pilot first, the mini rail
    /// pilot card (native 95x127 sprite) in Cover first.
    @ViewBuilder
    private var pilotPreviewVisual: some View {
        if ThemeStore.shared.playerCoverFirst {
            PixelMiniPilotCard(isPlaying: false)
        } else {
            PixelPilotPortraitPanel(width: 105, isActive: false)
        }
    }

    /// Text column of the selected pilot preview, shown beside the layout visual.
    private var pilotPreviewInfo: some View {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)

        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: pilot.displayName)
                .pixelFont(.body)
                .foregroundStyle(text)
            if pilot.isBuiltIn {
                Text("Built-in · Lo-Bit")
                    .pixelFont(.label)
                    .foregroundStyle(accent)
            } else {
                Text(verbatim: pilot.themeName ?? "")
                    .pixelFont(.label)
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }
            Text(pilotSummary(for: pilot.id))
                .pixelFont(.label)
                .foregroundStyle(dim)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .padding(.bottom, 6)
            NavigationLink {
                PixelPilotPreviewScreen()
            } label: {
                HStack(spacing: 4) {
                    Text("Preview")
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                    PixelIcon(.chevronRight, size: 16, color: accent)
                }
                .padding(.horizontal, 8)
                .frame(height: 32)
                .overlay {
                    Rectangle()
                        .strokeBorder(line, lineWidth: 2)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Player layout" row of the Pilot screen (prototype 16 setting mock): Pilot first (pilot
    /// panel large) or Cover first (big cover with the mini pilot rail). Disabled with no pilot.
    private func playerLayoutRow(isEnabled: Bool) -> some View {
        let store = ThemeStore.shared
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let isCoverFirst = store.playerCoverFirst

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                PixelIcon(.face, size: 32, color: accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Player layout")
                        .pixelFont(.body)
                        .foregroundStyle(text)
                    Text("Which panel gets the large slot")
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 4) {
                layoutSegmentButton(
                    title: "Pilot first",
                    isSelected: !isCoverFirst,
                    palette: palette
                ) {
                    ThemeStore.shared.playerCoverFirst = false
                }
                layoutSegmentButton(
                    title: "Cover first",
                    isSelected: isCoverFirst,
                    palette: palette
                ) {
                    ThemeStore.shared.playerCoverFirst = true
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }

    /// One button of the pixel segmented control (prototype `.seg-pick-btn`): 32 pt high, 2 pt
    /// clipped corners, accent fill when selected.
    private func layoutSegmentButton(
        title: LocalizedStringKey,
        isSelected: Bool,
        palette: PixelPalette,
        action: @escaping () -> Void
    ) -> some View {
        let background = Color(pixelHex: isSelected ? palette.accent : palette.bg)
        let border = Color(pixelHex: isSelected ? palette.hi : palette.line)
        let foreground = Color(pixelHex: isSelected ? palette.bg : palette.dim)

        return Button(action: action) {
            Text(title)
                .pixelFont(.label)
                .foregroundStyle(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background {
                    PixelClippedRectangle(cut: 2)
                        .fill(background)
                }
                .overlay {
                    PixelClippedRectangle(cut: 2)
                        .stroke(border, lineWidth: 2)
                        .padding(1)
                        .allowsHitTesting(false)
                }
                .clipShape(PixelClippedRectangle(cut: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Import / remove actions

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        importPilotPack(from: url)
    }

    private func importPilotPack(from url: URL) {
        errorMessage = nil
        isImporting = true
        Task {
            do {
                let manifest = try await Task.detached(priority: .userInitiated) {
                    try ThemePackImporter().importPilotPack(from: url)
                }.value
                isImporting = false
                let store = ThemeStore.shared
                if let theme = manifest.makeTheme() {
                    store.addInstalledThemeWithoutSelecting(theme)
                } else {
                    store.reloadPackPilots()
                }
                if let pilot = manifest.pilot {
                    store.pilotId = Pilot.packID(themeID: manifest.id, pilotID: pilot.id)
                }
            } catch {
                isImporting = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func removeSelectedPilot() {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        guard !pilot.isBuiltIn, let themeID = pilot.themeID else { return }
        errorMessage = nil
        do {
            try ThemePackImporter().remove(id: themeID)
            store.removeInstalledTheme(id: themeID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var removePilotMessage: LocalizedStringKey {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        if let themeID = pilot.themeID,
           let theme = store.installed.first(where: { $0.id == themeID }) {
            let themeName: String = theme.name
            return "This pilot comes with the theme \(themeName): removing it removes the theme too."
        }
        return "The pilot will be removed from this device. You can import it again later."
    }

    private func pilotSingsBinding(_ binding: Binding<Bool>, isEnabled: Bool) -> Binding<Bool> {
        Binding(
            get: { binding.wrappedValue },
            set: { newValue in
                guard isEnabled else { return }
                binding.wrappedValue = newValue
            }
        )
    }
}

// MARK: - Pilot card

private enum PixelPilotCardArt {
    case pilot(String)
    case noPilot
    case silhouette(Int)
}

/// One card of the pilot grid (prototype `.pilot-card`): art on top, name and subtitle below,
/// selection mark in the top-right corner. Locked slots are not tappable.
private struct PixelPilotChoiceCard: View {
    let title: Text
    let subtitle: Text
    let art: PixelPilotCardArt
    let isSelected: Bool
    let isLocked: Bool
    let action: (() -> Void)?

    var body: some View {
        if let action, !isLocked {
            Button(action: action) {
                cardContent
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(subtitle)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        } else {
            cardContent
                .accessibilityElement(children: .combine)
                .accessibilityLabel(title)
                .accessibilityValue(subtitle)
        }
    }

    private var cardContent: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let bg = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)

        return PixelPanel(padding: 0) {
            VStack(spacing: 1) {
                PixelPilotCardArtView(art: art, height: 108)
                    .frame(height: 108, alignment: .bottom)
                    .frame(maxWidth: .infinity)

                title
                    .pixelFont(.body)
                    .foregroundStyle(isLocked ? dim : text)
                    .lineLimit(1)
                    .padding(.top, 4)
                subtitle
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }
            .padding(.top, 8)
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if isSelected {
                PixelClippedRectangle()
                    .stroke(accent2, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            selectionMark(accent: accent, bg: bg, line: line, dim: dim)
                .padding(6)
        }
    }

    private func selectionMark(accent: Color, bg: Color, line: Color, dim: Color) -> some View {
        ZStack {
            if isSelected {
                Rectangle()
                    .fill(accent)
                PixelIcon(.check, size: 16, color: bg)
            } else {
                Rectangle()
                    .fill(bg)
                Rectangle()
                    .strokeBorder(line, lineWidth: 2)
                if isLocked {
                    PixelPilotPixelGrid(rows: PixelPilotArt.lockRows, color: dim)
                        .frame(width: 16, height: 16)
                }
            }
        }
        .frame(width: 28, height: 28)
    }
}

/// Static card artwork: a built-in pilot's still sprite, the "No pilot" glyph or a locked-slot silhouette.
private struct PixelPilotCardArtView: View {
    let art: PixelPilotCardArt
    let height: CGFloat

    var body: some View {
        switch art {
        case .pilot(let id):
            pilotArt(id: id)
        case .noPilot:
            PixelPilotPixelGrid(
                rows: PixelPilotArt.noPilotRows,
                color: Color(pixelHex: ThemeStore.shared.palette.dim)
            )
            .frame(width: height * 40.0 / 54.0, height: height)
        case .silhouette(let variant):
            PixelPilotPixelGrid(
                rows: PixelPilotArt.silhouetteRows(variant: variant),
                color: Color(pixelHex: ThemeStore.shared.palette.line)
            )
            .frame(width: height * 40.0 / 54.0, height: height)
        }
    }

    @ViewBuilder
    private func pilotArt(id: String) -> some View {
        let pilot = PilotCatalog.pilot(id: id)
        let aspect = CGFloat(pilot.width) / CGFloat(pilot.height)
        if let image = PilotSpriteCache.image(pilotId: pilot.id, blink: false, sing: false, glow: false) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .aspectRatio(aspect, contentMode: .fit)
                .frame(width: height * aspect, height: height)
        } else {
            Color.clear
                .frame(width: height * aspect, height: height)
        }
    }
}

// MARK: - Portrait panel

/// Small or large pilot panel used by the selected-pilot card and the preview screen: label row
/// with pilot name and activity dot above the animated `PilotPortrait`.
private struct PixelPilotPortraitPanel: View {
    let width: CGFloat
    let isActive: Bool

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let innerWidth = max(width - 10, 0)

        PixelPanel(padding: 5) {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Text(verbatim: ThemeStore.shared.pilotDisplayName)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .textCase(.uppercase)
                    Spacer(minLength: 0)
                    Text(verbatim: isActive ? "●" : "○")
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                }
                .padding(.horizontal, 5)
                .padding(.top, 3)

                PilotPortrait(isActive: isActive)
                    .frame(width: innerWidth, height: innerWidth * 127.0 / 95.0)
            }
        }
        .frame(width: width)
    }
}

// MARK: - Pilot preview screen

/// Pilot preview (prototype 13 phones 4/5): idle blink and playing sing + glow toggled with
/// the preview button, plus the pilot details rows.
private struct PixelPilotPreviewScreen: View {
    @State private var isPreviewPlaying = false

    var body: some View {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle(verbatim: pilot.displayName)

                if pilot.isBuiltIn {
                    Text("Built-in pilot · Lo-Bit")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .padding(.top, -4)
                        .padding(.bottom, 10)
                } else {
                    Text("Theme pack pilot · Lo-Bit")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .padding(.top, -4)
                        .padding(.bottom, 10)
                }

                PixelSectionHeader("Preview")
                PixelPanel(padding: 12) {
                    VStack(spacing: 0) {
                        PixelPilotPortraitPanel(width: 200, isActive: isPreviewPlaying)

                        HStack(spacing: 10) {
                            Button {
                                isPreviewPlaying.toggle()
                            } label: {
                                PixelPanel(padding: 0) {
                                    PixelIcon(isPreviewPlaying ? .pause : .play, size: 24, color: accent)
                                        .frame(width: 48, height: 48)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isPreviewPlaying ? "Stop preview" : "Play preview")

                            VStack(alignment: .leading, spacing: 1) {
                                Text("Preview playback")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text(isPreviewPlaying ? previewPlayingLabel(for: pilot.id) : "Idle — blinks every 4 s")
                                    .pixelFont(.caption)
                                    .foregroundStyle(dim)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 10)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity)
                    }
                }
                .pixelBrackets()

                PixelSectionHeader("Details")
                PixelPanel(padding: 0) {
                    VStack(spacing: 0) {
                        detailRow(
                            icon: .face,
                            title: "Source",
                            value: pilot.isBuiltIn
                                ? Text("Built-in")
                                : Text(verbatim: pilot.themeName ?? "")
                        )
                        PixelDivider()
                        detailRow(
                            icon: .sparkles,
                            title: "Animation",
                            value: pilot.isBuiltIn
                                ? Text("Blink · Sing")
                                : Text("Theme pack frames")
                        )
                        PixelDivider()
                        detailRow(icon: .note, title: "Shown in", value: Text("Player · Mini"))
                    }
                }

                Text("More pilots are on the way from original concept art; theme packs can bring one in images/pilot.png.")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelReadableWidth()
        }
        .pixelScreenBackground()
        .loBitHideTopScrollEdgeEffect()
        .pixelScanlines()
        .pixelBackButton()
        .miniPlayerBottomMargin()
        .loBitContentWidth()
        .tint(accent)
        #if os(iOS)
        .navigationTitle("")
        .navigationBarTitleDisplayModeInline()
        .toolbarBackground(.hidden, for: .navigationBar)
        #else
        .navigationTitle(Text(verbatim: ThemeStore.shared.pilotDisplayName))
        #endif
    }

    private func detailRow(icon: PixelIconName, title: LocalizedStringKey, value: Text) -> some View {
        let palette = ThemeStore.shared.palette

        return HStack(spacing: 10) {
            PixelIcon(icon, size: 32, color: Color(pixelHex: palette.accent))
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(Color(pixelHex: palette.text))
            Spacer(minLength: 8)
            value
                .pixelFont(.caption)
                .foregroundStyle(Color(pixelHex: palette.dim))
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
    }
}

// MARK: - Pilot copy

/// Animation flavour line for the selected pilot.
private func pilotSummary(for pilotId: String) -> LocalizedStringKey {
    let pilot = PilotCatalog.pilot(id: pilotId)
    if !pilot.isBuiltIn {
        return "Blinks when idle; animates its frames while music plays."
    }
    if pilot.id == PilotCatalog.susieID {
        return "Blinks when idle; sings and pulses her headphone glow while music plays."
    }
    return "Blinks when idle; sings and pulses her visor while music plays."
}

/// Active-preview status line for the selected pilot.
private func previewPlayingLabel(for pilotId: String) -> LocalizedStringKey {
    let pilot = PilotCatalog.pilot(id: pilotId)
    if !pilot.isBuiltIn {
        return "Playing — animates frames"
    }
    if pilot.id == PilotCatalog.susieID {
        return "Playing — sings, headset glows"
    }
    return "Playing — sings, visor pulses"
}

// MARK: - Pixel grid drawing

/// Draws a character grid ("x" = filled) as crisp square pixels, centered in its frame.
private struct PixelPilotPixelGrid: View {
    let rows: [String]
    let color: Color

    var body: some View {
        Canvas { context, size in
            let gridHeight = rows.count
            let gridWidth = max(rows.map(\.count).max() ?? 1, 1)
            let cell = min(size.width / CGFloat(gridWidth), size.height / CGFloat(gridHeight))
            guard cell > 0 else { return }
            let offsetX = (size.width - CGFloat(gridWidth) * cell) / 2
            let offsetY = (size.height - CGFloat(gridHeight) * cell) / 2

            for (rowIndex, row) in rows.enumerated() {
                let cells = Array(row)
                var column = 0
                while column < cells.count {
                    guard cells[column] == "x" else {
                        column += 1
                        continue
                    }
                    let start = column
                    while column < cells.count && cells[column] == "x" {
                        column += 1
                    }
                    let rect = CGRect(
                        x: offsetX + CGFloat(start) * cell,
                        y: offsetY + CGFloat(rowIndex) * cell,
                        width: CGFloat(column - start) * cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Abstract placeholder grids of prototype 13 (40x54): the "No pilot" glyph and the two locked
/// slot silhouettes, plus the 16x16 lock glyph missing from `PixelIcons`. Original art, no faces.
nonisolated enum PixelPilotArt {
    static let width = 40
    static let height = 54

    static let noPilotRows: [String] = makeNoPilotRows()
    static let roundSilhouetteRows: [String] = makeSilhouetteRows(variant: 0)
    static let angularSilhouetteRows: [String] = makeSilhouetteRows(variant: 1)

    static let lockRows: [String] = [
        "................",
        ".....xxxxxx.....",
        "....xx....xx....",
        "....xx....xx....",
        "....xx....xx....",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xx........xx..",
        "..xx...xx...xx..",
        "..xx...xx...xx..",
        "..xx...xx...xx..",
        "..xx........xx..",
        "..xx........xx..",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "................"
    ]

    static func silhouetteRows(variant: Int) -> [String] {
        variant == 0 ? roundSilhouetteRows : angularSilhouetteRows
    }

    private static func makeNoPilotRows() -> [String] {
        var grid = [[Bool]](repeating: [Bool](repeating: false, count: width), count: height)

        for x in 7...32 where (x - 7) % 4 < 2 {
            grid[8][x] = true
            grid[45][x] = true
        }
        for y in 8...45 where (y - 8) % 4 < 2 {
            grid[y][7] = true
            grid[y][32] = true
        }
        for t in 0...24 {
            let x = 9 + t
            let y = 15 + t
            grid[y][x] = true
            if x + 1 < width {
                grid[y][x + 1] = true
            }
            if y + 1 < height {
                grid[y + 1][x] = true
                if x + 1 < width {
                    grid[y + 1][x + 1] = true
                }
            }
        }
        return gridRows(grid)
    }

    private static func makeSilhouetteRows(variant: Int) -> [String] {
        var grid = [[Bool]](repeating: [Bool](repeating: false, count: width), count: height)

        if variant == 0 {
            // Round head and stepped shoulders: one flat colour, no features.
            for y in 7...25 {
                let dy = y - 16
                let half = Int(Double(max(0, 81 - dy * dy)).squareRoot())
                for x in (20 - half)..<(20 + half) where x >= 0 && x < width {
                    grid[y][x] = true
                }
            }
            let steps = [6, 8, 10, 12, 14, 15, 16, 17, 17]
            for (index, half) in steps.enumerated() {
                let top = 32 + index * 2
                for x in (20 - half)..<(20 + half) where x >= 0 && x < width {
                    grid[top][x] = true
                    grid[top + 1][x] = true
                }
            }
        } else {
            // Angular diamond head and block shoulders.
            for y in 6...27 {
                let half = 11 - abs(y - 16)
                if half > 0 {
                    for x in (20 - half)..<(20 + half) where x >= 0 && x < width {
                        grid[y][x] = true
                    }
                }
            }
            for y in 32...49 {
                let inset = y > 46 ? (y - 46) * 2 : 0
                for x in (4 + inset)...(35 - inset) where x >= 0 && x < width {
                    grid[y][x] = true
                }
            }
        }

        var y = 40
        while y < height {
            for x in 0..<width where grid[y][x] && (x + y) % 4 == 0 {
                grid[y][x] = false
            }
            y += 2
        }
        return gridRows(grid)
    }

    private static func gridRows(_ grid: [[Bool]]) -> [String] {
        grid.map { row in
            row.map { $0 ? "x" : "." }.joined()
        }
    }
}
