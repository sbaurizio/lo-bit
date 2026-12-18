// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Navigation requests the full pixel player hands to the view that presents it.
///
/// On iOS the player is a full-screen cover above `MainTabView` with its own navigation stack
/// (`PixelPlayerStack`): opening an album or an artist pushes it on top of the player, and the
/// pixel back button or swipe-back slides it away to reveal the player again.
struct PixelPlayerNavigation {
    /// Pushes the album on the player's own navigation stack.
    var goToAlbum: (_ albumId: String, _ albumName: String, _ coverArtId: String?) -> Void
    /// Pushes the artist on the player's own navigation stack.
    var goToArtist: (_ artistId: String, _ artistName: String, _ coverArtId: String?) -> Void
}

private struct PixelPlayerNavigationKey: EnvironmentKey {
    static let defaultValue: PixelPlayerNavigation? = nil
}

extension EnvironmentValues {
    /// Set by `PixelPlayerStack` so "Go to Album" and "Go to Artist" push on top of the player.
    var pixelPlayerNavigation: PixelPlayerNavigation? {
        get { self[PixelPlayerNavigationKey.self] }
        set { self[PixelPlayerNavigationKey.self] = newValue }
    }
}
