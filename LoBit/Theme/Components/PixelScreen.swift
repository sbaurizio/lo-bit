// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Large screen title with the accent2 drop shadow (prototype `.big`).
struct PixelBigTitle: View {
    private let title: Text

    init(_ title: LocalizedStringKey) {
        self.title = Text(title)
    }

    init(verbatim title: String) {
        self.title = Text(verbatim: title)
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        title
            .pixelFont(.title)
            .foregroundStyle(Color(pixelHex: palette.text))
            .shadow(color: Color(pixelHex: palette.accent2), radius: 0, x: 2, y: 2)
            .lineLimit(1)
            .padding(.top, 6)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Section header: uppercase accent label followed by a dashed rule (prototype `.sec`).
struct PixelSectionHeader: View {
    private let title: Text

    init(_ title: LocalizedStringKey) {
        self.title = Text(title)
    }

    init(verbatim title: String) {
        self.title = Text(verbatim: title)
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)
        HStack(spacing: 10) {
            title
                .pixelFont(.label)
                .foregroundStyle(Color(pixelHex: palette.accent))
                .textCase(.uppercase)
                .lineLimit(1)
                .fixedSize()
            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(.top, 16)
        .padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A 1-pixel-high row divider in the grid colour, as between library rows.
struct PixelDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(pixelHex: ThemeStore.shared.palette.grid))
            .frame(height: 2)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Grid background for a whole screen; hides the default scroll/list background so it shows through.
    func pixelScreenBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background {
                PixelGridBackground()
            }
    }
}
