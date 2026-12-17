// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
// Placeholder parameter types so the component still compiles on macOS, where the pixel settings
// UI is not used but the theme sources are part of the same target.
nonisolated struct PixelTextFieldMacKeyboardType: Sendable {
    static let `default` = PixelTextFieldMacKeyboardType()
}
nonisolated struct PixelTextFieldMacContentType: Sendable {}
nonisolated struct PixelTextFieldMacAutocapitalization: Sendable {
    static let never = PixelTextFieldMacAutocapitalization()
}
#endif

/// Pixel-art text field (prototype 11 `.field-block` / `.field`): optional uppercase dim label, a
/// checkered-free `bg` box with a 2-pt clipped border (`line` normally, `accent` while focused,
/// `accent2` when an error is shown), pixel-font text with an accent2 caret, a dim placeholder,
/// optional secure entry with a show/hide eye button, and accent2 error/warning lines below.
///
/// Generic over an optional trailing `accessory` view (e.g. copy / remove buttons in the custom
/// headers editor). Without an accessory, use the convenience initializer where `Accessory == EmptyView`.
///
/// Platform note: `keyboardType` and `textContentType` accept the UIKit types on iOS; on macOS the
/// component still compiles with placeholder types (the pixel settings UI is iOS-only).
struct PixelTextField<Accessory: View>: View {
    #if canImport(UIKit)
    typealias KeyboardType = UIKeyboardType
    typealias ContentType = UITextContentType
    typealias Autocapitalization = TextInputAutocapitalization
    #else
    typealias KeyboardType = PixelTextFieldMacKeyboardType
    typealias ContentType = PixelTextFieldMacContentType
    typealias Autocapitalization = PixelTextFieldMacAutocapitalization
    #endif

    private let title: LocalizedStringKey?
    @Binding private var text: String
    private let placeholder: LocalizedStringKey?
    private let error: LocalizedStringKey?
    private let warning: LocalizedStringKey?
    private let isSecure: Bool
    private let showsSecureToggle: Bool
    private let showSecureLabel: LocalizedStringKey
    private let hideSecureLabel: LocalizedStringKey
    private let keyboardType: KeyboardType
    private let textContentType: ContentType?
    private let autocapitalization: Autocapitalization
    private let blockPadding: EdgeInsets
    private let accessory: Accessory

    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    /// Creates a pixel text field.
    ///
    /// - Parameters:
    ///   - title: Optional field label shown above the box in uppercase dim caption text.
    ///   - text: Bound text value.
    ///   - placeholder: Placeholder shown in dim text while empty.
    ///   - error: Optional validation error shown below the box in `accent2` with a warning glyph;
    ///     it also switches the border to `accent2`.
    ///   - warning: Optional secondary accent2 message shown below the box (e.g. unencrypted HTTP
    ///     warning); unlike `error` it does not change the border.
    ///   - isSecure: Uses a secure field; with `showsSecureToggle` adds the eye button.
    ///   - showsSecureToggle: Shows the show/hide eye button for secure fields.
    ///   - showSecureLabel: Accessibility label for the eye button while the text is hidden.
    ///   - hideSecureLabel: Accessibility label for the eye button while the text is revealed.
    ///   - keyboardType: iOS keyboard type (passthrough to `.keyboardType`).
    ///   - textContentType: iOS content type (passthrough to `.textContentType`).
    ///   - autocapitalization: Autocapitalization behaviour (defaults to `.never`).
    ///   - blockPadding: Outer padding of the whole field block (prototype `.field-block`).
    ///   - accessory: Optional trailing controls placed inside the field box after the eye button.
    init(
        _ title: LocalizedStringKey? = nil,
        text: Binding<String>,
        placeholder: LocalizedStringKey? = nil,
        error: LocalizedStringKey? = nil,
        warning: LocalizedStringKey? = nil,
        isSecure: Bool = false,
        showsSecureToggle: Bool = true,
        showSecureLabel: LocalizedStringKey = "Show password",
        hideSecureLabel: LocalizedStringKey = "Hide password",
        keyboardType: KeyboardType = .default,
        textContentType: ContentType? = nil,
        autocapitalization: Autocapitalization = .never,
        blockPadding: EdgeInsets = EdgeInsets(top: 8, leading: 12, bottom: 10, trailing: 12),
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self._text = text
        self.placeholder = placeholder
        self.error = error
        self.warning = warning
        self.isSecure = isSecure
        self.showsSecureToggle = showsSecureToggle
        self.showSecureLabel = showSecureLabel
        self.hideSecureLabel = hideSecureLabel
        self.keyboardType = keyboardType
        self.textContentType = textContentType
        self.autocapitalization = autocapitalization
        self.blockPadding = blockPadding
        self.accessory = accessory()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .textCase(.uppercase)
                    .tracking(0.4)
                    .lineLimit(1)
                    .padding(.bottom, 4)
            }

            fieldBox

            if let error {
                PixelFormErrorText(error)
                    .padding(.top, 6)
            }
            if let warning {
                PixelFormErrorText(warning)
                    .padding(.top, 6)
            }
        }
        .padding(blockPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fieldBox: some View {
        let palette = ThemeStore.shared.palette
        let bg = Color(pixelHex: palette.bg)
        let textColor = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let line = Color(pixelHex: palette.line)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let borderColor = error != nil ? accent2 : (isFocused ? accent : line)

        return HStack(spacing: 4) {
            inputView
                .pixelFont(.body)
                .foregroundStyle(textColor)
                .tint(accent2)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)

            if isSecure && showsSecureToggle {
                Button {
                    isRevealed.toggle()
                } label: {
                    PixelFormGlyph(isRevealed ? .eyeOff : .eye, size: 16, color: isFocused ? accent : dim)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(isRevealed ? hideSecureLabel : showSecureLabel))
            }

            accessory
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(minHeight: 46)
        .background(bg)
        .overlay {
            PixelClippedRectangle(cut: 2)
                .stroke(borderColor, lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
        .clipShape(PixelClippedRectangle(cut: 2))
    }

    private var promptText: Text? {
        guard let placeholder else { return nil }
        let dim = Color(pixelHex: ThemeStore.shared.palette.dim)
        return Text(placeholder).foregroundColor(dim.opacity(0.65))
    }

    @ViewBuilder
    private var inputView: some View {
        let accessibilityKey: LocalizedStringKey = title ?? placeholder ?? ""
        let label = Text(accessibilityKey)
        if isSecure && !isRevealed {
            platformInput(
                SecureField(LocalizedStringKey(""), text: $text, prompt: promptText)
                    .focused($isFocused)
                    .autocorrectionDisabled()
            )
            .accessibilityLabel(label)
        } else {
            platformInput(
                TextField(LocalizedStringKey(""), text: $text, prompt: promptText)
                    .focused($isFocused)
                    .autocorrectionDisabled()
            )
            .accessibilityLabel(label)
        }
    }

    @ViewBuilder
    private func platformInput<Content: View>(_ content: Content) -> some View {
        #if canImport(UIKit)
        content
            .keyboardType(keyboardType)
            .textContentType(textContentType)
            .textInputAutocapitalization(autocapitalization)
        #else
        content
        #endif
    }
}

extension PixelTextField where Accessory == EmptyView {
    /// Convenience initializer for a text field without trailing accessory controls.
    init(
        _ title: LocalizedStringKey? = nil,
        text: Binding<String>,
        placeholder: LocalizedStringKey? = nil,
        error: LocalizedStringKey? = nil,
        warning: LocalizedStringKey? = nil,
        isSecure: Bool = false,
        showsSecureToggle: Bool = true,
        showSecureLabel: LocalizedStringKey = "Show password",
        hideSecureLabel: LocalizedStringKey = "Hide password",
        keyboardType: KeyboardType = .default,
        textContentType: ContentType? = nil,
        autocapitalization: Autocapitalization = .never,
        blockPadding: EdgeInsets = EdgeInsets(top: 8, leading: 12, bottom: 10, trailing: 12)
    ) {
        self.init(
            title,
            text: text,
            placeholder: placeholder,
            error: error,
            warning: warning,
            isSecure: isSecure,
            showsSecureToggle: showsSecureToggle,
            showSecureLabel: showSecureLabel,
            hideSecureLabel: hideSecureLabel,
            keyboardType: keyboardType,
            textContentType: textContentType,
            autocapitalization: autocapitalization,
            blockPadding: blockPadding,
            accessory: { EmptyView() }
        )
    }
}

// MARK: - Validation and helper text

/// Validation message in `accent2` with the warning glyph (prototype `.err`).
struct PixelFormErrorText: View {
    private let text: Text

    init(_ text: LocalizedStringKey) {
        self.text = Text(text)
    }

    init(verbatim text: String) {
        self.text = Text(verbatim: text)
    }

    var body: some View {
        let accent2 = Color(pixelHex: ThemeStore.shared.palette.accent2)
        HStack(alignment: .top, spacing: 6) {
            PixelFormGlyph(.warning, size: 16, color: accent2)
                .padding(.top, 1)
            text
                .pixelFont(.caption)
                .foregroundStyle(accent2)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small dim helper text (prototype `.hint` / `.foot`).
struct PixelFormHintText: View {
    private let text: Text

    init(_ text: LocalizedStringKey) {
        self.text = Text(text)
    }

    init(verbatim text: String) {
        self.text = Text(verbatim: text)
    }

    var body: some View {
        text
            .pixelFont(.caption)
            .foregroundStyle(Color(pixelHex: ThemeStore.shared.palette.dim))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Extra pixel glyphs

/// Glyphs added by prototype 11 that are not part of the shared `PixelIcons` set yet.
nonisolated enum PixelFormGlyphName: Sendable {
    case warning
    case lock
    case eye
    case eyeOff
    case copy
    case plus
    case trash
    case external
}

nonisolated enum PixelFormGlyphs {
    static func rows(for name: PixelFormGlyphName) -> [String] {
        switch name {
        case .warning:
            return [
                "................",
                ".......xx.......",
                "......xxxx......",
                "......x..x......",
                ".....xx..xx.....",
                ".....x....x.....",
                "....xx.xx.xx....",
                "....x..xx..x....",
                "...xx..xx..xx...",
                "...x...xx...x...",
                "..xx...xx...xx..",
                "..x....xx....x..",
                ".xx...xxxx...xx.",
                ".x............x.",
                "xxxxxxxxxxxxxxxx",
                "................",
            ]
        case .lock:
            return [
                "................",
                "................",
                ".....xxxxxx.....",
                "....xx....xx....",
                "...xx......xx...",
                "...xx......xx...",
                "...xx......xx...",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "..xxx......xxx..",
                "..xxx..xx..xxx..",
                "..xxx..xx..xxx..",
                "..xxx......xxx..",
                "..xxxxxxxxxxxx..",
                "..xxxxxxxxxxxx..",
                "................",
            ]
        case .eye:
            return [
                "................",
                "................",
                ".....xxxxxx.....",
                "...xx......xx...",
                "..x...xxxx...x..",
                ".x...xx..xx...x.",
                "x...xx.xx.xx...x",
                "x...xx.xx.xx...x",
                ".x...xx..xx...x.",
                "..x...xxxx...x..",
                "...xx......xx...",
                ".....xxxxxx.....",
                "................",
                "................",
                "................",
                "................",
            ]
        case .eyeOff:
            return [
                "................",
                ".xx.............",
                "..xx.xxxxxx.....",
                "...xx......xx...",
                "..x.xxxxxx...x..",
                ".x...xx..xx...x.",
                "x...xxxxx.xx...x",
                "x...xx.xx.xx...x",
                ".x...xx.xxx...x.",
                "..x...xxxxx..x..",
                "...xx.....xxx...",
                ".....xxxxxxxx...",
                "............xx..",
                ".............xx.",
                "..............xx",
                "................",
            ]
        case .copy:
            return [
                "................",
                "................",
                ".....xxxxxxxxx..",
                ".....x.......x..",
                ".....x.......x..",
                "..xxxxxxxxx..x..",
                "..x.......x..x..",
                "..x.......x..x..",
                "..x.......x..x..",
                "..x.......x..x..",
                "..x.......xxxx..",
                "..x.......x.....",
                "..x.......x.....",
                "..x.......x.....",
                "..xxxxxxxxx.....",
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
                "...xxxxxxxxxx...",
                "...xxxxxxxxxx...",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                ".......xx.......",
                "................",
                "................",
            ]
        case .trash:
            return [
                "................",
                "......xxxx......",
                ".....x....x.....",
                "..xxxxxxxxxxxx..",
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
                "................",
            ]
        case .external:
            return [
                "................",
                ".xxxxxxxxxxxxx..",
                ".x...........x..",
                ".x...........x..",
                ".x.....xxxxx.x..",
                ".x........xx.x..",
                ".x.......x.x.x..",
                ".x......x..x.x..",
                ".x.....x...x.x..",
                ".x....x......x..",
                ".x...x.......x..",
                ".x..x........x..",
                ".x.x.........x..",
                ".x...........x..",
                ".xxxxxxxxxxxxx..",
                "................",
            ]
        }
    }
}

/// Draws a prototype-11 glyph from its 16x16 grid, like `PixelIcon`.
struct PixelFormGlyph: View {
    private let name: PixelFormGlyphName
    private let size: CGFloat
    private let color: Color?

    init(_ name: PixelFormGlyphName, size: CGFloat = 32, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelFormGlyphs.rows(for: name)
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
