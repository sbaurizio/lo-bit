// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// Navigation requests the full pixel player hands to the view that presents it.
///
/// On iOS the player is a full-screen cover above `MainTabView`. Opening an album or an artist
/// from the player must close the player and push the destination on the navigation stack of
/// the tab the user was on — never a modal sheet or a detached stack — so the pixel back
/// button and swipe-back lead back to where the user was, and the mini player stays.
struct PixelPlayerNavigation {
    /// Closes the full player and pushes the album on the current tab's stack.
    var goToAlbum: (_ albumId: String, _ albumName: String, _ coverArtId: String?) -> Void
    /// Closes the full player and pushes the artist on the current tab's stack.
    var goToArtist: (_ artistId: String, _ artistName: String, _ coverArtId: String?) -> Void
}

private struct PixelPlayerNavigationKey: EnvironmentKey {
    static let defaultValue: PixelPlayerNavigation? = nil
}

extension EnvironmentValues {
    /// Set by `MainTabView` on the presented `PixelPlayerView` so "Go to Album" and
    /// "Go to Artist" dismiss the player and push onto the current tab's navigation stack.
    var pixelPlayerNavigation: PixelPlayerNavigation? {
        get { self[PixelPlayerNavigationKey.self] }
        set { self[PixelPlayerNavigationKey.self] = newValue }
    }
}
