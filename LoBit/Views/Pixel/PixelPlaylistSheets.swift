// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

// MARK: - Extra glyphs (prototype 08)

/// Glyphs used by the playlist sheets that are not part of the generated `PixelIconName` set
/// (they come from the approved prototype 08). Grids are 16x16, "x" = filled pixel.
nonisolated enum PixelPlaylistSheetsGlyphKind: Sendable {
    case nosign
    case photo
    case camera
    case plus
    case plusCircle
    case trash
}

nonisolated enum PixelPlaylistSheetsGlyphs {
    static func rows(for kind: PixelPlaylistSheetsGlyphKind) -> [String] {
        switch kind {
        case .nosign:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xxx..",
                "..xx.......xxx..",
                "..x.......xx.x..",
                ".xx......xx..xx.",
                ".xx.....xx...xx.",
                ".xx....xx....xx.",
                ".xx...xx.....xx.",
                "..x..xx......x..",
                "..xxxx......xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .photo:
            return [
                "................",
                "................",
                "..xxxxxxxxxxxx..",
                "..x..........x..",
                "..x...xx.....x..",
                "..x..xxxx....x..",
                "..x...xx.....x..",
                "..x..........x..",
                "..x....x.....x..",
                "..x...xxx...xx..",
                "..x..xxxxx.xxx..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
                "................",
                "................",
            ]
        case .camera:
            return [
                "................",
                "................",
                "......xxxx......",
                ".....xxxxxx.....",
                "..xxxxxxxxxxxx..",
                "..x..........x..",
                "..x...xxxx...x..",
                "..x..xxxxxx..x..",
                "..x..xxxxxx..x..",
                "..x...xxxx...x..",
                "..x..........x..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
                "................",
                "................",
            ]
        case .plus:
            return [
                "................",
                "................",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "................",
                "................",
            ]
        case .plusCircle:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx...xx...xx..",
                "..x....xx....x..",
                ".xx....xx....xx.",
                ".xx.xxxxxxxx.xx.",
                ".xx.xxxxxxxx.xx.",
                ".xx....xx....xx.",
                "..x....xx....x..",
                "..xx...xx...xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .trash:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "..xxxxxxxxxxxx..",
                "...x........x...",
                "...x........x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x..x..x..x...",
                "...x........x...",
                "....xxxxxxxx....",
                "................",
                "................",
            ]
        }
    }
}

/// Pixel glyph for icons missing from `PixelIconName`, using the prototype 08 16x16 grids.
struct PixelPlaylistSheetsGlyph: View {
    private let kind: PixelPlaylistSheetsGlyphKind
    private let size: CGFloat
    private let color: Color?

    init(_ kind: PixelPlaylistSheetsGlyphKind, size: CGFloat = 32, color: Color? = nil) {
        self.kind = kind
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelPlaylistSheetsGlyphs.rows(for: kind)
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
                    context.fill(Path(rect), with: .color(fill))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Sheet chrome

/// 48x4 line-coloured grab bar at the top of a pixel sheet (prototype `.grab`).
struct PixelPlaylistSheetsGrabHandle: View {
    var body: some View {
        Rectangle()
            .fill(Color(pixelHex: ThemeStore.shared.palette.line))
            .frame(width: 48, height: 4)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }
}

/// Sheet navigation row (prototype `.sheet-nav`): fixed 88-pt leading/trailing slots around a
/// centered pixel title, 46 pt high.
struct PixelPlaylistSheetsSheetNavBar<Leading: View, Trailing: View>: View {
    let title: LocalizedStringKey
    let leading: Leading
    let trailing: Trailing

    init(
        _ title: LocalizedStringKey,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        HStack(spacing: 0) {
            leading
                .frame(width: 88, alignment: .leading)
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(Color(pixelHex: palette.text))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .center)
            trailing
                .frame(width: 88, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
    }
}

/// 32-pt clipped-corner square toolbar button (prototype `.circle-tb`): `bg2` background,
/// filled `accent` when active/save-enabled, `line` when disabled.
struct PixelPlaylistSheetsCircleButton<Content: View>: View {
    let isFilled: Bool
    let isEnabled: Bool
    let action: () -> Void
    let content: (Color) -> Content

    init(
        isFilled: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void,
        @ViewBuilder content: @escaping (Color) -> Content
    ) {
        self.isFilled = isFilled
        self.isEnabled = isEnabled
        self.action = action
        self.content = content
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let background = Color(pixelHex: (isEnabled && isFilled) ? palette.accent : palette.bg2)
        let foreground = Color(pixelHex: !isEnabled ? palette.line : (isFilled ? palette.bg : palette.text))

        Button(action: action) {
            content(foreground)
                .frame(width: 32, height: 32)
                .background {
                    PixelClippedRectangle(cut: 4)
                        .fill(background)
                }
                .clipShape(PixelClippedRectangle(cut: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// Text-only sheet nav action (prototype `.text-btn`): body pixel font, `accent` normally,
/// `accent2` when destructive, `line` when disabled.
struct PixelPlaylistSheetsTextButton: View {
    let title: LocalizedStringKey
    let isDanger: Bool
    let isEnabled: Bool
    let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        isDanger: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isDanger = isDanger
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let color = Color(pixelHex: !isEnabled ? palette.line : (isDanger ? palette.accent2 : palette.accent))

        Button(action: action) {
            Text(title)
                .pixelFont(.body)
                .foregroundStyle(color)
                .lineLimit(1)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

// MARK: - Editable fields

/// 2-pt dashed rule used under the editable title/description fields (prototype `.edit-field`).
struct PixelPlaylistSheetsDashedRule: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            while x < size.width {
                let width = min(6, size.width - x)
                context.fill(
                    Path(CGRect(x: x, y: 0, width: width, height: size.height)),
                    with: .color(color)
                )
                x += 10
            }
        }
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Pixel style for the centered title/description fields (prototype `.edit-field` / `.edit-title` / `.edit-desc`).
private struct PixelPlaylistSheetsFieldModifier: ViewModifier {
    let isTitle: Bool
    let isFocused: Bool

    func body(content: Content) -> some View {
        let palette = ThemeStore.shared.palette
        content
            .pixelFont(isTitle ? PixelTextRole.body : PixelTextRole.label)
            .foregroundStyle(Color(pixelHex: palette.text))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) {
                PixelPlaylistSheetsDashedRule(
                    color: Color(pixelHex: isFocused ? palette.accent2 : palette.line)
                )
            }
    }
}

extension View {
    /// Applies the pixel editable-field look: centered pixel text with a dashed bottom rule
    /// (accent2 while focused). New helper, prefixed to avoid clashes with other screens.
    func pixelPlaylistSheetsField(isTitle: Bool, isFocused: Bool) -> some View {
        modifier(PixelPlaylistSheetsFieldModifier(isTitle: isTitle, isFocused: isFocused))
    }
}

// MARK: - Cover carousel

nonisolated enum PixelPlaylistSheetsCoverOption: Hashable, Sendable {
    case leading
    case photo
    case gradient(PlaylistGradientShape)
}

/// Pixel counterpart of `PlaylistCoverCarousel` (prototype `.carousel` / `.c-card` / `.dot-row`):
/// wide snapping square cards inside a checkered `PixelPanel`, live title drawn over the six
/// neutral gradient forms, square dots and camera shortcut. Same options, selection callbacks
/// and swipe-settle behaviour as the shared carousel.
struct PixelPlaylistSheetsCoverCarousel: View {
    let title: String
    let selectedGradient: PlaylistGradientShape?
    let isPhotoSelected: Bool
    var photoPreview: PlatformImage? = nil
    var showsPhotoOption: Bool = true
    var leadingLabel: LocalizedStringKey = "None"
    var leadingCoverArtId: String? = nil
    let onSelectLeading: () -> Void
    var onSelectPhoto: () -> Void = {}
    var onRequestPhotoPicker: () -> Void = {}
    let onSelectGradient: (PlaylistGradientShape) -> Void

    @State private var scrolledOption: PixelPlaylistSheetsCoverOption?

    private var options: [PixelPlaylistSheetsCoverOption] {
        var opts: [PixelPlaylistSheetsCoverOption] = [.leading]
        if showsPhotoOption { opts.append(.photo) }
        opts += PlaylistGradientShape.allCases.map { .gradient($0) }
        return opts
    }

    private var selectedOption: PixelPlaylistSheetsCoverOption {
        if let selectedGradient { return .gradient(selectedGradient) }
        if isPhotoSelected { return .photo }
        return .leading
    }

    /// Card width as a fraction of the carousel width — the rest is the peek of the neighbouring cards.
    private let cardFraction: CGFloat = 0.74

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let cardSize = geo.size.width * cardFraction
                let sidePeek = max(0, (geo.size.width - cardSize) / 2)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(options, id: \.self) { option in
                            Button {
                                handleTap(option)
                            } label: {
                                card(option, side: cardSize)
                            }
                            .buttonStyle(.plain)
                            .frame(width: cardSize, height: cardSize)
                            .id(option)
                            .accessibilityLabel(accessibilityText(for: option))
                            .accessibilityAddTraits(option == selectedOption ? .isSelected : [])
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, sidePeek, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $scrolledOption)
            }
            // Container height == card height (square) so the geometry resolves: width × cardFraction·width.
            .aspectRatio(1 / cardFraction, contentMode: .fit)

            dotRow
        }
        .pixelReadableWidth(PixelReadableWidth.heroCoverMaximum / cardFraction)
        .onAppear { scrolledOption = selectedOption }
        .onChange(of: scrolledOption) { _, option in
            // Only act when the user actually settled on a DIFFERENT option than what's selected — so the
            // initial onAppear set (and a re-settle on the current card) never re-fires (notably never
            // re-opens the photo picker).
            guard let option, option != selectedOption else { return }
            commitSelection(option)
        }
    }

    // MARK: - Card

    private func card(_ option: PixelPlaylistSheetsCoverOption, side: CGFloat) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return PixelPanel(padding: 0) {
            Group {
                switch option {
                case .leading:
                    if let leadingCoverArtId {
                        PixelCoverArt(coverArtId: leadingCoverArtId)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        PixelPlaylistSheetsGlyph(.nosign, size: 48, color: dim)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                case .photo:
                    if let photoPreview {
                        platformImage(photoPreview)
                            .resizable()
                            .scaledToFill()
                            .frame(width: side, height: side)
                            .clipped()
                    } else {
                        PixelClippedRectangle(cut: 8)
                            .fill(Color(pixelHex: palette.accent))
                            .frame(width: 64, height: 64)
                            .overlay {
                                PixelPlaylistSheetsGlyph(.photo, size: 32, color: Color(pixelHex: palette.bg))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                case .gradient(let shape):
                    PlaylistGradientView(spec: .neutral(shape: shape))
                        .overlay(alignment: .topLeading) {
                            gradientTitle
                                .padding(side * 0.08)
                        }
                }
            }
            .frame(width: side, height: side)
            .clipped()
        }
    }

    /// Live title rendered over the gradient cards (prototype `.grad-title`): white pixel font,
    /// top-leading, up to 3 lines, muted placeholder when the title is empty.
    private var gradientTitle: some View {
        let isEmpty = title.isEmpty
        return Text(isEmpty ? String(localized: "Playlist Title") : title)
            .pixelFont(.body)
            .foregroundStyle(Color.white.opacity(isEmpty ? 0.6 : 1))
            .multilineTextAlignment(.leading)
            .lineLimit(3)
            .truncationMode(.tail)
            .shadow(color: Color.black.opacity(0.6), radius: 0, x: 1, y: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Tap centers the card; tapping the photo card ALSO opens the picker (the only path that opens the modal).
    private func handleTap(_ option: PixelPlaylistSheetsCoverOption) {
        withAnimation(.snappy) { scrolledOption = option }
        if case .photo = option { onRequestPhotoPicker() }
    }

    private func accessibilityText(for option: PixelPlaylistSheetsCoverOption) -> Text {
        switch option {
        case .leading:
            return Text(leadingLabel)
        case .photo:
            return Text("Photo")
        case .gradient(let shape):
            return Text(LocalizedStringKey(shape.displayName))
        }
    }

    // MARK: - Dots + camera

    private var dotRow: some View {
        let palette = ThemeStore.shared.palette
        return ZStack {
            HStack(spacing: 7) {
                ForEach(options, id: \.self) { option in
                    Rectangle()
                        .fill(Color(pixelHex: option == selectedOption ? palette.text : palette.line))
                        .frame(width: 7, height: 7)
                }
            }
            HStack(spacing: 0) {
                Button(action: onRequestPhotoPicker) {
                    PixelPlaylistSheetsGlyph(.camera, size: 20, color: Color(pixelHex: palette.dim))
                        .frame(width: 30, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose photo")
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
        }
        .frame(height: 26)
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    // MARK: - Selection

    private func commitSelection(_ option: PixelPlaylistSheetsCoverOption) {
        switch option {
        case .leading: onSelectLeading()
        case .photo: onSelectPhoto()
        case .gradient(let shape): onSelectGradient(shape)
        }
    }

    private func platformImage(_ image: PlatformImage) -> Image {
        #if canImport(UIKit)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }
}
