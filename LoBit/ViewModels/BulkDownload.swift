// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import OSLog
import SwiftSonic

/// Entry point behind the "download everything in this list" actions (Songs, Favorites).
///
/// This is deliberately *not* a second download pipeline: it hands the whole list to
/// `DownloadServiceProtocol.downloadBatch(songs:serverId:batchId:)`, which enqueues every song
/// up front as one batch (so the queue can cancel it as a whole), snapshots the download format
/// once and applies the shared concurrency ceiling.
nonisolated enum BulkDownload {
    /// Mirrors the shared concurrency ceiling used by the service — one ceiling across the app.
    static let maxConcurrent = 3

    /// Above this many *remaining* tracks, callers confirm before queueing. Counted on what is
    /// left to fetch rather than the list size, so re-opening a mostly-downloaded library
    /// doesn't nag about work that won't happen.
    static let confirmationThreshold = 150

    /// The subset of `songs` not already on disk, in list order.
    static func missing(from songs: [Song], downloadedIds: Set<String>) -> [Song] {
        songs.filter { !downloadedIds.contains($0.id) }
    }

    /// Downloads `songs` as one queue batch. Returns how many succeeded; a single track's
    /// failure is recorded on its queue item and skipped so one bad file can't abort the batch.
    @discardableResult
    static func run(
        _ songs: [Song],
        serverId: UUID,
        batchId: String = UUID().uuidString,
        using service: any DownloadServiceProtocol
    ) async -> Int {
        guard !songs.isEmpty else { return 0 }
        let succeeded = await service.downloadBatch(songs: songs, serverId: serverId, batchId: batchId)
        Logger.download.info("Bulk download finished — \(succeeded, privacy: .public)/\(songs.count, privacy: .public) tracks")
        return succeeded
    }
}
