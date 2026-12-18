// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Extra menu glyphs

/// 16x16 grayscale glyphs added by prototype 12 that are not part of the shared `PixelIconName`
/// set (sort option icons, menu checkboxes and row icons).
nonisolated enum PixelMenuGlyphName: Sendable {
    case clock
    case calendar
    case textformat
    case chartBar
    case playCircle
    case tag
    case starHalf
    case checkboxOff
    case checkboxOn
    case share
    case link
    case listNumber
    case pencil
    case trash
    case plus
    case undo
    case starSlash
}

nonisolated enum PixelMenuGlyphs {
    // Rows are 16 columns wide; 'x' is a filled pixel, '.' is empty.
    static func rows(for name: PixelMenuGlyphName) -> [String] {
        switch name {
        case .clock:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx...x....xx..",
                "..x....x.....x..",
                ".xx....x.....xx.",
                ".xx....x.....xx.",
                ".xx....xxxx..xx.",
                ".xx..........xx.",
                "..x..........x..",
                "..xx........xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .calendar:
            return [
                "................",
                "..xx........xx..",
                "..xx........xx..",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                "xx............xx",
                "xx............xx",
                "xx..xx..xx..xx..",
                "xx..xx..xx..xx..",
                "xx............xx",
                "xx..xx..xx..xx..",
                "xx..xx..xx..xx..",
                "xx............xx",
                "xxxxxxxxxxxxxxxx",
                "................",
                "................",
            ]
        case .textformat:
            return [
                "................",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "......xxxx......",
                ".....xxxxxx.....",
                "................",
                "................",
            ]
        case .chartBar:
            return [
                "................",
                "................",
                "...........xx...",
                "...........xx...",
                "...........xx...",
                "......xx...xx...",
                "......xx...xx...",
                "......xx...xx...",
                ".xx...xx...xx...",
                ".xx...xx...xx...",
                ".xx...xx...xx...",
                ".xx...xx...xx...",
                ".xx...xx...xx...",
                ".xxxxxxxxxxxxx..",
                "................",
                "................",
            ]
        case .playCircle:
            return [
                "................",
                "......xxxx......",
                "....xxxxxxxx....",
                "...xx......xx...",
                "..xx........xx..",
                "..x....x.....x..",
                ".xx....xx....xx.",
                ".xx....xxx...xx.",
                ".xx....xxx...xx.",
                ".xx....xx....xx.",
                "..x....x.....x..",
                "..xx........xx..",
                "...xx......xx...",
                "....xxxxxxxx....",
                "......xxxx......",
                "................",
            ]
        case .tag:
            return [
                "................",
                "................",
                "..xxxxx.........",
                "..xxxxxx........",
                "..xx..xxx.......",
                "..xx...xxx......",
                "..xx....xxx.....",
                "..xx.....xxx....",
                "..xx......xx....",
                "..xxxxxxxxxx....",
                "...xxxxxxxx.....",
                "................",
                "................",
                "................",
                "................",
                "................",
            ]
        case .starHalf:
            return [
                "................",
                ".......xx.......",
                ".......xx.......",
                "......xx.x......",
                "......xx.x......",
                "xxxxxxxx..xxxxxx",
                ".xxxxxxx......x.",
                "..xxxxxx.....x..",
                "...xxxxx....x...",
                "..xxxxxxx....x..",
                "..xxxxx..x...x..",
                "..xxxx....x..x..",
                ".xxxx......xx.x.",
                ".xx..........xx.",
                "................",
                "................",
            ]
        case .checkboxOff:
            return [
                "................",
                "................",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
            ]
        case .checkboxOn:
            return [
                "................",
                "................",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "..xx........xx..",
                "..xx.......xxx..",
                "..xx......xxx...",
                "..xx.....xxx....",
                "..xx.xx.xxx.....",
                "..xx.xxxxx......",
                "..xx..xxx.......",
                "..xx...x........",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
            ]
        case .share:
            return [
                "................",
                ".......xx.......",
                "......xxxx......",
                ".....xxxxxx.....",
                "....xx.xx.xx....",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "..xxxxxxxxxxxx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xx........xx..",
                "..xxxxxxxxxxxx..",
                "................",
                "................",
            ]
        case .link:
            return [
                "................",
                "................",
                "........xxxxx...",
                ".......xx...xx..",
                "......xx.....xx.",
                ".....xx...xxxx..",
                "....xx...xx.....",
                "...xxxx...xx....",
                "..xx..xxxxx.....",
                ".xx.....xx......",
                "..xx...xx.......",
                "...xxxxx........",
                "................",
                "................",
                "................",
                "................",
            ]
        case .listNumber:
            return [
                "................",
                ".xx...xxxxxxxx..",
                "..x.....xxxxxx..",
                ".xx...xxxxxxxx..",
                "................",
                "................",
                "xx....xxxxxxxx..",
                ".x......xxxxxx..",
                "xx....xxxxxxxx..",
                "................",
                "................",
                ".xx...xxxxxxxx..",
                "..x.....xxxxxx..",
                ".xx...xxxxxxxx..",
                "................",
                "................",
            ]
        case .pencil:
            return [
                "................",
                "............xx..",
                "...........xxxx.",
                "..........xxxxx.",
                ".........xxxxx..",
                "........xxxxx...",
                ".......xxxxx....",
                "......xxxxx.....",
                ".....xxxxx......",
                "....xxxxx.......",
                "...xxxxx........",
                "..xxxxx.........",
                ".xxxxx..........",
                ".xxxx...........",
                "..xx............",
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
        case .undo:
            return [
                "................",
                "................",
                "....xx..........",
                "...xx...........",
                "..xx............",
                ".xxxxxxxxxx.....",
                "..xx......xx....",
                "...xx......xx...",
                "....xx.....xx...",
                "...........xx...",
                "..........xx....",
                ".........xx.....",
                ".......xxx......",
                "......xx........",
                "................",
                "................",
            ]
        case .starSlash:
            return [
                "................",
                ".......xx.......",
                ".......xx....xx.",
                "......xxxx..xx..",
                "......xxxx.xx...",
                "xxxxxxxxx.xx.xxx",
                ".xxxxxxx.xx.xxx.",
                "..xxxxx.xx.xxx..",
                "...xxx.xx.xxx...",
                "..xxx.xx.xxxxx..",
                "..xx.xx..xxxxx..",
                "..x.xx....xxxx..",
                ".x.xx......xxxx.",
                ".xxx.........xx.",
                "................",
                "................",
            ]
        }
    }
}

/// Draws a prototype-12 menu glyph from its 16x16 grid, like `PixelIcon`.
struct PixelMenuGlyph: View {
    private let name: PixelMenuGlyphName
    private let size: CGFloat
    private let color: Color?

    init(_ name: PixelMenuGlyphName, size: CGFloat = 20, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelMenuGlyphs.rows(for: name)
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

/// Icon slot of a pixel menu row: either a shared `PixelIconName` or a prototype-12 glyph.
enum PixelMenuIcon {
    case pixel(PixelIconName)
    case glyph(PixelMenuGlyphName)
}

extension PixelMenuIcon {
    /// Maps the SF Symbol names used by menus and pickers to their pixel counterpart.
    static func forSystemImage(_ systemImage: String) -> PixelMenuIcon? {
        switch systemImage {
        case "clock": return .glyph(.clock)
        case "calendar": return .glyph(.calendar)
        case "textformat": return .glyph(.textformat)
        case "music.mic": return .pixel(.mic)
        case "chart.bar": return .glyph(.chartBar)
        case "play.circle": return .glyph(.playCircle)
        case "tag": return .glyph(.tag)
        case "star": return .pixel(.star)
        case "star.leadinghalf.filled": return .glyph(.starHalf)
        case "star.slash": return .glyph(.starSlash)
        case "square.stack": return .pixel(.album)
        case "square.stack.3d.up": return .pixel(.album)
        case "list.number": return .glyph(.listNumber)
        case "list.bullet": return .pixel(.playlist)
        case "play.fill": return .pixel(.play)
        case "shuffle": return .pixel(.shuffle)
        case "shuffle.circle": return .pixel(.shuffle)
        case "sparkles": return .pixel(.sparkles)
        case "pin": return .pixel(.pin)
        case "pin.slash": return .pixel(.pin)
        case "plus": return .glyph(.plus)
        case "gear": return .pixel(.gear)
        case "paintpalette": return .pixel(.palette)
        case "arrow.uturn.backward": return .glyph(.undo)
        case "music.note.list": return .pixel(.playlist)
        case "music.note": return .pixel(.note)
        case "trash": return .glyph(.trash)
        case "pencil": return .glyph(.pencil)
        case "square.and.arrow.up": return .glyph(.share)
        case "link": return .glyph(.link)
        case "minus.circle": return .pixel(.minusCircle)
        case "arrow.down.circle": return .pixel(.download)
        case "text.line.first.and.arrowtriangle.forward": return .pixel(.playNext)
        case "text.append": return .pixel(.queue)
        case "arrow.up.arrow.down": return .pixel(.sort)
        case "waveform": return .pixel(.speaker)
        case "more": return .pixel(.more)
        default: return nil
        }
    }
}

private struct PixelMenuIconView: View {
    let icon: PixelMenuIcon
    let size: CGFloat
    let color: Color

    var body: some View {
        switch icon {
        case .pixel(let name):
            PixelIcon(name, size: size, color: color)
        case .glyph(let name):
            PixelMenuGlyph(name, size: size, color: color)
        }
    }
}

// MARK: - Menu rows

/// Pressed-row highlight shared by dropdown rows and action sheet buttons (prototype `:hover`
/// background `bg2`).
private struct PixelMenuPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let pressed = Color(pixelHex: ThemeStore.shared.palette.bg2)
        configuration.label
            .background(configuration.isPressed ? pressed : Color.clear)
            .contentShape(Rectangle())
    }
}

/// One row of a pixel dropdown menu (prototype `.menu-item`): optional leading pixel icon,
/// pixel body label, optional trailing checkmark, optional destructive/danger colouring and
/// disabled state. Height 40 pt, full width, `bg2` while pressed.
struct PixelMenuRow: View {
    private let title: Text
    private let icon: PixelMenuIcon?
    private let iconSize: CGFloat
    private let isSelected: Bool
    private let showsCheckmark: Bool
    private let isDestructive: Bool
    private let isEnabled: Bool
    private let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        icon: PixelMenuIcon? = nil,
        iconSize: CGFloat = 20,
        isSelected: Bool = false,
        showsCheckmark: Bool = false,
        isDestructive: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.icon = icon
        self.iconSize = iconSize
        self.isSelected = isSelected
        self.showsCheckmark = showsCheckmark
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
        self.action = action
    }

    init(
        verbatim title: String,
        icon: PixelMenuIcon? = nil,
        iconSize: CGFloat = 20,
        isSelected: Bool = false,
        showsCheckmark: Bool = false,
        isDestructive: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = Text(verbatim: title)
        self.icon = icon
        self.iconSize = iconSize
        self.isSelected = isSelected
        self.showsCheckmark = showsCheckmark
        self.isDestructive = isDestructive
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let line = Color(pixelHex: palette.line)

        let labelColor = !isEnabled ? line : (isDestructive ? accent2 : (isSelected ? accent : text))
        let iconColor = !isEnabled ? line : (isDestructive ? accent2 : accent)
        let checkColor = !isEnabled ? line : (isDestructive ? accent2 : accent)

        Button(action: action) {
            HStack(spacing: 10) {
                if let icon {
                    PixelMenuIconView(icon: icon, size: iconSize, color: iconColor)
                }
                title
                    .pixelFont(.body)
                    .foregroundStyle(labelColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                if showsCheckmark && isSelected {
                    PixelIcon(.check, size: 16, color: checkColor)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PixelMenuPressStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Menu row that launches the system share sheet (`ShareLink`), styled like `PixelMenuRow`.
/// The share sheet itself stays system (prototype 12 notes); only the row is pixel.
struct PixelMenuShareRow: View {
    let title: LocalizedStringKey
    let item: String
    var icon: PixelMenuIcon? = nil
    var iconSize: CGFloat = 20
    var onActivate: (() -> Void)? = nil

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)

        ShareLink(item: item) {
            HStack(spacing: 10) {
                if let icon {
                    PixelMenuIconView(icon: icon, size: iconSize, color: accent)
                }
                Text(title)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(PixelMenuPressStyle())
        .accessibilityLabel(Text(title))
        .simultaneousGesture(TapGesture().onEnded {
            onActivate?()
        })
    }
}

/// Section heading inside a dropdown menu (prototype `.menu-head`): dim caption, 12/8/5 padding.
struct PixelMenuHeader: View {
    private let title: Text

    init(_ title: LocalizedStringKey) {
        self.title = Text(title)
    }

    init(verbatim title: String) {
        self.title = Text(verbatim: title)
    }

    var body: some View {
        title
            .pixelFont(.caption)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Checkered, bracketed dropdown panel (prototype `.menu.pbox.brackets`): min-width 224 by
/// default (238 for sort menus), 2-pt vertical padding, rows separated by callers with `PixelDivider`.
struct PixelMenuPanel<Content: View>: View {
    private let minWidth: CGFloat
    private let content: Content

    init(minWidth: CGFloat = 224, @ViewBuilder content: () -> Content) {
        self.minWidth = minWidth
        self.content = content()
    }

    var body: some View {
        PixelPanel(padding: 0) {
            VStack(spacing: 0) {
                content
            }
            .padding(.vertical, 2)
            .frame(minWidth: minWidth, alignment: .leading)
        }
        .pixelBrackets()
        .fixedSize(horizontal: true, vertical: true)
    }
}

// MARK: - Dropdown placement

/// Horizontal edge a dropdown aligns to.
nonisolated enum PixelMenuHorizontalEdge: Sendable {
    case leading
    case trailing
}

/// Where a pixel dropdown menu is anchored.
enum PixelMenuAnchor {
    /// Top-right edge of the window content, under the navigation toolbar (trailing inset 16, top 0).
    case windowTopTrailing(trailing: CGFloat = 16, top: CGFloat = 0)
    /// Top-left edge of the window content.
    case windowTopLeading(leading: CGFloat = 16, top: CGFloat = 0)
    /// Right-aligned to the window edge, just below a toolbar button whose frame was captured in
    /// global coordinates (used by the navigation-toolbar dropdowns so the menu sits under the bar).
    case windowTrailingBelow(CGRect, trailing: CGFloat = 16, gap: CGFloat = 4)
    /// Left-aligned to a toolbar button frame, just below it.
    case windowLeadingBelow(CGRect, leading: CGFloat = 16, gap: CGFloat = 4)
    /// Below the view the modifier is attached to (self-contained buttons and rows).
    case host(edge: PixelMenuHorizontalEdge = .trailing)
    /// Below a button whose frame was captured in global coordinates.
    case frame(CGRect, edge: PixelMenuHorizontalEdge = .trailing)
}

#if os(iOS)
@MainActor
private func pixelMenuWindowSize() -> CGSize? {
    let windows = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
    if let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first {
        return window.bounds.size
    }
    return nil
}
#endif

private struct PixelMenuModifier<MenuContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let anchor: PixelMenuAnchor
    let content: () -> MenuContent

    #if os(iOS)
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var panelSize: CGSize = .zero
    #endif

    @ViewBuilder
    func body(content base: Content) -> some View {
        #if os(iOS)
        let reduceMotion = ThemeStore.shared.reduceMotion || systemReduceMotion
        let animation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.14)
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .offset(y: -6))

        base
            .overlay {
                if isPresented {
                    GeometryReader { proxy in
                        let hostFrame = proxy.frame(in: .global)
                        let windowSize = pixelMenuWindowSize() ?? hostFrame.size
                        let point = placement(hostFrame: hostFrame, windowSize: windowSize, panelSize: panelSize)
                        ZStack(alignment: .topLeading) {
                            Color.clear
                                .frame(width: windowSize.width, height: windowSize.height)
                                .contentShape(Rectangle())
                                .onTapGesture { isPresented = false }
                                .offset(x: -hostFrame.minX, y: -hostFrame.minY)
                                .accessibilityHidden(true)

                            content()
                                .onGeometryChange(for: CGSize.self) { contentProxy in
                                    contentProxy.size
                                } action: { size in
                                    panelSize = size
                                }
                                .opacity(panelSize == .zero ? 0 : 1)
                                .offset(x: point.x, y: point.y)
                        }
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                    }
                    .transition(transition)
                }
            }
            .animation(animation, value: isPresented)
            .zIndex(isPresented ? 1000 : 0)
        #else
        base
        #endif
    }

    #if os(iOS)
    /// Returns the top-leading offset of the menu panel in the overlay's local coordinate space.
    private func placement(hostFrame: CGRect, windowSize: CGSize, panelSize: CGSize) -> CGPoint {
        let gap: CGFloat = 4
        let margin: CGFloat = 8
        let width = panelSize.width
        let height = panelSize.height

        var globalX: CGFloat = 0
        var globalY: CGFloat = 0
        var aboveY: CGFloat? = nil

        switch anchor {
        case .windowTopTrailing(let trailing, let top):
            globalX = windowSize.width - trailing - width
            globalY = hostFrame.minY + top
        case .windowTopLeading(let leading, let top):
            globalX = hostFrame.minX + leading
            globalY = hostFrame.minY + top
        case .windowTrailingBelow(let rect, let trailing, let gap):
            globalX = windowSize.width - trailing - width
            globalY = rect.maxY + gap
            aboveY = rect.minY - gap - height
        case .windowLeadingBelow(let rect, let leading, let gap):
            globalX = rect.minX + leading
            globalY = rect.maxY + gap
            aboveY = rect.minY - gap - height
        case .host(let edge):
            globalX = edge == .trailing ? hostFrame.maxX - width : hostFrame.minX
            globalY = hostFrame.maxY + gap
            aboveY = hostFrame.minY - gap - height
        case .frame(let rect, let edge):
            globalX = edge == .trailing ? rect.maxX - width : rect.minX
            globalY = rect.maxY + gap
            aboveY = rect.minY - gap - height
        }

        if width > 0 {
            let maxX = max(margin, windowSize.width - width - margin)
            globalX = min(max(globalX, margin), maxX)
        }
        if height > 0 {
            let maxY = max(margin, windowSize.height - height - margin)
            if globalY > maxY, let aboveY {
                globalY = max(margin, aboveY)
            }
            globalY = min(max(globalY, margin), maxY)
        }

        return CGPoint(x: globalX - hostFrame.minX, y: globalY - hostFrame.minY)
    }
    #endif
}

// MARK: - Action sheet

/// One button of the pixel bottom action sheet (prototype `.action-btn`). The sheet appends the
/// Cancel row automatically.
struct PixelMenuAction {
    enum Role: Sendable {
        case normal
        case destructive
    }

    let title: LocalizedStringKey
    let role: Role
    let isEnabled: Bool
    let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        role: Role = .normal,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.role = role
        self.isEnabled = isEnabled
        self.action = action
    }
}

private struct PixelMenuActionSheetModifier: ViewModifier {
    let title: LocalizedStringKey
    @Binding var isPresented: Bool
    let message: LocalizedStringKey?
    let actions: [PixelMenuAction]
    let cancelTitle: LocalizedStringKey

    #if os(iOS)
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    #endif

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        let reduceMotion = ThemeStore.shared.reduceMotion || systemReduceMotion
        let animation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.18)
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .offset(y: 26))

        content
            .overlay {
                if isPresented {
                    PixelMenuActionSheetLayer(
                        title: title,
                        message: message,
                        actions: actions,
                        cancelTitle: cancelTitle,
                        onDismiss: { isPresented = false }
                    )
                    .transition(transition)
                }
            }
            .animation(animation, value: isPresented)
            .tracksPixelOverlay(isPresented: isPresented)
        #else
        content
            .confirmationDialog(title, isPresented: $isPresented, titleVisibility: .visible) {
                ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                    Button(action.title, role: action.role == .destructive ? ButtonRole.destructive : nil) {
                        action.action()
                    }
                    .disabled(!action.isEnabled)
                }
                Button(cancelTitle, role: .cancel) {}
            } message: {
                if let message {
                    Text(message)
                }
            }
        #endif
    }
}

#if os(iOS)
/// The iOS action sheet overlay: dimmed backdrop plus the bracketed card sliding from the bottom.
private struct PixelMenuActionSheetLayer: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey?
    let actions: [PixelMenuAction]
    let cancelTitle: LocalizedStringKey
    let onDismiss: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette

        ZStack {
            Color(pixelHex: palette.bg)
                .opacity(0.85)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                card
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
    }

    private var card: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let line = Color(pixelHex: palette.line)

        return PixelPanel(padding: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text(title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let message {
                        Text(message)
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 5)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity)

                ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                    PixelDivider()
                    actionButton(
                        action.title,
                        color: action.role == .destructive ? accent2 : accent,
                        isEnabled: action.isEnabled,
                        line: line
                    ) {
                        action.action()
                        onDismiss()
                    }
                }

                PixelDivider()
                actionButton(cancelTitle, color: text, isEnabled: true, line: line) {
                    onDismiss()
                }
            }
        }
        .pixelBrackets()
    }

    private func actionButton(
        _ label: LocalizedStringKey,
        color: Color,
        isEnabled: Bool,
        line: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .pixelFont(.body)
                .foregroundStyle(isEnabled ? color : line)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
        }
        .buttonStyle(PixelMenuPressStyle())
        .disabled(!isEnabled)
    }
}
#endif

// MARK: - View modifiers

extension View {
    /// Presents a pixel dropdown menu panel over this view (prototype 12 `.menu.pbox.brackets`).
    /// On iOS the panel floats above the whole window with an outside-tap catcher; reduce motion
    /// replaces the short slide/fade with a plain fade (or no animation). On macOS the modifier
    /// is a no-op: macOS keeps its system menus.
    func pixelMenu<MenuContent: View>(
        isPresented: Binding<Bool>,
        anchor: PixelMenuAnchor = .windowTopTrailing(),
        @ViewBuilder content: @escaping () -> MenuContent
    ) -> some View {
        modifier(PixelMenuModifier(
            isPresented: isPresented,
            anchor: anchor,
            content: content
        ))
    }

    /// Presents the pixel bottom action sheet (prototype 12 `.dialog-layer.action`): title,
    /// optional message, full-width action buttons (destructive in accent2) and a Cancel row.
    /// iOS uses the pixel overlay; macOS falls back to the system confirmation dialog.
    func pixelMenuActionSheet(
        _ title: LocalizedStringKey,
        isPresented: Binding<Bool>,
        message: LocalizedStringKey? = nil,
        actions: [PixelMenuAction],
        cancelTitle: LocalizedStringKey = "Cancel"
    ) -> some View {
        modifier(PixelMenuActionSheetModifier(
            title: title,
            isPresented: isPresented,
            message: message,
            actions: actions,
            cancelTitle: cancelTitle
        ))
    }
}
