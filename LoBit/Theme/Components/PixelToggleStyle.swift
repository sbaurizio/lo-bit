// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct PixelToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        return HStack(spacing: 12) {
            configuration.label
                .foregroundStyle(Color(pixelHex: palette.text))
            Spacer(minLength: 8)
            switchView(isOn: configuration.isOn, palette: palette)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            configuration.isOn.toggle()
        }
    }

    private func switchView(isOn: Bool, palette: PixelPalette) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color(pixelHex: isOn ? palette.accent : palette.bg))
            Rectangle()
                .strokeBorder(Color(pixelHex: isOn ? palette.hi : palette.line), lineWidth: 2)
            Rectangle()
                .fill(Color(pixelHex: isOn ? palette.bg : palette.line))
                .frame(width: 12, height: 12)
                .offset(x: isOn ? 26 : 6, y: 6)
        }
        .frame(width: 44, height: 24)
    }
}

extension ToggleStyle where Self == PixelToggleStyle {
    static var pixel: PixelToggleStyle {
        PixelToggleStyle()
    }
}
