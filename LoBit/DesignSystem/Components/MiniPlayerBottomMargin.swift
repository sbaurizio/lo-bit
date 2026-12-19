// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

#if os(iOS)
/// Shared measurements of the iOS pixel bottom bars (`MainTabView`) and the scroll margin
/// screens reserve so their last rows can scroll fully above them (`miniPlayerBottomMargin`).
nonisolated enum PixelBottomBarsMetrics {
    /// Height of `PixelTabBar`'s panel.
    static let tabBarHeight: CGFloat = 62
    /// Height of `PixelMiniPlayer`'s panel.
    static let miniPlayerHeight: CGFloat = 60
    /// Vertical gap between the mini player and the tab bar.
    static let miniPlayerSpacing: CGFloat = 8
    /// Breathing room kept between scroll content and the top of the bars.
    static let scrollBreathingRoom: CGFloat = 12
    /// Largest bottom safe-area inset a home-indicator iPhone reports. Clamped so a keyboard-height
    /// inset while the keyboard animates away can never throw the bars off screen.
    static let maxHomeIndicatorInset: CGFloat = 34
    /// Maximum width of the bar panels on wide screens (iPad): wider layouts keep them centered
    /// with their background still spanning the screen.
    static let maxBarWidth: CGFloat = 640

    /// Side inset of the bars. Together with `bottomOffset` it keeps the tab bar's square bottom
    /// corners inside the display's rounded corners (radius ~55-62 pt on home-indicator iPhones):
    /// at 10 pt from the bottom and 12 pt from the side they were cut off.
    static let horizontalInset: CGFloat = 16

    /// Distance from the physical screen bottom to the tab bar's bottom edge. With a home indicator
    /// (inset 34) the bars overlap 12 pt of the safe area and keep 22 pt at the bottom, the lowest
    /// they can sit without the rounded display corners clipping them; phones without one
    /// (SE, inset 0) keep a 6 pt gap.
    static func bottomOffset(forSafeAreaInset inset: CGFloat) -> CGFloat {
        let homeIndicatorInset = min(max(inset, 0), maxHomeIndicatorInset)
        return max(homeIndicatorInset - 12, 6)
    }

    /// Extra bottom content margin (on top of the scroll view's own bottom safe area) so content
    /// clears the bars' real height plus their bottom offset, with breathing room above.
    static func scrollMargin(forSafeAreaInset inset: CGFloat, hasTrack: Bool) -> CGFloat {
        let homeIndicatorInset = min(max(inset, 0), maxHomeIndicatorInset)
        let barsAboveSafeArea = bottomOffset(forSafeAreaInset: homeIndicatorInset)
            + tabBarHeight
            + (hasTrack ? miniPlayerHeight + miniPlayerSpacing : 0)
            - homeIndicatorInset
        return max(barsAboveSafeArea + scrollBreathingRoom, 0)
    }
}

/// Scroll margin computed by `MainTabView` from the current bottom safe area and mini-player
/// visibility; `miniPlayerBottomMargin` applies it to every scrolling screen.
private nonisolated struct PixelBarsScrollMarginKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var pixelBarsScrollMargin: CGFloat {
        get { self[PixelBarsScrollMarginKey.self] }
        set { self[PixelBarsScrollMarginKey.self] = newValue }
    }
}

/// Reserves bottom scroll-content space so the mini player never overlaps the last, tappable rows.
///
/// On iPhone and iPad the pixel bars sit in a `safeAreaInset` on the `TabView`, which reserves no
/// scroll space inside the tabs, so every scroll view reserves the space itself from
/// `pixelBarsScrollMargin` (computed by `MainTabView` from the real bottom safe-area inset and the
/// bars' lowered bottom offset). Other idioms keep the legacy per-OS behaviour:
/// - **iOS 26**: the system `tabViewBottomAccessory` already extends the scroll safe area, so most
///   scroll views need nothing. Only edge-to-edge detail views whose content bleeds under it
///   (`bleedsToBottom`) reserve extra breathing room.
/// - **iOS 18**: the mini player is hosted via `safeAreaInset` on the `TabView`, which does NOT
///   extend the *scroll* safe area — so EVERY scrollable screen must reserve the space itself.
///
/// Mirrors `MainTabView.hasTrack` so the margin only exists while the bar is shown.
private struct MiniPlayerBottomMargin: ViewModifier {
    @Environment(\.appContainer) private var container
    @Environment(\.pixelBarsScrollMargin) private var pixelBarsScrollMargin
    let bleedsToBottom: Bool

    private var isMiniPlayerVisible: Bool {
        container?.playerState.currentTrack != nil || container?.playerState.isLiveStream == true
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .phone || UIDevice.current.userInterfaceIdiom == .pad {
            // The pixel bars sit in a safeAreaInset on the TabView, which reserves no scroll space inside the
            // tabs, so every scroll view reserves it here, on every iOS version. MainTabView computes the
            // margin from the real bottom safe-area inset and the bars' lowered bottom offset.
            content
                .contentMargins(
                    .bottom,
                    pixelBarsScrollMargin,
                    for: .scrollContent
                )
        } else if #available(iOS 26.0, *) {
            if bleedsToBottom {
                content
                    .contentMargins(.bottom, isMiniPlayerVisible ? LoBitSpacing.miniPlayerBottomMargin : 0, for: .scrollContent)
            } else {
                // The system accessory already reserves scroll safe area; a margin would over-space.
                content
            }
        } else {
            // iOS 18: the safeAreaInset host reserves no scroll space, so reserve it here for every view.
            content
                .contentMargins(.bottom, isMiniPlayerVisible ? LoBitSpacing.miniPlayerBottomMargin : 0, for: .scrollContent)
        }
    }
}
#endif

extension View {
    /// Reserves bottom scroll space so the mini player never covers the last rows (iOS only; no-op on macOS).
    ///
    /// - Parameter bleedsToBottom: pass `true` for edge-to-edge detail views whose content scrolls under
    ///   the mini player on iOS 26 too (e.g. album / playlist detail). Plain lists leave it `false` — they
    ///   only need the margin on iOS 18.
    @ViewBuilder
    func miniPlayerBottomMargin(bleedsToBottom: Bool = false) -> some View {
        #if os(iOS)
        modifier(MiniPlayerBottomMargin(bleedsToBottom: bleedsToBottom))
        #else
        self
        #endif
    }
}
