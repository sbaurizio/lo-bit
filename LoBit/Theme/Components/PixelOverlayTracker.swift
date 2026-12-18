// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Tracks the pixel dialogs and action sheets currently on screen. Those overlays are drawn inside
/// the page, below the bars the app floats over its pages (mini player, tab bar): the app hides
/// such bars while `isOverlayActive` is true so the dialog's buttons are never covered.
@MainActor
@Observable
final class PixelOverlayTracker {
    static let shared = PixelOverlayTracker()

    private var activeTokens: Set<UUID> = []

    /// True while at least one pixel dialog or action sheet is presented.
    var isOverlayActive: Bool { !activeTokens.isEmpty }

    func setActive(_ active: Bool, token: UUID) {
        if active {
            activeTokens.insert(token)
        } else {
            activeTokens.remove(token)
        }
    }
}

private struct PixelOverlayTrackingModifier: ViewModifier {
    let isPresented: Bool
    @State private var token = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { PixelOverlayTracker.shared.setActive(isPresented, token: token) }
            .onChange(of: isPresented) { _, presented in
                PixelOverlayTracker.shared.setActive(presented, token: token)
            }
            .onDisappear { PixelOverlayTracker.shared.setActive(false, token: token) }
    }
}

extension View {
    /// Reports a pixel overlay presented by this view to `PixelOverlayTracker`.
    func tracksPixelOverlay(isPresented: Bool) -> some View {
        modifier(PixelOverlayTrackingModifier(isPresented: isPresented))
    }
}
