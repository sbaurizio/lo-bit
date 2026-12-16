// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

struct ThemeGalleryView: View {
    @State private var testImage: CGImage?

    var body: some View {
        @Bindable var store = ThemeStore.shared
        let palette = ThemeStore.shared.palette

        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(verbatim: "Lo-Bit theme")
                    .pixelFont(.title)
                    .foregroundStyle(Color(pixelHex: palette.text))
                    .shadow(color: Color(pixelHex: palette.accent2), radius: 0, x: 2, y: 2)

                panelsSection(palette: palette)
                iconsSection(palette: palette)
                barsSection(palette: palette)
                buttonsSection(palette: palette)

                VStack(alignment: .leading, spacing: 10) {
                    sectionLabel("Switches", palette: palette)
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $store.readableFont) {
                            Text(verbatim: "Readable font")
                                .pixelFont(.body)
                                .foregroundStyle(Color(pixelHex: palette.text))
                        }
                        .toggleStyle(.pixel)

                        Toggle(isOn: $store.reduceMotion) {
                            Text(verbatim: "Reduce motion")
                                .pixelFont(.body)
                                .foregroundStyle(Color(pixelHex: palette.text))
                        }
                        .toggleStyle(.pixel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                coverSection(palette: palette)
                textSection(palette: palette)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background {
            PixelGridBackground()
        }
        .pixelScanlines()
        .navigationTitle(Text(verbatim: "Theme gallery"))
        .task {
            if testImage == nil {
                testImage = Self.makeTestImage()
            }
        }
    }

    private func sectionLabel(_ title: String, palette: PixelPalette) -> some View {
        Text(verbatim: title.uppercased())
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: palette.accent))
    }

    private func panelsSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Panels", palette: palette)
            PixelPanel {
                Text(verbatim: "Checkered panel with clipped corners.")
                    .pixelFont(.body)
                    .foregroundStyle(Color(pixelHex: palette.text))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PixelPanel {
                Text(verbatim: "Hero panel with corner brackets.")
                    .pixelFont(.body)
                    .foregroundStyle(Color(pixelHex: palette.text))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .pixelBrackets()
        }
    }

    private func iconsSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Icons", palette: palette)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 12) {
                ForEach(PixelIconName.allCases, id: \.self) { name in
                    VStack(spacing: 4) {
                        PixelIcon(name, size: 32)
                        Text(verbatim: name.rawValue)
                            .pixelFont(.caption)
                            .foregroundStyle(Color(pixelHex: palette.dim))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
            }
        }
    }

    private func barsSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Bars", palette: palette)
            PixelSegmentBar(value: 0.38)
            PixelSegmentBar(value: 0.7, segments: 16, showsHead: false)
            StepEqualizer(isActive: true)
        }
    }

    private func buttonsSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Buttons", palette: palette)
            HStack(spacing: 12) {
                Button(action: {}) {
                    Text(verbatim: "Play")
                }
                .buttonStyle(.pixel)

                Button(action: {}) {
                    Text(verbatim: "Shuffle")
                }
                .buttonStyle(.pixelSecondary)
            }
        }
    }

    private func coverSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Cover", palette: palette)
            PixelatedImage(cgImage: testImage)
                .frame(width: 192, height: 192)
        }
    }

    private func textSection(palette: PixelPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Text", palette: palette)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "Title sample")
                    .pixelFont(.title)
                    .foregroundStyle(Color(pixelHex: palette.text))
                Text(verbatim: "Body sample")
                    .pixelFont(.body)
                    .foregroundStyle(Color(pixelHex: palette.text))
                Text(verbatim: "Label sample")
                    .pixelFont(.label)
                    .foregroundStyle(Color(pixelHex: palette.text))
                Text(verbatim: "Caption sample")
                    .pixelFont(.caption)
                    .foregroundStyle(Color(pixelHex: palette.text))
            }
        }
    }

    private static func makeTestImage() -> CGImage? {
        let side = 64
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let magenta = CGColor(colorSpace: colorSpace, components: [1.0, 0.35, 0.75, 1.0]),
              let navy = CGColor(colorSpace: colorSpace, components: [0.03, 0.06, 0.2, 1.0]),
              let cyan = CGColor(colorSpace: colorSpace, components: [0.25, 0.85, 1.0, 1.0]),
              let gradient = CGGradient(
                  colorsSpace: colorSpace,
                  colors: [magenta, navy] as CFArray,
                  locations: nil
              )
        else { return nil }

        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue
            | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(side)),
            end: CGPoint(x: 0, y: 0),
            options: []
        )
        context.setFillColor(cyan)
        context.fillEllipse(in: CGRect(x: 18, y: 18, width: 28, height: 28))
        return context.makeImage()
    }
}
