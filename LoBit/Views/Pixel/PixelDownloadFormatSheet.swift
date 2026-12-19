// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

/// Pixel-art download format picker shown before an album, playlist (or missing-tracks) download starts.
/// Mirrors prototype 04's "Download album" sheet: title, subline, Format section, radio rows
/// with the selected row highlighted, and Cancel / Download buttons.
struct PixelDownloadFormatSheet: View {
    let title: LocalizedStringKey
    let albumName: String
    let trackCount: Int
    let initialFormat: DownloadFormat
    let onDownload: (DownloadFormat) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedFormat: DownloadFormat

    init(
        title: LocalizedStringKey = "Download album",
        albumName: String,
        trackCount: Int,
        initialFormat: DownloadFormat,
        onDownload: @escaping (DownloadFormat) -> Void
    ) {
        self.title = title
        self.albumName = albumName
        self.trackCount = trackCount
        self.initialFormat = initialFormat
        self.onDownload = onDownload
        _selectedFormat = State(initialValue: initialFormat)
    }

    private var subtitle: String {
        let tracks = String(localized: "\(trackCount) tracks")
        return "\(albumName) · \(tracks)"
    }

    private func detailText(for format: DownloadFormat) -> LocalizedStringKey? {
        switch format {
        case .original:
            return "As stored on the server"
        case .opus_128:
            return "Small files"
        case .opus_192:
            return "Best size/quality"
        case .opus_256:
            return "Near lossless"
        case .mp3_320, .mp3_192:
            return nil
        }
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        ZStack {
            PixelGridBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .pixelFont(.title)
                        .foregroundStyle(text)
                        .lineLimit(1)

                    Text(verbatim: subtitle)
                        .pixelFont(.label)
                        .foregroundStyle(dim)
                        .lineLimit(1)
                        .padding(.top, 2)

                    PixelSectionHeader("Format")

                    PixelPanel(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(DownloadFormat.allCases.enumerated()), id: \.element.id) { index, format in
                                formatRow(format)
                                if index < DownloadFormat.allCases.count - 1 {
                                    PixelDivider()
                                }
                            }
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Cancel")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.pixelSecondary)

                        Button {
                            onDownload(selectedFormat)
                            dismiss()
                        } label: {
                            Text("Download")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.pixel)
                    }
                    .padding(.top, 16)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .pixelReadableWidth()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formatRow(_ format: DownloadFormat) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let isSelected = format == selectedFormat

        return Button {
            selectedFormat = format
        } label: {
            HStack(spacing: 10) {
                PixelIcon(isSelected ? .radioOn : .radioOff, size: 16, color: isSelected ? accent : dim)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: format.displayName)
                        .pixelFont(.body)
                        .foregroundStyle(isSelected ? accent : text)
                        .lineLimit(1)

                    if let detail = detailText(for: format) {
                        Text(detail)
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background {
                if isSelected {
                    ZStack(alignment: .leading) {
                        Color(pixelHex: palette.accent).opacity(0.1)
                        Rectangle()
                            .fill(accent)
                            .frame(width: 4)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: format.displayName))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
