// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import SwiftUI

/// Square album/playlist art, loaded through `ArtworkImageCache` and shown palette-dithered (48x48) inside a
/// checkered panel. The pixel counterpart of `CoverArtView`; size it with `.frame`.
struct PixelCoverArt: View {
    let coverArtId: String?
    var tier: ArtworkTier = .thumb

    @Environment(ArtworkImageCache.self) private var artworkImageCache
    @State private var image: CGImage?

    var body: some View {
        PixelatedImage(cgImage: image, respectsOriginalCovers: true)
            .padding(2)
            .background(Color(pixelHex: ThemeStore.shared.palette.line))
            .clipShape(PixelClippedRectangle())
            .task(id: coverArtId) {
                guard let coverArtId, !coverArtId.isEmpty else {
                    image = nil
                    return
                }
                if let cached = artworkImageCache.cached(for: coverArtId, tier: tier) {
                    image = Self.cgImage(from: cached)
                    return
                }
                let loaded = await artworkImageCache.load(coverArtId: coverArtId, tier: tier)
                guard !Task.isCancelled else { return }
                image = loaded.flatMap(Self.cgImage(from:))
            }
            .accessibilityHidden(true)
    }

    private static func cgImage(from image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}
