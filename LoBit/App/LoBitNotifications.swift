// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation

// MARK: - Player navigation helpers

func postNavigateToAlbum(track: DisplayableSong) {
    guard let albumId = track.albumId else { return }
    NotificationCenter.default.post(
        name: .loBitNavigateToAlbum,
        object: nil,
        userInfo: [
            "albumId":   albumId,
            "albumName": track.albumName ?? "",
            "coverArtId": track.coverArtId as Any
        ]
    )
}

func postNavigateToArtist(track: DisplayableSong) {
    guard let artistId = track.artistId else { return }
    postNavigateToArtist(artistId: artistId, artistName: track.artist ?? "", coverArtId: track.coverArtId)
}

func postNavigateToArtist(artistId: String, artistName: String, coverArtId: String?) {
    NotificationCenter.default.post(
        name: .loBitNavigateToArtist,
        object: nil,
        userInfo: [
            "artistId":   artistId,
            "artistName": artistName,
            "coverArtId": coverArtId as Any
        ]
    )
}

func postNavigateToPlaylist(playlistId: String, name: String, coverArtId: String?) {
    NotificationCenter.default.post(
        name: .loBitNavigateToPlaylist,
        object: nil,
        userInfo: [
            "playlistId": playlistId,
            "name":       name,
            "coverArtId": coverArtId as Any
        ]
    )
}

/// A playlist was deleted (server-confirmed) from a detail surface. The playlist list observes this to reload,
/// so the deleted playlist disappears on return without a manual refresh — and without an `.onAppear` reload.
func postPlaylistDeleted() {
    NotificationCenter.default.post(name: .loBitPlaylistDeleted, object: nil)
}

extension Notification.Name {
    static let loBitTogglePlayPause = Notification.Name("lo-bit.togglePlayPause")
    static let loBitSkipNext = Notification.Name("lo-bit.skipNext")
    static let loBitSkipPrevious = Notification.Name("lo-bit.skipPrevious")
    static let loBitFocusSearch = Notification.Name("lo-bit.focusSearch")
    static let loBitToggleShuffle = Notification.Name("lo-bit.toggleShuffle")
    static let loBitToggleRepeat = Notification.Name("lo-bit.toggleRepeat")
    static let loBitToggleQueue = Notification.Name("lo-bit.toggleQueue")
    /// Posted by the Playback menu shortcut; the macOS root view owns the toggle.
    static let loBitToggleFavorite = Notification.Name("lo-bit.toggleFavorite")
    /// Posted after a favorite changed outside a view, so the player surfaces re-read it
    /// instead of each one guessing when its own copy went stale.
    static let loBitFavoriteDidChange = Notification.Name("lo-bit.favoriteDidChange")
    static let loBitSeekBackward = Notification.Name("lo-bit.seekBackward")
    static let loBitSeekForward = Notification.Name("lo-bit.seekForward")
    static let loBitOpenFullPlayer = Notification.Name("lo-bit.openFullPlayer")
    static let loBitOpenFullPlayerLyrics = Notification.Name("lo-bit.openFullPlayerLyrics")
    static let loBitSelectAlbums = Notification.Name("lo-bit.selectAlbums")
    static let loBitNavigateToAlbum    = Notification.Name("loBitNavigateToAlbum")
    static let loBitNavigateToArtist   = Notification.Name("loBitNavigateToArtist")
    static let loBitNavigateToPlaylist = Notification.Name("loBitNavigateToPlaylist")
    static let loBitPlaylistDeleted    = Notification.Name("lo-bit.playlistDeleted")
}
