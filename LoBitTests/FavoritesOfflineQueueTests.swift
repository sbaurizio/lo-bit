// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import Testing
@testable import LoBit

private let testServerId = "11111111-1111-1111-1111-111111111111"

private func pendingOperation(
    _ action: PendingFavoriteOperation.Action,
    type: FavoriteType = .song,
    itemId: String = "song-1",
    serverId: String = testServerId
) -> PendingFavoriteOperation {
    PendingFavoriteOperation(action: action, itemType: type, itemId: itemId, serverId: serverId)
}

@Suite("Offline favourite queue")
struct FavoritesOfflineQueueTests {

    @Test("enqueueing into an empty queue keeps the operation")
    func enqueueIntoEmptyQueue() {
        let operation = pendingOperation(.star)
        let queue = PendingFavoriteOperation.enqueue(operation, into: [])
        #expect(queue == [operation])
    }

    @Test("star then unstar for the same item cancels out")
    func starThenUnstarCancelsOut() {
        let queued = PendingFavoriteOperation.enqueue(pendingOperation(.star), into: [])
        let result = PendingFavoriteOperation.enqueue(pendingOperation(.unstar), into: queued)
        #expect(result.isEmpty)
    }

    @Test("unstar then star for the same item cancels out")
    func unstarThenStarCancelsOut() {
        let first = pendingOperation(.unstar, type: .album, itemId: "album-1")
        let second = pendingOperation(.star, type: .album, itemId: "album-1")
        let queued = PendingFavoriteOperation.enqueue(first, into: [])
        let result = PendingFavoriteOperation.enqueue(second, into: queued)
        #expect(result.isEmpty)
    }

    @Test("a duplicate operation replaces the queued one")
    func duplicateReplacesQueuedOperation() {
        let song = pendingOperation(.star, itemId: "song-1")
        let album = pendingOperation(.star, itemId: "album-1")
        let queued = PendingFavoriteOperation.enqueue(song, into: [])
        let withAlbum = PendingFavoriteOperation.enqueue(album, into: queued)
        let result = PendingFavoriteOperation.enqueue(song, into: withAlbum)
        #expect(result == [album, song])
    }

    @Test("operations for different items or servers coexist")
    func distinctOperationsCoexist() {
        let song = pendingOperation(.star, type: .song, itemId: "same-id")
        let album = pendingOperation(.star, type: .album, itemId: "same-id")
        let otherServer = pendingOperation(.star, type: .song, itemId: "same-id", serverId: "22222222-2222-2222-2222-222222222222")
        var queue: [PendingFavoriteOperation] = []
        for operation in [song, album, otherServer] {
            queue = PendingFavoriteOperation.enqueue(operation, into: queue)
        }
        #expect(queue == [song, album, otherServer])
    }

    @Test("pending operation round-trips through JSON")
    func codableRoundTrip() throws {
        let operation = pendingOperation(.unstar, type: .artist, itemId: "artist-1")
        let data = try JSONEncoder().encode([operation])
        let decoded = try JSONDecoder().decode([PendingFavoriteOperation].self, from: data)
        #expect(decoded == [operation])
    }
}
