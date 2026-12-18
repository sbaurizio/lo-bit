// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import SwiftUI

/// The full player with its own navigation stack. "Go to Album" and "Go to Artist" push the page
/// on top of the player (slide in from the right); the back button or a swipe from the left edge
/// slides it away and the player is right underneath, still open. The tabs' stacks are untouched.
struct PixelPlayerStack: View {
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            PixelPlayerView()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: HomeDestination.self) { destination in
                    HomeDestinationView(destination: destination)
                }
                .enableSwipeBack()
        }
        .environment(\.pixelPlayerNavigation, navigation)
    }

    private var navigation: PixelPlayerNavigation {
        PixelPlayerNavigation(
            goToAlbum: { albumId, albumName, coverArtId in
                path.append(
                    HomeDestination.albumById(
                        id: albumId,
                        name: albumName,
                        subtitle: "",
                        coverArtId: coverArtId,
                        hasZoomSource: false
                    )
                )
            },
            goToArtist: { artistId, artistName, coverArtId in
                path.append(
                    HomeDestination.artistById(id: artistId, name: artistName, coverArtId: coverArtId)
                )
            }
        )
    }
}
#endif
