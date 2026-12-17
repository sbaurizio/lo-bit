// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Testing
import Foundation
import SwiftData
import SwiftSonic
@testable import LoBit

// MARK: - Queue ordering / complete / fail

@Suite("DownloadQueue — ordering, completion and failures")
@MainActor
struct DownloadQueueTests {

    private func item(_ songId: String, batchId: String? = "album-1") -> DownloadQueueItem {
        DownloadQueueItem(
            songId: songId,
            serverId: UUID(),
            title: "Song \(songId)",
            artist: "Artist",
            album: "Album",
            coverArtId: "cover-\(songId)",
            format: .mp3_320,
            batchId: batchId
        )
    }

    @Test("active items move to the front and progress updates in place")
    func activeOrderAndProgress() {
        let queue = DownloadQueue()
        let a = item("a"), b = item("b"), c = item("c")
        queue.enqueue([a, b, c])
        #expect(queue.items.map(\.songId) == ["a", "b", "c"])
        #expect(queue.completedInSession == 0)

        #expect(queue.markActive(id: b.id))
        #expect(queue.items.map(\.songId) == ["b", "a", "c"])
        #expect(queue.item(id: b.id)?.state == DownloadQueueItem.State.active(progress: nil))

        queue.setProgress(id: b.id, progress: 0.4)
        #expect(queue.item(id: b.id)?.state == DownloadQueueItem.State.active(progress: 0.4))
        #expect(queue.items.map(\.songId) == ["b", "a", "c"])

        queue.setProgress(id: b.id, progress: 2)
        #expect(queue.item(id: b.id)?.state == DownloadQueueItem.State.active(progress: 1))
        queue.setProgress(id: b.id, progress: nil)
        #expect(queue.item(id: b.id)?.state == DownloadQueueItem.State.active(progress: nil))
    }

    @Test("complete removes the item, counts it, and resets when the queue empties")
    func completeCountsAndResets() {
        let queue = DownloadQueue()
        let a = item("a"), b = item("b")
        queue.enqueue([a, b])
        #expect(queue.markActive(id: a.id))
        #expect(queue.markActive(id: b.id))

        queue.complete(id: a.id)
        #expect(queue.items.map(\.songId) == ["b"])
        #expect(queue.completedInSession == 1)
        #expect(queue.totalCount == 2)

        queue.complete(id: b.id)
        #expect(queue.items.isEmpty)
        #expect(queue.completedInSession == 0)
        #expect(queue.totalCount == 0)
    }

    @Test("failed items stay last, keep their message, and are not counted as completed")
    func failedItemsStayLast() {
        let queue = DownloadQueue()
        let a = item("a"), b = item("b"), c = item("c")
        queue.enqueue([a, b, c])
        #expect(queue.markActive(id: a.id))

        queue.fail(id: b.id, message: "No network")
        #expect(queue.item(id: b.id)?.state == DownloadQueueItem.State.failed(message: "No network"))
        #expect(queue.items.map(\.songId) == ["a", "c", "b"])
        #expect(queue.completedInSession == 0)
        #expect(queue.totalCount == 3)

        queue.fail(id: a.id, message: "Server error")
        #expect(queue.items.map(\.songId) == ["c", "a", "b"])
        #expect(queue.completedInSession == 0)
    }

    @Test("removing an empty queue resets the session count and ignores removed items")
    func removeAndRemovedItemsAreIgnored() {
        let queue = DownloadQueue()
        let a = item("a"), b = item("b")
        queue.enqueue([a, b])
        #expect(queue.markActive(id: a.id))
        queue.complete(id: a.id)
        #expect(queue.completedInSession == 1)

        queue.remove(id: b.id)
        #expect(queue.items.isEmpty)
        #expect(queue.completedInSession == 0)

        // Operations on a removed item are no-ops.
        #expect(queue.markActive(id: b.id) == false)
        queue.setProgress(id: b.id, progress: 0.5)
        queue.fail(id: b.id, message: "ignored")
        queue.complete(id: b.id)
        #expect(queue.items.isEmpty)
        #expect(queue.completedInSession == 0)
    }
}

// MARK: - DownloadService cancelBatch

/// Suspends each `activeCredentials()` call until the task is cancelled, and lets the test
/// wait until a given number of downloads reached the gate — no real-clock sleeps.
private nonisolated final class QueueGate: @unchecked Sendable {
    private let lock = NSLock()
    private var startedCount = 0
    private var waiters: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var observers: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

    var startedCountValue: Int {
        lock.lock()
        defer { lock.unlock() }
        return startedCount
    }

    func waitForCredentials() async throws {
        let token = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.lock()
                if Task.isCancelled {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                startedCount += 1
                waiters[token] = continuation
                let count = startedCount
                let ready = observers.filter { $0.target <= count }
                observers.removeAll { $0.target <= count }
                lock.unlock()
                for observer in ready {
                    observer.continuation.resume()
                }
            }
        } onCancel: {
            lock.lock()
            let continuation = waiters.removeValue(forKey: token)
            lock.unlock()
            continuation?.resume(throwing: CancellationError())
        }
    }

    func waitUntilStarted(atLeast target: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if startedCount >= target {
                lock.unlock()
                continuation.resume()
            } else {
                observers.append((target, continuation))
                lock.unlock()
            }
        }
    }
}

@MainActor
private final class QueueStubServer: ServerServiceProtocol {
    let state = ServerState()
    let gate: QueueGate

    init(gate: QueueGate) { self.gate = gate }

    func makeSwiftSonicClient() async throws -> SwiftSonicClient {
        SwiftSonicClient(configuration: ServerConfiguration(
            serverURL: URL(string: "http://queue.test")!,
            username: "u",
            password: "p"
        ))
    }

    func activeCredentials() async throws -> ServerCredentials {
        try await gate.waitForCredentials()
        return ServerCredentials(password: "p", customHeaders: [:])
    }

    func addServer(displayName: String, baseURL: String, username: String, password: String, customHeaders: [String: String]) async throws {}
    func removeServer(id: UUID) async throws {}
    func setActiveServer(id: UUID) async throws {}
    func updateCustomHeaders(_ headers: [String: String], forServer id: UUID) async throws {}
    func updateServer(id: UUID, displayName: String, baseURL: String, username: String, password: String, customHeaders: [String: String]) async throws {}
    func setMusicFolderScope(serverId: UUID, folderId: String?) async throws {}
    func setHiddenPlaylistKinds(serverId: UUID, kinds: Set<PlaylistKind>) async throws {}
    func setPlaylistKindHidden(serverId: UUID, kind: PlaylistKind, isHidden: Bool) async throws {}
    func setAudioMuseConfig(serverId: UUID, urlString: String?, token: String?) async throws {}
    func testConnection() async throws {}
    func testConnection(url: String, username: String, password: String, customHeaders: [String: String]) async throws {}
    func loadPersistedState() async {}
}

@Suite("DownloadService — cancelBatch stops queued songs", .serialized)
@MainActor
struct DownloadServiceCancelBatchTests {

    @Test("cancelBatch removes queued items and they are never started")
    func cancelBatchSkipsQueuedSongs() async throws {
        let gate = QueueGate()

        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("lo-bit-queue-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let queue = DownloadQueue()
        let service = DownloadService(
            serverService: QueueStubServer(gate: gate),
            modelContainer: try ModelContainer.loBit(inMemory: true),
            toastService: ToastService(),
            cacheSettings: CacheSettings(),
            queue: queue,
            baseDirectory: base
        )
        let songs = (0..<6).map { index in
            Song(id: "s\(index)", title: "Song \(index)", album: "Album")
        }
        let batchId = "album-queue-test"
        let run = Task { await service.downloadBatch(songs: songs, serverId: UUID(), batchId: batchId) }

        await gate.waitUntilStarted(atLeast: 3)
        #expect(queue.items.count == 6)
        let activeCount = queue.items.filter { item in
            if case .active = item.state { return true }
            return false
        }.count
        let queuedCount = queue.items.filter { item in
            if case .queued = item.state { return true }
            return false
        }.count
        #expect(activeCount == 3)
        #expect(queuedCount == 3)

        await service.cancelBatch(batchId)
        #expect(queue.items.isEmpty)
        #expect(await service.isDownloadingAlbum(batchId) == false)

        let succeeded = await run.value
        #expect(succeeded == 0)
        // Only the first three (max concurrency) ever reached the server gate.
        #expect(gate.startedCountValue == 3)
    }
}
