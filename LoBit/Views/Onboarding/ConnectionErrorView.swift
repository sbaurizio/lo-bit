// Lo-Bit
// Copyright (C) 2026 Mathieu Dubart
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.

import SwiftUI
import SwiftSonic

/// Displays a structured connection error: icon, title, description, and a
/// tappable technical code the user can copy for support purposes.
/// Padding is the call-site's responsibility; this view has none internally.
struct ConnectionErrorView: View {
    let error: ConnectionTestError

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    // MARK: - Pixel error panel (iOS)

    #if os(iOS)
    @State private var justCopied = false
    @State private var copyFeedbackTask: Task<Void, Never>?

    private var glyphName: PixelFormGlyphName {
        if case .unauthorized = error { return .lock }
        return .warning
    }

    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let bg = Color(pixelHex: palette.bg)
        let line = Color(pixelHex: palette.line)
        let presentation = error.presentation

        return PixelPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 0) {
                PixelFormGlyph(glyphName, size: 32, color: accent2)
                    .padding(.bottom, 6)

                Text(presentation.title)
                    .pixelFont(.body)
                    .foregroundStyle(accent2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 2)

                Text(presentation.description)
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)

                Button {
                    copyCode(presentation.technicalCode)
                } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: presentation.technicalCode)
                            .pixelFont(.caption)
                            .foregroundStyle(text)
                        Group {
                            if justCopied {
                                PixelIcon(.check, size: 16, color: accent2)
                            } else {
                                PixelFormGlyph(.copy, size: 16, color: dim)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(minHeight: 26)
                    .background(bg)
                    .overlay {
                        PixelClippedRectangle(cut: 2)
                            .stroke(line, lineWidth: 2)
                            .padding(1)
                            .allowsHitTesting(false)
                    }
                    .clipShape(PixelClippedRectangle(cut: 2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Error code \(presentation.technicalCode)"))
                .accessibilityHint(Text("Double tap to copy"))
                .sensoryFeedback(.impact(intensity: 0.5), trigger: justCopied) { _, newValue in newValue }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            PixelClippedRectangle()
                .stroke(accent2, lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
    }

    private func copyCode(_ code: String) {
        PlatformPasteboard.copy(code)
        copyFeedbackTask?.cancel()
        justCopied = true
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            justCopied = false
        }
    }
    #endif

    // MARK: - Legacy error view (macOS)

    #if os(macOS)
    private var legacyBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: iconName)
                .font(.title2)
                .foregroundStyle(LoBitColors.accent)
                .padding(.bottom, LoBitSpacing.s)

            Text(error.presentation.title)
                .font(.headline)
                .foregroundStyle(LoBitColors.textPrimary)
                .padding(.bottom, LoBitSpacing.xs)

            Text(error.presentation.description)
                .font(.subheadline)
                .foregroundStyle(LoBitColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, LoBitSpacing.m)

            CopyableCodeLabel(code: error.presentation.technicalCode)
        }
    }

    private var iconName: String {
        if case .unauthorized = error { return "lock.fill" }
        return "exclamationmark.triangle.fill"
    }
    #endif
}

// MARK: - Previews

#Preview("DNS failure") {
    ConnectionErrorView(error: .dnsFailure)
        .padding()
}

#Preview("Unauthorized") {
    ConnectionErrorView(error: .unauthorized)
        .padding()
}

#Preview("Subsonic error — not found") {
    ConnectionErrorView(error: .subsonicError(code: .notFound, message: nil))
        .padding()
}

#Preview("Unknown error") {
    ConnectionErrorView(error: .unknown(domain: "NSURLErrorDomain", code: -999))
        .padding()
}
