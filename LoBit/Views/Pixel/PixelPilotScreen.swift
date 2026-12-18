// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

/// Pixel-art Pilot screen (prototype 13): choose the pilot portrait shown in the player
/// (Anna, Susie, No pilot, or future slots), preview the selected pilot, and swap the pilot
/// and cover positions in the player.
struct PixelPilotScreen: View {
    var body: some View {
        @Bindable var store = ThemeStore.shared
        let palette = store.palette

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
                selectedPreview(pilotOnLeft: $store.pilotOnLeft)

                Text("Theme packs can add a pilot image (images/pilot.png) to this grid, chosen separately from the palette and font.")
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
    }

    // MARK: - Pilot grid

    private func pilotGrid(selectedId: String) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]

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
            PixelPilotChoiceCard(
                title: Text("No pilot"),
                subtitle: Text("Hides the portrait"),
                art: .noPilot,
                isSelected: selectedId == ThemeStore.noPilotId,
                isLocked: false,
                action: { ThemeStore.shared.pilotId = ThemeStore.noPilotId }
            )
            PixelPilotChoiceCard(
                title: Text("Coming soon"),
                subtitle: Text("Locked slot"),
                art: .silhouette(1),
                isSelected: false,
                isLocked: true,
                action: nil
            )
        }
    }

    // MARK: - Selected pilot preview

    @ViewBuilder
    private func selectedPreview(pilotOnLeft: Binding<Bool>) -> some View {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        let palette = store.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)

        VStack(alignment: .leading, spacing: 10) {
            PixelPanel(padding: 10) {
                if store.showsPilot {
                    HStack(alignment: .center, spacing: 12) {
                        PixelPilotPortraitPanel(width: 105, isActive: false)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: pilot.displayName)
                                .pixelFont(.body)
                                .foregroundStyle(text)
                            Text("Built-in · Lo-Bit")
                                .pixelFont(.label)
                                .foregroundStyle(accent)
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
            }
            .pixelBrackets()

            if store.showsPilot {
                PixelPanel(padding: 0) {
                    Toggle(isOn: pilotOnLeft) {
                        HStack(spacing: 10) {
                            PixelIcon(.face, size: 32, color: accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pilot on the left")
                                    .pixelFont(.body)
                                    .foregroundStyle(text)
                                Text("Turn off to swap the pilot and cover in the player")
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
            }
        }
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
        let aspect = CGFloat(pilot.sprite.width) / CGFloat(pilot.sprite.height)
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

                Text("Built-in pilot · Lo-Bit")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .padding(.top, -4)
                    .padding(.bottom, 10)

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
                        detailRow(icon: .face, title: "Source", value: "Built-in")
                        PixelDivider()
                        detailRow(icon: .sparkles, title: "Animation", value: "Blink · Sing")
                        PixelDivider()
                        detailRow(icon: .note, title: "Shown in", value: "Player · Mini")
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

    private func detailRow(icon: PixelIconName, title: LocalizedStringKey, value: LocalizedStringKey) -> some View {
        let palette = ThemeStore.shared.palette

        return HStack(spacing: 10) {
            PixelIcon(icon, size: 32, color: Color(pixelHex: palette.accent))
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(Color(pixelHex: palette.text))
            Spacer(minLength: 8)
            Text(value)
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

/// Animation flavour line for the selected built-in pilot.
private func pilotSummary(for pilotId: String) -> LocalizedStringKey {
    if PilotCatalog.pilot(id: pilotId).id == PilotCatalog.susieID {
        return "Blinks when idle; sings and pulses her headphone glow while music plays."
    }
    return "Blinks when idle; sings and pulses her visor while music plays."
}

/// Active-preview status line for the selected built-in pilot.
private func previewPlayingLabel(for pilotId: String) -> LocalizedStringKey {
    if PilotCatalog.pilot(id: pilotId).id == PilotCatalog.susieID {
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
