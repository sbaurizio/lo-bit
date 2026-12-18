// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftData
import SwiftSonic
import OSLog

/// Fetches and caches structured lyrics for the active server.
///
/// All persistence uses a private ModelContext created per operation.
/// No UIKit or SwiftUI imports — this actor is platform-agnostic.
actor LyricsService {
    private let serverService: any ServerServiceProtocol
    private let modelContainer: ModelContainer

    init(serverService: any ServerServiceProtocol, modelContainer: ModelContainer) {
        self.serverService = serverService
        self.modelContainer = modelContainer
    }

    // MARK: - Fetch

    /// Returns lyrics for a song. Checks cache first; falls back to network on miss.
    /// On network error, returns cached data if available (offline mode).
    /// Offline with nothing cached throws `LyricsError.notFound`, so the UI shows its
    /// normal "No lyrics available" state instead of a network error.
    func fetchLyrics(forSongId songId: String, serverId: UUID) async throws -> LyricsList {
        if let cached = await cachedLyrics(songId: songId, serverId: serverId) {
            Logger.lyrics.debug("Cache hit — songId=\(songId, privacy: .public)")
            return cached
        }

        try Task.checkCancellation()
        let offline = await isOffline()
        guard !offline else {
            Logger.lyrics.info("Offline and no cached lyrics — songId=\(songId, privacy: .public)")
            throw LyricsError.notFound
        }

        do {
            let client = try await serverService.makeSwiftSonicClient()
            try Task.checkCancellation()
            let capabilities = try await client.loadCapabilities()
            try Task.checkCancellation()
            guard capabilities.supports(.songLyrics) else {
                throw LyricsError.notSupportedByServer
            }
            let list = try await client.getLyricsBySongId(id: songId)
            try Task.checkCancellation()
            guard !list.structuredLyrics.isEmpty else {
                throw LyricsError.notFound
            }
            await persistLyrics(list, songId: songId, serverId: serverId)
            return list
        } catch let error as LyricsError {
            throw error
        } catch let error as CancellationError {
            throw error
        } catch {
            if let cached = await cachedLyrics(songId: songId, serverId: serverId) {
                Logger.lyrics.info("Network error, returning cached lyrics — songId=\(songId, privacy: .public)")
                return cached
            }
            if await isOffline() || isOfflineNetworkError(error) {
                Logger.lyrics.info("Offline after network failure and no cached lyrics — songId=\(songId, privacy: .public)")
                throw LyricsError.notFound
            }
            Logger.lyrics.error("Lyrics fetch failed — songId=\(songId, privacy: .public): \(error, privacy: .public)")
            throw LyricsError.networkError(underlying: error.localizedDescription)
        }
    }

    // MARK: - Prefetch

    /// Best-effort background warm of the lyrics cache for a freshly downloaded track.
    /// Skips songs already cached and never throws: unsupported servers, missing lyrics,
    /// offline state and cancellation are all quiet no-ops.
    func prefetchLyrics(forSongId songId: String, serverId: UUID) async {
        guard !Task.isCancelled else { return }
        if await cachedLyrics(songId: songId, serverId: serverId) != nil {
            Logger.lyrics.debug("Prefetch skipped, already cached — songId=\(songId, privacy: .public)")
            return
        }
        do {
            _ = try await fetchLyrics(forSongId: songId, serverId: serverId)
            Logger.lyrics.debug("Prefetched lyrics — songId=\(songId, privacy: .public)")
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            Logger.lyrics.debug("Prefetch skipped — songId=\(songId, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Language Selection

    /// Picks the best StructuredLyrics set for the given locale and optional user preference.
    ///
    /// Priority:
    /// 1. User-selected `preferred` language — synced variant if available, else unsynced.
    /// 2. System locale language — synced variant if available, else unsynced.
    /// 3. Any synced set, then first available.
    ///
    /// "xxx" is normalised to "und" per OpenSubsonic spec (both mean unspecified language).
    nonisolated func selectBestLanguage(
        from list: LyricsList,
        locale: Locale = .current,
        preferred: String? = nil
    ) -> StructuredLyrics? {
        let entries = list.structuredLyrics
        guard !entries.isEmpty else { return nil }

        func normalized(_ lang: String?) -> String? {
            lang == "xxx" ? "und" : lang
        }

        func best(among candidates: [StructuredLyrics]) -> StructuredLyrics? {
            candidates.first(where: { $0.synced }) ?? candidates.first
        }

        if let preferred {
            let matching = entries.filter { normalized($0.lang) == preferred }
            if let hit = best(among: matching) { return hit }
        }

        let langCode = locale.language.languageCode?.identifier ?? ""
        if !langCode.isEmpty {
            let matching = entries.filter { normalized($0.lang) == langCode }
            if let hit = best(among: matching) { return hit }
        }

        return entries.first(where: { $0.synced }) ?? entries.first
    }

    // MARK: - Private cache

    private func isOffline() async -> Bool {
        await MainActor.run { !serverService.state.isOnline }
    }

    /// Connectivity failures that mean "offline" even when `isOnline` has not flipped yet.
    nonisolated private func isOfflineNetworkError(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return true
        default:
            return false
        }
    }

    private func cachedLyrics(songId: String, serverId: UUID) async -> LyricsList? {
        let key = "\(serverId.uuidString):\(songId)"
        let context = ModelContext(modelContainer)
        let descriptor = FetchDescriptor<CachedLyrics>(
            predicate: #Predicate { $0.compositeKey == key }
        )
        guard let entry = (try? context.fetch(descriptor))?.first else { return nil }
        do {
            let payload = entry.jsonPayload
            return try await MainActor.run { try JSONDecoder().decode(LyricsList.self, from: payload) }
        } catch {
            Logger.lyrics.error("Cache corrupted — key=\(key, privacy: .public): \(error, privacy: .public)")
            return nil
        }
    }

    private func persistLyrics(_ list: LyricsList, songId: String, serverId: UUID) async {
        let data = try? await MainActor.run { try JSONEncoder().encode(list) }
        guard let data else { return }
        let key = "\(serverId.uuidString):\(songId)"
        let context = ModelContext(modelContainer)
        let descriptor = FetchDescriptor<CachedLyrics>(
            predicate: #Predicate { $0.compositeKey == key }
        )
        if let existing = (try? context.fetch(descriptor))?.first {
            context.delete(existing)
        }
        context.insert(CachedLyrics(songId: songId, serverId: serverId, jsonPayload: data))
        try? context.save()
        Logger.lyrics.debug("Persisted lyrics — songId=\(songId, privacy: .public)")
    }
}
