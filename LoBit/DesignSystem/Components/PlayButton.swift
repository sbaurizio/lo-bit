// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Primary action button — accent capsule with play icon. Used in album and playlist headers.
struct PlayButton: View {
    let action: () -> Void
    var label: LocalizedStringKey = "Play"
    var isDisabled: Bool = false
    var accentColor: Color = LoBitColors.accent
    /// Label/glyph color. Default white (`loBitAccentText`) preserves existing callers; the hero passes the
    /// contrast variant's foreground (the cover's dominant color on a dark cover).
    var labelColor: Color = Color.loBitAccentText

    var body: some View {
        Button {
            HapticFeedback.medium.trigger()
            action()
        } label: {
            Label(label, systemImage: "play.fill")
                .font(.loBitCellTitle)
                .foregroundStyle(labelColor)
                .frame(maxWidth: .infinity)
                .padding(.vertical, LoBitSpacing.m)
                .background(isDisabled ? accentColor.opacity(0.4) : accentColor)
                .clipShape(Capsule())
        }
        .disabled(isDisabled)
    }
}

#Preview {
    VStack(spacing: LoBitSpacing.l) {
        PlayButton(action: {})
        PlayButton(action: {}, label: "Shuffle", isDisabled: true)
    }
    .padding()
}
