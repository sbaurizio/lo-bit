// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import Observation

/// One song tracked by the observable download queue.
nonisolated struct DownloadQueueItem: Identifiable, Sendable, Equatable {
    /// Lifecycle of a queued song download.
    nonisolated enum State: Sendable, Equatable {
        case queued
        /// `progress` is 0...1, or `nil` when the server does not report a size (transcodes).
        case active(progress: Double?)
        case failed(message: String)
    }

    let id: UUID
    let songId: String
    let serverId: UUID
    let title: String
    let artist: String?
    let album: String?
    let coverArtId: String?
    /// Format snapshot taken when the item was enqueued; the whole batch uses it.
    let format: DownloadFormat
    /// Album id, playlist id or bulk UUID string; `nil` for a one-off single-song download.
    let batchId: String?
    var state: State

    init(
        id: UUID = UUID(),
        songId: String,
        serverId: UUID,
        title: String,
        artist: String? = nil,
        album: String? = nil,
        coverArtId: String? = nil,
        format: DownloadFormat = DownloadFormat.default,
        batchId: String? = nil,
        state: State = .queued
    ) {
        self.id = id
        self.songId = songId
        self.serverId = serverId
        self.title = title
        self.artist = artist
        self.album = album
        self.coverArtId = coverArtId
        self.format = format
        self.batchId = batchId
        self.state = state
    }
}

/// Observable snapshot of every queued, active and failed song download.
///
/// A plain MainActor state holder: `DownloadService` is the only writer, views and view
/// models read `items` and `completedInSession`.
@Observable
@MainActor
final class DownloadQueue {
    /// Ordered: active first, then queued in enqueue order, failed last.
    private(set) var items: [DownloadQueueItem] = []
    /// Songs that completed in this session; reset to 0 when the queue becomes empty.
    private(set) var completedInSession: Int = 0

    /// Total for the "done/total" header: completed + currently listed items.
    var totalCount: Int { completedInSession + items.count }

    /// Appends the entries as queued items and returns their ids.
    @discardableResult
    func enqueue(_ entries: [DownloadQueueItem]) -> [UUID] {
        let ids = entries.map(\.id)
        items.append(contentsOf: entries)
        normalizeOrder()
        return ids
    }

    /// Marks a queued item active (with unknown progress until bytes arrive).
    /// Returns `false` when the item is gone (cancelled) or no longer queued.
    @discardableResult
    func markActive(id: UUID) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == id }),
              case .queued = items[index].state else { return false }
        items[index].state = .active(progress: nil)
        normalizeOrder()
        return true
    }

    /// Updates the byte progress (0...1, or nil when unknown) of an active item.
    func setProgress(id: UUID, progress: Double?) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              case .active = items[index].state else { return }
        if let progress {
            items[index].state = .active(progress: min(1, max(0, progress)))
        } else {
            items[index].state = .active(progress: nil)
        }
    }

    /// Removes a completed item and counts it in `completedInSession`.
    func complete(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: index)
        completedInSession += 1
        normalizeOrder()
    }

    /// Marks an item failed; it stays in the queue (last) so it can be retried or removed.
    func fail(id: UUID, message: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = .failed(message: message)
        normalizeOrder()
    }

    /// Removes an item without counting it as completed (cancellation / dismissal).
    func remove(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: index)
        normalizeOrder()
    }

    func item(id: UUID) -> DownloadQueueItem? {
        items.first { $0.id == id }
    }

    func contains(id: UUID) -> Bool {
        items.contains { $0.id == id }
    }

    /// Stable partition: active first, then queued in enqueue order, failed last.
    private func normalizeOrder() {
        if items.isEmpty {
            completedInSession = 0
            return
        }
        var active: [DownloadQueueItem] = []
        var queued: [DownloadQueueItem] = []
        var failed: [DownloadQueueItem] = []
        for item in items {
            switch item.state {
            case .active: active.append(item)
            case .queued: queued.append(item)
            case .failed: failed.append(item)
            }
        }
        items = active + queued + failed
    }
}
