// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Layout metrics for the pixel-art screens on wide windows (iPad, portrait or landscape,
/// including Split View / Slide Over widths).
///
/// Everything here is keyed on the width offered to the content, never on the device idiom: an
/// iPhone (at most 440 pt wide) stays below every cap and keeps its current layout untouched.
/// macOS keeps its own `.loBitContentWidth()` caps, so the modifier is a no-op there.
nonisolated enum PixelReadableWidth {
    /// Maximum width of a readable pixel content column (lists, settings panels, forms).
    static let contentMaximum: CGFloat = 720
    /// Maximum side of a detail page's hero cover.
    static let heroCoverMaximum: CGFloat = 360
}

private struct PixelReadableWidthModifier: ViewModifier {
    let maxWidth: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        // The inner frame proposes at most `maxWidth`; the outer full-width frame centres the
        // capped column. When the available width is already below the cap (every iPhone width,
        // compact Split View), both frames match the offered width and the layout is unchanged.
        content
            .frame(maxWidth: maxWidth, alignment: .center)
            .frame(maxWidth: .infinity, alignment: .center)
        #else
        content
        #endif
    }
}

extension View {
    /// Caps the view to a readable content column (`maxWidth`, 720 pt by default) and centres it
    /// when the available width is larger. Narrower widths are left exactly as they were, so an
    /// iPhone (<= 440 pt wide) renders as before. No-op on macOS.
    func pixelReadableWidth(_ maxWidth: CGFloat = PixelReadableWidth.contentMaximum) -> some View {
        modifier(PixelReadableWidthModifier(maxWidth: maxWidth))
    }
}
