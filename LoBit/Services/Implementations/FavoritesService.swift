// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftData
import SwiftSonic
import OSLog

/// One favourite toggle waiting for the server to be reachable again.
/// `FavoriteType` is not Codable, so its raw value is stored instead.
nonisolated struct PendingFavoriteOperation: Codable, Sendable, Equatable {
    nonisolated enum Action: String, Codable, Sendable, Equatable {
        case star
        case unstar
    }

    let action: Action
    let itemType: String
    let itemId: String
    let serverId: String

    init(action: Action, itemType: FavoriteType, itemId: String, serverId: String) {
        self.action = action
        self.itemType = itemType.rawValue
        self.itemId = itemId
        self.serverId = serverId
    }

    var favoriteType: FavoriteType? {
        FavoriteType(rawValue: itemType)
    }

    /// Matches `FavoriteRecord.id`: "{type}:{itemId}".
    var compositeId: String {
        "\(itemType):\(itemId)"
    }

    /// Inserts `operation` into `queue`, removing any earlier operation for the same item on
    /// the same server. A new operation opposite to the queued one cancels both out.
    static func enqueue(
        _ operation: PendingFavoriteOperation,
        into queue: [PendingFavoriteOperation]
    ) -> [PendingFavoriteOperation] {
        let matchesItem: (PendingFavoriteOperation) -> Bool = {
            $0.itemType == operation.itemType
                && $0.itemId == operation.itemId
                && $0.serverId == operation.serverId
        }
        var updated = queue.filter { !matchesItem($0) }
        if let existing = queue.first(where: matchesItem), existing.action != operation.action {
            return updated
        }
        updated.append(operation)
        return updated
    }
}

actor FavoritesService: FavoritesServiceProtocol {
    private let libraryService: any LibraryServiceProtocol
    private nonisolated let serverState: ServerState
    nonisolated let modelContainer: ModelContainer
    private lazy var backgroundContext: ModelContext = ModelContext(modelContainer)
    private nonisolated static let pendingOperationsKey = "favorites.pendingOperations"

    init(libraryService: any LibraryServiceProtocol, serverState: ServerState, modelContainer: ModelContainer) {
        self.libraryService = libraryService
        self.serverState = serverState
        self.modelContainer = modelContainer
    }

    // MARK: - Query

    // Safe: only called from @MainActor views; assumeIsolated matches all real call sites.
    nonisolated func isFavorite(itemType: FavoriteType, itemId: String) -> Bool {
        let compositeId = "\(itemType.rawValue):\(itemId)"
        var descriptor = FetchDescriptor<FavoriteRecord>(
            predicate: #Predicate<FavoriteRecord> { $0.id == compositeId }
        )
        descriptor.fetchLimit = 1
        return MainActor.assumeIsolated {
            (try? modelContainer.mainContext.fetchCount(descriptor)) ?? 0 > 0
        }
    }

    // MARK: - Pending queue

    private func loadPendingOperations() -> [PendingFavoriteOperation] {
        guard let data = UserDefaults.standard.data(forKey: Self.pendingOperationsKey) else { return [] }
        return (try? JSONDecoder().decode([PendingFavoriteOperation].self, from: data)) ?? []
    }

    private func storePendingOperations(_ operations: [PendingFavoriteOperation]) {
        guard !operations.isEmpty else {
            UserDefaults.standard.removeObject(forKey: Self.pendingOperationsKey)
            return
        }
        guard let data = try? JSONEncoder().encode(operations) else { return }
        UserDefaults.standard.set(data, forKey: Self.pendingOperationsKey)
    }

    private func enqueuePendingOperation(_ operation: PendingFavoriteOperation) {
        let queue = loadPendingOperations()
        storePendingOperations(PendingFavoriteOperation.enqueue(operation, into: queue))
    }

    private func clearPendingOperation(for itemType: FavoriteType, itemId: String, serverId: String) {
        let queue = loadPendingOperations()
        let remaining = queue.filter {
            !($0.itemType == itemType.rawValue && $0.itemId == itemId && $0.serverId == serverId)
        }
        if remaining != queue {
            storePendingOperations(remaining)
        }
    }

    private func send(_ operation: PendingFavoriteOperation) async throws {
        guard let itemType = operation.favoriteType else { return }
        switch (operation.action, itemType) {
        case (.star, .song):
            try await libraryService.star(songIds: [operation.itemId], albumIds: [], artistIds: [])
        case (.star, .album):
            try await libraryService.star(songIds: [], albumIds: [operation.itemId], artistIds: [])
        case (.star, .artist):
            try await libraryService.star(songIds: [], albumIds: [], artistIds: [operation.itemId])
        case (.unstar, .song):
            try await libraryService.unstar(songIds: [operation.itemId], albumIds: [], artistIds: [])
        case (.unstar, .album):
            try await libraryService.unstar(songIds: [], albumIds: [operation.itemId], artistIds: [])
        case (.unstar, .artist):
            try await libraryService.unstar(songIds: [], albumIds: [], artistIds: [operation.itemId])
        }
    }

    // MARK: - Star

    func star(itemType: FavoriteType, itemId: String) async throws {
        guard let serverId = await MainActor.run(body: { serverState.activeServer?.id }) else { return }

        let record = FavoriteRecord(itemType: itemType, itemId: itemId, starredDate: Date(), serverId: serverId)
        backgroundContext.insert(record)
        try? backgroundContext.save()

        let operation = PendingFavoriteOperation(
            action: .star,
            itemType: itemType,
            itemId: itemId,
            serverId: serverId.uuidString
        )
        let isOnline = await MainActor.run(body: { serverState.isOnline })
        guard isOnline else {
            enqueuePendingOperation(operation)
            Logger.favorites.info("Starred \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public) offline — queued")
            return
        }

        do {
            try await send(operation)
            clearPendingOperation(for: itemType, itemId: itemId, serverId: serverId.uuidString)
            Logger.favorites.info("Starred \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public)")
        } catch {
            enqueuePendingOperation(operation)
            Logger.favorites.info("Star failed for \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public) — queued: \(error, privacy: .public)")
        }
    }

    // MARK: - Unstar

    func unstar(itemType: FavoriteType, itemId: String) async throws {
        let compositeId = "\(itemType.rawValue):\(itemId)"
        var descriptor = FetchDescriptor<FavoriteRecord>(
            predicate: #Predicate<FavoriteRecord> { $0.id == compositeId }
        )
        descriptor.fetchLimit = 1
        guard let record = try? backgroundContext.fetch(descriptor).first else { return }

        let capturedServerId = record.serverId
        backgroundContext.delete(record)
        try? backgroundContext.save()

        let operation = PendingFavoriteOperation(
            action: .unstar,
            itemType: itemType,
            itemId: itemId,
            serverId: capturedServerId.uuidString
        )
        let isOnline = await MainActor.run(body: { serverState.isOnline })
        guard isOnline else {
            enqueuePendingOperation(operation)
            Logger.favorites.info("Unstarred \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public) offline — queued")
            return
        }

        do {
            try await send(operation)
            clearPendingOperation(for: itemType, itemId: itemId, serverId: capturedServerId.uuidString)
            Logger.favorites.info("Unstarred \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public)")
        } catch {
            enqueuePendingOperation(operation)
            Logger.favorites.info("Unstar failed for \(itemType.rawValue, privacy: .public) \(itemId, privacy: .public) — queued: \(error, privacy: .public)")
        }
    }

    // MARK: - Flush

    func flushPendingOperations() async {
        guard let activeServerId = await MainActor.run(body: { serverState.activeServer?.id.uuidString }) else { return }

        while true {
            let queue = loadPendingOperations()
            guard let operation = queue.first(where: { $0.serverId == activeServerId }) else { return }

            do {
                try await send(operation)
            } catch {
                Logger.favorites.info("Pending favorite flush stopped — will retry: \(error, privacy: .public)")
                return
            }

            // Re-read after the suspension point so operations enqueued meanwhile are kept.
            var updated = loadPendingOperations()
            if let index = updated.firstIndex(of: operation) {
                updated.remove(at: index)
            }
            storePendingOperations(updated)
            Logger.favorites.info("Flushed pending favorite \(operation.action.rawValue, privacy: .public) \(operation.itemType, privacy: .public) \(operation.itemId, privacy: .public)")
        }
    }

    // MARK: - Sync

    func syncFromServer() async throws {
        await flushPendingOperations()

        guard let serverId = await MainActor.run(body: { serverState.activeServer?.id }) else { return }

        let starred = try await libraryService.getStarred2()

        let serverKey = serverId.uuidString
        let pending = loadPendingOperations().filter { $0.serverId == serverKey }
        let pendingStarIds = Set(pending.filter { $0.action == .star }.map { $0.compositeId })
        let pendingUnstarIds = Set(pending.filter { $0.action == .unstar }.map { $0.compositeId })

        let descriptor = FetchDescriptor<FavoriteRecord>(
            predicate: #Predicate<FavoriteRecord> { $0.serverId == serverId }
        )
        let existing = (try? backgroundContext.fetch(descriptor)) ?? []
        let existingIds = Set(existing.map(\.id))

        var newIds = Set<String>()
        var added = 0
        var unchanged = 0

        func upsert(type: FavoriteType, itemId: String) {
            let compositeId = "\(type.rawValue):\(itemId)"
            // A queued unstar must win until it reaches the server.
            guard !pendingUnstarIds.contains(compositeId) else { return }
            newIds.insert(compositeId)
            if existingIds.contains(compositeId) {
                unchanged += 1
            } else {
                backgroundContext.insert(FavoriteRecord(itemType: type, itemId: itemId, starredDate: Date(), serverId: serverId))
                added += 1
            }
        }

        for song in starred.song ?? []     { upsert(type: .song,   itemId: song.id) }
        for album in starred.album ?? []   { upsert(type: .album,  itemId: album.id) }
        for artist in starred.artist ?? [] { upsert(type: .artist, itemId: artist.id) }

        // Keep local records with a queued star until the server confirms them.
        let toRemove = existing.filter { !newIds.contains($0.id) && !pendingStarIds.contains($0.id) }
        toRemove.forEach { backgroundContext.delete($0) }

        try? backgroundContext.save()
        Logger.favorites.info("Favorites synced: \(added, privacy: .public) added, \(toRemove.count, privacy: .public) removed, \(unchanged, privacy: .public) unchanged")
    }
}
