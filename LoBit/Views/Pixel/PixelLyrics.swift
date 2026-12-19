// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftSonic
import SwiftUI

/// In-place pixel lyrics panel of the full player (prototype 10, style C). Replaces the artwork /
/// Anna portrait row while the player's Lyrics action is on: synced lines follow
/// `LyricsViewModel.currentLineIndex`, tapping a line seeks, the header holds the language menu
/// and the auto-scroll toggle, and Anna sings in the bottom-right corner.
struct PixelLyricsView: View {
    @Bindable var viewModel: LyricsViewModel
    let playerState: PlayerState

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var showLanguageMenu = false

    private static let topAnchorID = "pixel-lyrics.top"

    var body: some View {
        PixelPanel(padding: 0) {
            ZStack(alignment: .bottomTrailing) {
                panelBody
                if showsPilot {
                    annaCorner
                        .padding(.trailing, 6)
                        .padding(.bottom, 6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .pixelBrackets()
        .pixelReadableWidth()
        .onAppear {
            viewModel.setVisible(true)
            viewModel.update(elapsedMs: currentElapsedMs)
        }
        .onDisappear {
            viewModel.setVisible(false)
        }
        // A track change hands this view a new view model instance without the view appearing
        // again; mirror LyricsView's lifecycle handling so line tracking keeps running.
        .onChange(of: viewModel.songId) { _, _ in
            viewModel.setVisible(true)
            viewModel.update(elapsedMs: currentElapsedMs)
        }
        .onChange(of: viewModel.isPlaying) { _, _ in
            viewModel.reconcileTracking()
        }
    }

    private var currentElapsedMs: Int {
        Int(playerState.position * 1000)
    }

    private var isPlaying: Bool {
        playerState.playbackState == .playing || playerState.playbackState == .loading
    }

    private var showsPilot: Bool {
        ThemeStore.shared.showsPilot
    }

    // MARK: - Panel body

    @ViewBuilder
    private var panelBody: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        switch viewModel.state {
        case .loading:
            statePanel {
                PixelLyricsSpinner()
            }
        case .loaded(let structured):
            loadedPanel(structured)
        case .empty:
            statePanel {
                VStack(spacing: 10) {
                    PixelLyricsGlyph(.noteList, size: 64, color: dim)
                    Text("No lyrics available")
                        .pixelFont(.body)
                        .foregroundStyle(text)
                }
            }
        case .unsupported:
            statePanel {
                VStack(spacing: 10) {
                    PixelLyricsGlyph(.warningTriangle, size: 64, color: dim)
                    Text("Lyrics not supported")
                        .pixelFont(.body)
                        .foregroundStyle(text)
                    Text("Update your Navidrome server to enable the songLyrics extension")
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineSpacing(2)
                }
            }
        case .error(let message):
            statePanel {
                VStack(spacing: 10) {
                    PixelLyricsGlyph(.warningOctagon, size: 64, color: dim)
                    Text("Failed to load lyrics")
                        .pixelFont(.body)
                        .foregroundStyle(text)
                    Text(message)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineSpacing(2)
                }
            }
        }
    }

    private func statePanel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .padding(.leading, 14)
            .padding(.trailing, showsPilot ? 113 : 14)
            .pixelReadableWidth(480)
    }

    // MARK: - Loaded lyrics

    private func loadedPanel(_ structured: StructuredLyrics) -> some View {
        let currentLanguage = structured.lang ?? viewModel.selectedLanguage ?? "und"

        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(currentLanguage: currentLanguage)
                    .zIndex(1)
                lyricsScroll(structured)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .pixelReadableWidth()
            .onAppear {
                viewModel.update(elapsedMs: currentElapsedMs)
                // Wait for the scroll view's first layout pass before centering the active line.
                DispatchQueue.main.async {
                    scrollToCurrent(proxy, animated: false)
                }
            }
            .onChange(of: viewModel.currentLineIndex) { _, newIndex in
                guard newIndex != nil else { return }
                scrollToCurrent(proxy, animated: true)
            }
            .onChange(of: viewModel.autoScrollEnabled) { _, enabled in
                guard enabled else { return }
                scrollToCurrent(proxy, animated: true)
            }
            .onChange(of: viewModel.isUserScrolling) { _, scrolling in
                guard !scrolling else { return }
                scrollToCurrent(proxy, animated: true)
            }
            .onChange(of: viewModel.selectedLanguage) { _, _ in
                viewModel.update(elapsedMs: currentElapsedMs)
                if viewModel.currentLineIndex != nil {
                    scrollToCurrent(proxy, animated: false)
                } else {
                    proxy.scrollTo(Self.topAnchorID, anchor: .top)
                }
            }
        }
    }

    private func header(currentLanguage: String) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let grid = Color(pixelHex: palette.grid)
        let currentName = displayName(for: currentLanguage)

        return HStack(spacing: 6) {
            if viewModel.availableLanguages.count > 1 {
                #if os(iOS)
                Button {
                    showLanguageMenu.toggle()
                } label: {
                    HStack(spacing: 6) {
                        PixelLyricsGlyph(.globe, size: 22, color: accent)
                        Text(verbatim: currentName)
                            .pixelFont(.label)
                            .foregroundStyle(text)
                            .lineLimit(1)
                        PixelLyricsGlyph(.caretDown, size: 16, color: dim)
                    }
                    .frame(height: 32)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Language"))
                .accessibilityValue(Text(verbatim: currentName))
                .pixelMenu(isPresented: $showLanguageMenu, anchor: .host(edge: .leading)) {
                    PixelMenuPanel(minWidth: 200) {
                        ForEach(Array(viewModel.availableLanguages.enumerated()), id: \.element) { index, lang in
                            if index > 0 {
                                PixelDivider()
                            }
                            PixelMenuRow(
                                verbatim: displayName(for: lang),
                                isSelected: lang == currentLanguage,
                                showsCheckmark: true
                            ) {
                                showLanguageMenu = false
                                viewModel.selectLanguage(lang)
                            }
                        }
                    }
                }
                #else
                Menu {
                    ForEach(viewModel.availableLanguages, id: \.self) { lang in
                        Button(displayName(for: lang)) {
                            viewModel.selectLanguage(lang)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        PixelLyricsGlyph(.globe, size: 22, color: accent)
                        Text(verbatim: currentName)
                            .pixelFont(.label)
                            .foregroundStyle(text)
                            .lineLimit(1)
                        PixelLyricsGlyph(.caretDown, size: 16, color: dim)
                    }
                    .frame(height: 32)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Language"))
                .accessibilityValue(Text(verbatim: currentName))
                #endif
            }

            Spacer(minLength: 0)

            Button {
                viewModel.autoScrollEnabled.toggle()
            } label: {
                PixelLyricsGlyph(
                    viewModel.autoScrollEnabled ? .autoscrollOn : .autoscrollOff,
                    size: 24,
                    color: viewModel.autoScrollEnabled ? accent2 : dim
                )
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Auto-scroll"))
            .accessibilityValue(viewModel.autoScrollEnabled ? Text("On") : Text("Off"))
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .frame(height: 40)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(grid)
                .frame(height: 2)
                .allowsHitTesting(false)
        }
    }

    private func lyricsScroll(_ structured: StructuredLyrics) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)
        let isSynced = structured.synced
        let currentIndex = viewModel.currentLineIndex

        return ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(structured.line.enumerated()), id: \.offset) { index, line in
                    lyricLine(
                        value: line.value,
                        start: line.start,
                        index: index,
                        isSynced: isSynced,
                        currentIndex: currentIndex,
                        text: text,
                        dim: dim,
                        accent2: accent2
                    )
                    .id(index)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .padding(.leading, 10)
            .padding(.trailing, showsPilot ? 113 : 10)
            .padding(.bottom, 16)
            .id(Self.topAnchorID)
        }
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, newPhase in
            switch newPhase {
            case .interacting:
                viewModel.userStartedScrolling()
            case .decelerating, .idle:
                guard viewModel.isUserScrolling else { return }
                viewModel.userStoppedScrolling()
            default:
                break
            }
        }
    }

    @ViewBuilder
    private func lyricLine(
        value: String,
        start: Int?,
        index: Int,
        isSynced: Bool,
        currentIndex: Int?,
        text: Color,
        dim: Color,
        accent2: Color
    ) -> some View {
        let color = lineColor(
            index: index,
            currentIndex: currentIndex,
            isSynced: isSynced,
            text: text,
            dim: dim,
            accent2: accent2
        )
        let label = Text(value)
            .pixelFont(.body)
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)

        if isSynced && start != nil {
            Button {
                viewModel.userTapped(lineIndex: index)
            } label: {
                label
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            label
        }
    }

    private func lineColor(
        index: Int,
        currentIndex: Int?,
        isSynced: Bool,
        text: Color,
        dim: Color,
        accent2: Color
    ) -> Color {
        guard isSynced, let currentIndex else { return text }
        if index == currentIndex { return accent2 }
        if index < currentIndex { return dim }
        return text
    }

    // MARK: - Auto-scroll

    private func scrollToCurrent(_ proxy: ScrollViewProxy, animated: Bool) {
        guard viewModel.autoScrollEnabled,
              !viewModel.isUserScrolling,
              let index = viewModel.currentLineIndex else { return }
        let motionAllowed = !ThemeStore.shared.reduceMotion && !systemReduceMotion
        if animated && motionAllowed {
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo(index, anchor: .center)
            }
        } else {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    private func displayName(for lang: String) -> String {
        guard lang != "und", lang != "xxx" else { return "—" }
        return Locale.current.localizedString(forLanguageCode: lang)?.capitalized ?? lang.uppercased()
    }

    // MARK: - Anna in the corner

    private var annaCorner: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        return PixelPanel(padding: 0) {
            VStack(spacing: 2) {
                HStack(spacing: 0) {
                    Text(verbatim: ThemeStore.shared.pilotDisplayName)
                        .pixelFont(.label)
                        .foregroundStyle(accent)
                        .textCase(.uppercase)
                    Spacer(minLength: 0)
                    Text(verbatim: isPlaying ? "●" : "○")
                        .pixelFont(.label)
                        .foregroundStyle(accent2)
                }
                .padding(.horizontal, 5)
                .padding(.top, 4)

                PilotPortrait(isActive: isPlaying)
                    .frame(width: 95, height: 127)
                    .padding(.bottom, 5)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: 105)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Loading spinner

/// Pixel-art loading spinner (prototype 10 `.spinner`): 3x3 grid of 10-pt cells with a 4-pt gap,
/// hidden centre cell and a stepped accent fade chasing around the ring. Static when motion is
/// reduced (theme switch or system setting).
private struct PixelLyricsSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private nonisolated static let delays: [[Int]] = [
        [0, 1, 2],
        [7, -1, 3],
        [6, 5, 4]
    ]
    private nonisolated static let fadeTable: [Double] = [1.0, 0.7, 0.4, 0.18]

    var body: some View {
        let store = ThemeStore.shared
        let accent = Color(pixelHex: store.palette.accent)
        let isStatic = store.reduceMotion || systemReduceMotion

        Group {
            if isStatic {
                grid(accent: accent, tick: 0, isStatic: true)
            } else {
                TimelineView(.periodic(from: .now, by: 0.1125)) { timeline in
                    let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.1125)
                    grid(accent: accent, tick: tick, isStatic: false)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading"))
    }

    private func grid(accent: Color, tick: Int, isStatic: Bool) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        let delay = Self.delays[row][column]
                        Rectangle()
                            .fill(accent)
                            .frame(width: 10, height: 10)
                            .opacity(cellOpacity(delay: delay, tick: tick, isStatic: isStatic))
                    }
                }
            }
        }
    }

    private func cellOpacity(delay: Int, tick: Int, isStatic: Bool) -> Double {
        guard delay >= 0 else { return 0 }
        if isStatic { return 0.55 }
        let local = ((tick + delay) % 8 + 8) % 8
        return Self.fadeTable[min(local / 2, Self.fadeTable.count - 1)]
    }
}

// MARK: - Prototype 10 glyphs

/// 16x16 glyphs added by prototype 10 that are not part of the shared `PixelIcons` set.
private nonisolated enum PixelLyricsGlyphName: Sendable {
    case globe
    case caretDown
    case autoscrollOn
    case autoscrollOff
    case noteList
    case warningTriangle
    case warningOctagon

    static func rows(for name: PixelLyricsGlyphName) -> [String] {
        switch name {
        case .globe:
            return [
                "................",
                ".....xxxxxx.....",
                "...xxxx..xxxx...",
                "..xxxx....xxxx..",
                "..xx.x....x.xx..",
                ".xx..........xx.",
                ".xx..........xx.",
                ".xxxxxxxxxxxxxx.",
                ".xxxxxxxxxxxxxx.",
                ".xx..........xx.",
                ".xx..........xx.",
                "..xx.x....x.xx..",
                "..xxxx....xxxx..",
                "...xxxx..xxxx...",
                ".....xxxxxx.....",
                "................",
            ]
        case .caretDown:
            return [
                "................",
                "................",
                "................",
                "................",
                "................",
                "....xx....xx....",
                ".....xx..xx.....",
                "......xxxx......",
                ".......xx.......",
                "................",
                "................",
                "................",
                "................",
                "................",
                "................",
                "................",
            ]
        case .autoscrollOn:
            return [
                "................",
                ".....xxxxxx.....",
                "...xxxxxxxxxx...",
                "..xxxxx..xxxxx..",
                "..xxxx....xxxx..",
                ".xxxx......xxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxx......xxxx.",
                "..xxxx....xxxx..",
                "..xxxxx..xxxxx..",
                "...xxxxxxxxxx...",
                ".....xxxxxx.....",
                "................",
            ]
        case .autoscrollOff:
            return [
                "................",
                ".....xxxxxx.....",
                "...xxxx..xxxx...",
                "..xxx..xx..xxx..",
                "..xx..xxxx..xx..",
                ".xx..xxxxxx..xx.",
                ".xx....xx....xx.",
                ".x.....xx.....x.",
                ".x.....xx.....x.",
                ".xx....xx....xx.",
                ".xx..xxxxxx..xx.",
                "..xx..xxxx..xx..",
                "..xxx..xx..xxx..",
                "...xxxx..xxxx...",
                ".....xxxxxx.....",
                "................",
            ]
        case .noteList:
            return [
                "................",
                "................",
                "............xx..",
                ".xxxxxxxx...xx..",
                "............xx..",
                "............xx..",
                ".xxxxxxxx...xx..",
                "............xx..",
                "............xx..",
                ".xxxxxxxx...xx..",
                "............xx..",
                "..........xxxx..",
                "..........xxxx..",
                "..........xxx...",
                "................",
                "................",
            ]
        case .warningTriangle:
            return [
                "................",
                "................",
                ".......xx.......",
                "......xxxx......",
                "......xxxx......",
                ".....xx..xx.....",
                "....xxx..xxx....",
                "....xxx..xxx....",
                "...xxxx..xxxx...",
                "...xxxx..xxxx...",
                "..xxxxxxxxxxxx..",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                "................",
            ]
        case .warningOctagon:
            return [
                "................",
                ".....xxxxxx.....",
                "....xxxxxxxx....",
                "...xxxxxxxxxx...",
                "..xxxxxxxxxxxx..",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxx..xxxxxx.",
                ".xxxxxxxxxxxxxx.",
                "..xxxxx..xxxxx..",
                "...xxxx..xxxx...",
                "....xxxxxxxx....",
                ".....xxxxxx.....",
                "................",
            ]
        }
    }
}

private struct PixelLyricsGlyph: View {
    private let name: PixelLyricsGlyphName
    private let size: CGFloat
    private let color: Color

    init(_ name: PixelLyricsGlyphName, size: CGFloat = 32, color: Color) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let rows = PixelLyricsGlyphName.rows(for: name)
        Canvas { context, canvasSize in
            let cell = canvasSize.width / 16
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
                        x: CGFloat(start) * cell,
                        y: CGFloat(rowIndex) * cell,
                        width: CGFloat(column - start) * cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
