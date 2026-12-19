// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Pixel-art Theme screen (prototype 06): built-in and installed theme packs with palette
/// swatches, tap-to-apply, `.lobittheme` import and pack removal.
struct PixelThemeScreen: View {
    let themes: [PixelTheme]
    let selectedId: String
    let onSelect: (String) -> Void
    let onImported: (PixelTheme) -> Void
    let onRemove: (String) -> Void

    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var errorMessage: String?
    @State private var themeToRemove: PixelTheme?
    @State private var showRemoveConfirm = false

    private static let themePackType = UTType(filenameExtension: "lobittheme") ?? .zip

    init(
        themes: [PixelTheme],
        selectedId: String,
        onSelect: @escaping (String) -> Void,
        onImported: @escaping (PixelTheme) -> Void,
        onRemove: @escaping (String) -> Void
    ) {
        self.themes = themes
        self.selectedId = selectedId
        self.onSelect = onSelect
        self.onImported = onImported
        self.onRemove = onRemove
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PixelBigTitle("Theme")

                PixelSectionHeader("Installed")

                VStack(spacing: 10) {
                    ForEach(themes) { theme in
                        themeCard(theme)
                    }
                }

                if let selectedTheme = themes.first(where: { $0.id == selectedId }) ?? themes.first {
                    PixelSectionHeader("Pack contents")
                    packContents(selectedTheme)
                }

                Button {
                    errorMessage = nil
                    showFileImporter = true
                } label: {
                    HStack(spacing: 10) {
                        PixelIcon(.download, size: 20, color: Color(pixelHex: palette.bg))
                        Text("Import theme pack…")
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

                Text("A theme pack is a .zip with theme.json (palette and font names), a fonts folder and an images folder. Lo-Bit checks it before installing, and packs must use original art.")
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
        .navigationTitle("Theme")
        #endif
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [Self.themePackType],
            allowsMultipleSelection: false
        ) { result in
            handleImportSelection(result)
        }
        .pixelConfirmationDialog(
            "Remove theme pack?",
            isPresented: $showRemoveConfirm,
            message: "The pack will be removed from this device. You can import it again later.",
            confirmTitle: "Remove",
            isDestructive: true,
            onConfirm: {
                if let themeToRemove {
                    removeThemePack(themeToRemove)
                }
            },
            style: .actionSheet
        )
        .onChange(of: showRemoveConfirm) { _, isPresented in
            if !isPresented {
                themeToRemove = nil
            }
        }
    }

    // MARK: - Theme card

    private func themeCard(_ theme: PixelTheme) -> some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let isSelected = theme.id == selectedId
        let isInstalled = !theme.isBuiltIn

        return PixelPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    onSelect(theme.id)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: theme.name)
                                    .pixelFont(.body)
                                    .foregroundStyle(Color(pixelHex: palette.text))
                                    .lineLimit(1)
                                Text(verbatim: byline(for: theme))
                                    .pixelFont(.label)
                                    .foregroundStyle(Color(pixelHex: palette.dim))
                                    .lineLimit(1)
                                if let pilotName = PilotCatalog.packPilotName(forThemeID: theme.id) {
                                    Text(verbatim: "+ pilot \(pilotName)")
                                        .pixelFont(.caption)
                                        .foregroundStyle(Color(pixelHex: palette.accent))
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            selectionMark(isSelected: isSelected)
                        }

                        themePreview(theme)
                        swatchRow(theme)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])

                if isInstalled {
                    PixelDivider()
                    Button {
                        themeToRemove = theme
                        showRemoveConfirm = true
                    } label: {
                        HStack(spacing: 6) {
                            PixelIcon(.minusCircle, size: 16, color: accent2)
                            Text("Remove pack")
                                .pixelFont(.label)
                                .foregroundStyle(accent2)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Remove \(theme.name)"))
                }
            }
        }
        .overlay {
            if isSelected {
                PixelClippedRectangle()
                    .stroke(accent2, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            }
        }
    }

    private func byline(for theme: PixelTheme) -> String {
        if theme.isBuiltIn {
            return "Built-in · \(theme.author)"
        }
        return "Imported pack · v\(theme.version)"
    }

    private func selectionMark(isSelected: Bool) -> some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)
        let accent = Color(pixelHex: palette.accent)

        return ZStack {
            if isSelected {
                Rectangle()
                    .fill(accent)
                PixelIcon(.check, size: 16, color: background)
            } else {
                Rectangle()
                    .fill(background)
                Rectangle()
                    .strokeBorder(line, lineWidth: 2)
            }
        }
        .frame(width: 28, height: 28)
    }

    private func themePreview(_ theme: PixelTheme) -> some View {
        let accent = Color(pixelHex: theme.palette.accent)
        let accent2 = Color(pixelHex: theme.palette.accent2)
        let line = Color(pixelHex: theme.palette.line)

        return HStack(alignment: .center, spacing: 10) {
            PixelThemeArtwork(palette: theme.palette)

            GeometryReader { geometry in
                VStack(alignment: .leading, spacing: 6) {
                    Rectangle()
                        .fill(accent2)
                        .frame(width: geometry.size.width * 0.70, height: 8)
                    Rectangle()
                        .fill(accent)
                        .frame(width: geometry.size.width * 0.50, height: 8)
                    Rectangle()
                        .fill(line)
                        .frame(width: geometry.size.width * 0.85, height: 8)
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 64)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func swatchRow(_ theme: PixelTheme) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(theme.palette.colors.enumerated()), id: \.offset) { _, hex in
                Rectangle()
                    .fill(Color(pixelHex: hex))
                    .frame(height: 20)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Pack contents

    private func packContents(_ theme: PixelTheme) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let fontName = theme.fontPostScriptName ?? "VT323 (pixel)"

        return PixelPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                infoRow(
                    label: "Palette",
                    value: "\(theme.palette.colors.count) colors",
                    dim: dim,
                    text: text
                )
                infoRow(label: "Font", value: fontName, dim: dim, text: text)
                infoRow(label: "Author", value: theme.author, dim: dim, text: text)
                infoRow(label: "Version", value: theme.version, dim: dim, text: text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func infoRow(
        label: LocalizedStringKey,
        value: String,
        dim: Color,
        text: Color
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .pixelFont(.label)
                .foregroundStyle(dim)
                .fixedSize(horizontal: true, vertical: false)
            Text(verbatim: value)
                .pixelFont(.label)
                .foregroundStyle(text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Import / remove actions

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        importThemePack(from: url)
    }

    private func importThemePack(from url: URL) {
        errorMessage = nil
        isImporting = true
        Task {
            do {
                let theme = try await Task.detached(priority: .userInitiated) {
                    try ThemePackImporter().importPack(from: url)
                }.value
                isImporting = false
                if let theme {
                    onImported(theme)
                } else {
                    // Pilot-only pack: no theme to show, but its pilot joins the Pilot screen.
                    ThemeStore.shared.reloadPackPilots()
                }
            } catch {
                isImporting = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func removeThemePack(_ theme: PixelTheme) {
        guard !theme.isBuiltIn else { return }
        errorMessage = nil
        do {
            try ThemePackImporter().remove(id: theme.id)
            themeToRemove = nil
            onRemove(theme.id)
        } catch {
            themeToRemove = nil
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Theme preview artwork

/// Small code-drawn cover preview using the theme's own palette (prototype `.theme-preview canvas`).
private struct PixelThemeArtwork: View {
    let palette: PixelPalette

    var body: some View {
        Canvas { context, size in
            let cell = min(size.width, size.height) / 16
            let colors = palette.colors.map { Color(pixelHex: $0) }
            guard colors.count >= 7 else { return }

            let rect: (Int, Int, Int, Int) -> CGRect = { x, y, width, height in
                CGRect(
                    x: CGFloat(x) * cell,
                    y: CGFloat(y) * cell,
                    width: CGFloat(width) * cell,
                    height: CGFloat(height) * cell
                )
            }

            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colors[0]))

            // Stars: accent2, highlight and dim pixels in the sky.
            context.fill(Path(rect(3, 2, 1, 1)), with: .color(colors[6]))
            context.fill(Path(rect(12, 1, 1, 1)), with: .color(colors[6]))
            context.fill(Path(rect(11, 4, 1, 1)), with: .color(colors[4]))
            context.fill(Path(rect(4, 5, 1, 1)), with: .color(colors[8]))

            // Sun: accent upper half, accent2 lower half.
            context.fill(Path(rect(6, 3, 4, 1)), with: .color(colors[5]))
            context.fill(Path(rect(5, 4, 6, 2)), with: .color(colors[5]))
            context.fill(Path(rect(5, 6, 6, 2)), with: .color(colors[6]))
            context.fill(Path(rect(6, 8, 4, 1)), with: .color(colors[6]))

            // Horizon line and a checkered foreground.
            context.fill(Path(rect(0, 9, 16, 1)), with: .color(colors[3]))
            for y in 10..<16 {
                for x in 0..<16 where (x + y) % 2 == 0 {
                    context.fill(Path(rect(x, y, 1, 1)), with: .color(colors[2]))
                }
            }
        }
        .frame(width: 64, height: 64)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
