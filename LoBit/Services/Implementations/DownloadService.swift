// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftData
import SwiftSonic
import OSLog

// TODO(v1.x): switch to background URLSession with resume-after-kill support.
// v1 uses foreground URLSession — the user must keep the app open during download.
actor DownloadService: DownloadServiceProtocol {
    private let serverService: any ServerServiceProtocol
    private let modelContainer: ModelContainer
    private let downloadsDirectory: URL
    private let coverArtsDirectory: URL
    private var progressContinuation: AsyncStream<[DownloadProgress]>.Continuation?
    /// In-flight queue items by id.
    private var itemTasks: [UUID: Task<DownloadItemOutcome, Never>] = [:]
    /// "songId::serverId" → queue item id of the currently in-flight task for that song.
    private var inFlightTasks: [String: UUID] = [:]
    /// Original Song DTO per queue item, kept so a failed item can be retried.
    private var songByItemId: [UUID: Song] = [:]
    /// Token of the batch start/run currently owning each batchId; removing it cancels
    /// a batch that has not enqueued its songs yet.
    private var batchTokens: [String: UUID] = [:]
    private var activeAlbumDownloads: Set<String> = []
    private var activePlaylistDownloads: Set<String> = []
    private let queue: DownloadQueue
    private let toastService: ToastService
    private let downloadSession: URLSession
    private let cacheSettings: CacheSettings
    /// Optional: warms the lyrics cache after a track finishes downloading so downloaded
    /// songs keep lyrics offline. Nil in tests and call sites that do not wire it.
    private let lyricsService: LyricsService?

    nonisolated let progressStream: AsyncStream<[DownloadProgress]>

    /// Where downloads and cover art live: `Documents/com.sbaurizio.lobit` in the app.
    ///
    /// Injectable so tests can point at a temporary directory. The real one is shared with
    /// every other suite and with the app host — whose launch-time legacy sweep deletes files
    /// from a detached task — so a test that writes there races rather than measures.
    static func defaultBaseDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.sbaurizio.lobit", isDirectory: true)
    }

    init(
        serverService: any ServerServiceProtocol,
        modelContainer: ModelContainer,
        toastService: ToastService,
        cacheSettings: CacheSettings,
        queue: DownloadQueue,
        baseDirectory: URL? = nil,
        lyricsService: LyricsService? = nil
    ) {
        self.serverService = serverService
        self.modelContainer = modelContainer
        self.toastService = toastService
        self.cacheSettings = cacheSettings
        self.queue = queue
        self.lyricsService = lyricsService

        let sessionConfig = URLSessionConfiguration.default
        // Stall detector only: the maximum gap between two bytes. A download that keeps
        // receiving data is never interrupted by this.
        sessionConfig.timeoutIntervalForRequest = 30
        // timeoutIntervalForResource is deliberately left at the system default. It is a
        // deadline for the WHOLE transfer, not an idle timer, so the 30s it used to carry
        // failed any download that took longer than half a minute no matter how healthy the
        // connection was — which is every sufficiently long track.
        self.downloadSession = URLSession(configuration: sessionConfig)

        let base = baseDirectory ?? Self.defaultBaseDirectory()
        self.downloadsDirectory = base.appendingPathComponent("downloads", isDirectory: true)
        self.coverArtsDirectory = base.appendingPathComponent("coverarts", isDirectory: true)

        // AsyncStream.init closure is called synchronously — cont is guaranteed set before init returns.
        var cont: AsyncStream<[DownloadProgress]>.Continuation!
        progressStream = AsyncStream<[DownloadProgress]> { cont = $0 }
        progressContinuation = cont
    }

    // MARK: - Lookup

    func downloadedURL(forSongId songId: String, serverId: UUID) async -> URL? {
        let entry: (filePath: String, fileSize: Int64)? = await MainActor.run {
            let context = ModelContext(modelContainer)
            let predicate = #Predicate<DownloadedTrack> { $0.songId == songId }
            let tracks = (try? context.fetch(FetchDescriptor(predicate: predicate))) ?? []
            return tracks.first(where: { $0.serverId == serverId }).map { ($0.filePath, $0.fileSize) }
        }
        guard let entry else { return nil }
        let url = downloadsDirectory.appendingPathComponent(entry.filePath)
        // A missing, empty, or size-mismatched file must fall through to cache/stream —
        // never hand a broken local file to the player. The file is NOT deleted here
        // (permanent downloads are user data); the record's size 0 means a legacy entry
        // whose size read failed at write time, where only non-emptiness can be checked.
        let diskSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        guard diskSize > 0, entry.fileSize == 0 || diskSize == entry.fileSize else {
            Logger.download.warning("Downloaded track record exists but file missing or invalid (disk \(diskSize) bytes, record \(entry.fileSize)): \(entry.filePath, privacy: .public)")
            return nil
        }
        // Opus downloads whose re-wrap into CAF failed in older versions were kept as Ogg, which
        // the player cannot open. Stream those instead (the server transcodes Opus streams).
        let ext = url.pathExtension.lowercased()
        if ext == "opus" || (ext == "ogg" && AudioContainer.isOggOpus(atPath: url.path)) {
            Logger.download.warning("Downloaded Opus kept in Ogg cannot be played on device, streaming instead: \(entry.filePath, privacy: .public)")
            return nil
        }
        return url
    }

    func isDownloaded(songId: String, serverId: UUID) async -> Bool {
        await downloadedURL(forSongId: songId, serverId: serverId) != nil
    }

    /// Every downloaded song id for one server. Callers use the result purely as a membership
    /// set, so the fetch narrows to the one server in SQL and to the one property it reads —
    /// fetching every row of every server and filtering in memory made this scale with the
    /// whole store rather than with the server being asked about.
    ///
    /// Runs on this actor rather than the main one. The context is created and consumed here,
    /// so no `ModelContext` or `DownloadedTrack` crosses an isolation boundary — only the
    /// `Set<String>`. Nothing is lost by leaving the main actor: a context built from the
    /// container reads the store, so it never saw `mainContext`'s unsaved changes anyway, and
    /// every `DownloadedTrack` write is saved before it returns (insert at `download`, delete
    /// at `remove`).
    func downloadedSongIds(serverId: UUID) async -> Set<String> {
        let context = ModelContext(modelContainer)
        var descriptor = FetchDescriptor<DownloadedTrack>(
            predicate: #Predicate<DownloadedTrack> { $0.serverId == serverId }
        )
        descriptor.propertiesToFetch = [\.songId]
        let tracks = (try? context.fetch(descriptor)) ?? []
        return Set(tracks.map(\.songId))
    }

    func localCoverArtURL(forId coverArtId: String) async -> URL? {
        let url = coverArtsDirectory.appendingPathComponent(coverArtId)
        let exists = FileManager.default.fileExists(atPath: url.path)
        Logger.download.debug("localCoverArtURL id='\(coverArtId, privacy: .public)' path='\(url.path, privacy: .public)' exists=\(exists)")
        return exists ? url : nil
    }

    func persistCover(_ data: Data, forId coverArtId: String) async {
        let url = coverArtsDirectory.appendingPathComponent(coverArtId)
        Logger.download.debug("persistCover id='\(coverArtId, privacy: .public)' path='\(url.path, privacy: .public)' bytes=\(data.count, privacy: .public)")
        do {
            try FileManager.default.createDirectory(at: coverArtsDirectory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            Logger.download.debug("Failed to persist cover '\(coverArtId, privacy: .public)': \(error, privacy: .public)")
        }
    }

    func removeCover(forId coverArtId: String) async {
        let url = coverArtsDirectory.appendingPathComponent(coverArtId)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Logger.download.debug("Failed to remove cover '\(coverArtId, privacy: .public)': \(error, privacy: .public)")
        }
    }

    /// Whether a file in the cover directory is re-fetchable streaming cache (`{id}@thumb`,
    /// `{id}@hero`) rather than a cover captured alongside an offline download (bare `{id}`).
    ///
    /// The two caches share one directory and the `@` is the only thing telling them apart, so
    /// both the clear and the garbage collector read the split from here rather than each
    /// spelling it out with the opposite sense.
    /// True when "OpusHead" appears in the first 64 KB: an Ogg Opus stream behind a tag block.
    nonisolated static func containsOpusHead(atPath path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        guard let prefix = try? handle.read(upToCount: 65_536) else { return false }
        return prefix.range(of: Data("OpusHead".utf8)) != nil
    }

    nonisolated static func isStreamingCoverFile(_ filename: String) -> Bool {
        filename.contains("@")
    }

    /// Deletes only the re-fetchable tier files (`{id}@thumb`, `{id}@hero`) from the cover
    /// directory, and returns how many went.
    ///
    /// Both cover caches share this one directory and are told apart solely by the `@` in the
    /// filename. The bare `{id}` files are the covers captured alongside offline downloads —
    /// `CoverArtView`'s last offline fallback and the widget's preferred source — and nothing
    /// re-creates them short of downloading the tracks again, so clearing must never touch
    /// them. This is the exact complement of `garbageCollectOrphanedCovers`, which skips the
    /// tier files for the same reason in reverse.
    @discardableResult
    func clearStreamingCovers() async -> Int {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: coverArtsDirectory, includingPropertiesForKeys: nil) else {
            return 0
        }
        var deletedCount = 0
        for fileURL in entries where Self.isStreamingCoverFile(fileURL.lastPathComponent) {
            do {
                try fm.removeItem(at: fileURL)
                deletedCount += 1
            } catch {
                Logger.download.warning("Failed to remove cached cover '\(fileURL.lastPathComponent, privacy: .public)': \(error, privacy: .public)")
            }
        }
        Logger.download.info("Cleared \(deletedCount) cached cover file(s); offline download covers left in place.")
        return deletedCount
    }

    /// Re-fetches the offline covers named in `referencedIds` that are missing from disk, and
    /// returns how many were repaired.
    ///
    /// These are the bare `{id}` files saved beside a download — `CoverArtView`'s last offline
    /// fallback and the widget's preferred source. Only a download writes them, so once one is
    /// gone nothing restores it short of downloading the tracks again; a shipped sweep deleted
    /// them wholesale for a time, and this repairs that.
    ///
    /// Bounded on purpose: three at a time, every failure swallowed per cover, and no retry —
    /// it is a background repair, not something the user is waiting on. `_downloadCoverArt`
    /// skips ids already on disk, so a repaired library costs one file check per id.
    @discardableResult
    func healMissingCovers(referencedIds: Set<String>) async -> Int {
        let missing = referencedIds.filter {
            !FileManager.default.fileExists(atPath: coverArtsDirectory.appendingPathComponent($0).path)
        }
        guard !missing.isEmpty else { return 0 }

        let repaired = await withTaskGroup(of: Bool.self) { group -> Int in
            var running = 0
            var healed = 0
            var pending = Array(missing)

            func addNext() {
                guard let id = pending.popLast() else { return }
                running += 1
                group.addTask { [weak self] in
                    guard let self else { return false }
                    do {
                        try await self._downloadCoverArt(id: id)
                        return true
                    } catch {
                        return false
                    }
                }
            }

            for _ in 0..<min(3, pending.count) { addNext() }
            while running > 0, let didHeal = await group.next() {
                running -= 1
                if didHeal { healed += 1 }
                addNext()
            }
            return healed
        }

        Logger.artworkCache.info("[HEAL] Restored \(repaired) of \(missing.count) missing offline cover(s).")
        return repaired
    }

    @discardableResult
    func garbageCollectOrphanedCovers(referencedIds: Set<String>) async -> Int {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: coverArtsDirectory, includingPropertiesForKeys: nil) else {
            return 0
        }
        var deletedCount = 0
        for fileURL in entries {
            let filename = fileURL.lastPathComponent
            // Skip tier-suffixed files (id@thumb, id@hero) — those are streaming cache
            // managed by ArtworkImageCache's own eviction, not offline-download GC.
            guard !Self.isStreamingCoverFile(filename) else { continue }
            let coverArtId = filename
            if !referencedIds.contains(coverArtId) {
                do {
                    try fm.removeItem(at: fileURL)
                } catch {
                    Logger.download.debug("DownloadService: garbageCollect removeItem failed — \(error)")
                }
                deletedCount += 1
            }
        }
        if deletedCount > 0 {
            Logger.download.info("Garbage collected \(deletedCount) orphaned cover(s).")
        }
        return deletedCount
    }

    func localAlbumData(albumId: String, serverId: UUID) async -> LocalAlbumData? {
        await MainActor.run {
            let context = ModelContext(modelContainer)
            // Tracks are the primary source — present whether the album was downloaded
            // directly or via a playlist download that never created a DownloadedAlbum record.
            // Filtered in the fetch, not in memory: this now runs on every album open, online
            // included, and a whole-table read per screen scales with the size of the library.
            let aid = albumId
            let sid = serverId
            let descriptor = FetchDescriptor<DownloadedTrack>(
                predicate: #Predicate { $0.albumId == aid && $0.serverId == sid }
            )
            let albumTracks = ((try? context.fetch(descriptor)) ?? [])
                .sorted { ($0.trackNumber ?? Int.max) < ($1.trackNumber ?? Int.max) }
            guard !albumTracks.isEmpty else { return nil }
            let first = albumTracks[0]
            // DownloadedAlbum record may exist for richer metadata (direct album downloads).
            let allAlbums = (try? context.fetch(FetchDescriptor<DownloadedAlbum>())) ?? []
            let albumRecord = allAlbums.first(where: { $0.albumId == albumId && $0.serverId == serverId })
            let songs = albumTracks.map { DisplayableSong(from: $0) }
            return LocalAlbumData(
                albumId: albumId,
                albumName: albumRecord?.name ?? first.album ?? albumId,
                artistName: albumRecord?.artist ?? first.artist,
                coverArtId: albumRecord?.coverArtId ?? first.coverArtId,
                songs: songs
            )
        }
    }

    func localArtistData(artistId: String, artistName: String?, serverId: UUID) async -> LocalArtistData? {
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let allTracks = ((try? context.fetch(FetchDescriptor<DownloadedTrack>())) ?? [])
                .filter { $0.serverId == serverId }
            // Match on artistId first; fall back to the name only for tracks whose server omitted the id,
            // so a correctly-tagged track is never pulled in by a namesake.
            let artistTracks = allTracks.filter { track in
                if let id = track.artistId { return id == artistId }
                guard let artistName, let trackArtist = track.artist else { return false }
                return trackArtist.localizedCaseInsensitiveCompare(artistName) == .orderedSame
            }
            guard !artistTracks.isEmpty else { return nil }

            let allAlbums = ((try? context.fetch(FetchDescriptor<DownloadedAlbum>())) ?? [])
                .filter { $0.serverId == serverId }
            // Tracks with no albumId can't be grouped — they still play from `tracks` below.
            let byAlbum = Dictionary(grouping: artistTracks.filter { $0.albumId != nil }) { $0.albumId! }
            let albums = byAlbum
                .map { albumId, tracks -> LocalAlbumData in
                    let ordered = tracks.sorted { ($0.trackNumber ?? Int.max) < ($1.trackNumber ?? Int.max) }
                    let first = ordered[0]
                    let record = allAlbums.first { $0.albumId == albumId }
                    return LocalAlbumData(
                        albumId: albumId,
                        albumName: record?.name ?? first.album ?? albumId,
                        artistName: record?.artist ?? first.artist,
                        coverArtId: record?.coverArtId ?? first.coverArtId,
                        songs: ordered.map { DisplayableSong(from: $0) }
                    )
                }
                .sorted { $0.albumName.localizedCaseInsensitiveCompare($1.albumName) == .orderedAscending }

            return LocalArtistData(
                artistId: artistId,
                artistName: artistName ?? artistTracks[0].artist ?? artistId,
                coverArtId: albums.first?.coverArtId ?? artistTracks[0].coverArtId,
                albums: albums,
                tracks: albums.flatMap(\.songs)
            )
        }
    }

    func localPlaylistData(playlistId: String, serverId: UUID) async -> LocalPlaylistData? {
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let allPlaylists = (try? context.fetch(FetchDescriptor<DownloadedPlaylist>())) ?? []
            guard let playlist = allPlaylists.first(where: { $0.playlistId == playlistId && $0.serverId == serverId }) else { return nil }
            // serverId-scoped lookup table — O(1) per id and avoids matching a track that was
            // re-downloaded under a different server with a colliding songId.
            let tracksBySongId = Dictionary(
                (((try? context.fetch(FetchDescriptor<DownloadedTrack>())) ?? [])
                    .filter { $0.serverId == serverId })
                    .map { ($0.songId, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let songs = playlist.songIds.compactMap { tracksBySongId[$0] }.map { DisplayableSong(from: $0) }
            return LocalPlaylistData(playlistId: playlist.playlistId, name: playlist.name, coverArtId: playlist.coverArtId, songs: songs)
        }
    }

    func backfillPlaylistSongIds(playlistId: String, serverId: UUID, orderedSongIds: [String]) async {
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let playlists = (try? context.fetch(FetchDescriptor<DownloadedPlaylist>())) ?? []
            // Only repair records that are actually missing their order. DownloadedTrack carries
            // no playlist link, so membership cannot be recovered from disk alone — the order must
            // come from the authoritative API list, intersected with what is actually downloaded.
            guard let record = playlists.first(where: { $0.playlistId == playlistId && $0.serverId == serverId }),
                  record.songIds.isEmpty else { return }
            let downloaded = Set(
                (((try? context.fetch(FetchDescriptor<DownloadedTrack>())) ?? [])
                    .filter { $0.serverId == serverId })
                    .map(\.songId)
            )
            let repaired = orderedSongIds.filter { downloaded.contains($0) }
            guard !repaired.isEmpty else { return }
            record.songIds = repaired
            do {
                try context.save()
                Logger.download.info("Back-filled \(repaired.count, privacy: .public) songId(s) for playlist '\(playlistId, privacy: .public)'")
            } catch {
                Logger.download.debug("DownloadService: songIds back-fill save failed — \(error)")
            }
        }
    }

    // MARK: - Single track download

    func download(song: Song, serverId: UUID) async throws {
        guard await !isDownloaded(songId: song.id, serverId: serverId) else {
            Logger.download.debug("Song '\(song.id, privacy: .public)' already downloaded — skipping.")
            return
        }

        let key = taskKey(songId: song.id, serverId: serverId)
        // If already in-flight, do nothing — caller can observe progressStream.
        guard inFlightTasks[key] == nil else { return }

        let format = await currentDownloadFormat()
        let entries = await enqueueBatch(songs: [song], serverId: serverId, format: format, batchId: nil)
        guard let entry = entries.first else { return }
        switch await startItem(entry, serverId: serverId) {
        case .completed, .duplicate, .cancelled:
            return
        case .failed(let message):
            throw DownloadItemError(songId: song.id, message: message)
        }
    }

    private func _downloadSong(
        _ song: Song,
        serverId: UUID,
        format: DownloadFormat,
        itemId: UUID,
        forceServerTranscode: Bool = false
    ) async throws {
        try Task.checkCancellation()
        let creds = try await serverService.activeCredentials()
        let client = try await serverService.makeSwiftSonicClient()
        try Task.checkCancellation()
        // `format` was snapshotted once when the batch was enqueued, so a mid-batch Settings
        // change cannot alter tracks already queued. `.original` maps to Subsonic `format=raw`
        // (no transcode); the other cases force a transcode via format + maxBitRate.
        var requestedFormat = format.subsonicFormat
        var requestedMaxBitRate = format.subsonicMaxBitRate
        if case .original = format, PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: song.suffix) {
            requestedFormat = PlaybackCodecSupport.fallbackFormat
            requestedMaxBitRate = PlaybackCodecSupport.fallbackMaxBitRate
            Logger.download.info("Downloading '\(song.id, privacy: .public)' with server transcode (\(PlaybackCodecSupport.fallbackFormat, privacy: .public) @ \(PlaybackCodecSupport.fallbackMaxBitRate) kbps): suffix '\(song.suffix ?? "nil", privacy: .public)' cannot be decoded as original")
        }
        if forceServerTranscode {
            requestedFormat = PlaybackCodecSupport.fallbackFormat
            requestedMaxBitRate = PlaybackCodecSupport.fallbackMaxBitRate
        }
        guard let streamURL = client.streamURL(
            id: song.id,
            maxBitRate: requestedMaxBitRate,
            format: requestedFormat
        ) else {
            throw LoBitError.mediaNotFound(songId: song.id)
        }

        var request = URLRequest(url: streamURL)
        for (k, v) in creds.customHeaders { request.setValue(v, forHTTPHeaderField: k) }

        emit(progress: DownloadProgress(songId: song.id, serverId: serverId, progress: 0, totalBytes: nil, receivedBytes: 0))

        try Task.checkCancellation()
        let progressObserver = DownloadProgressObserver(itemId: itemId, queue: queue)
        let (tempURL, response) = try await downloadSession.download(for: request, delegate: progressObserver)
        withExtendedLifetime(progressObserver) {}
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            struct HTTPError: Error & Sendable { let statusCode: Int }
            throw LoBitError.downloadFailed(songId: song.id, underlying: HTTPError(statusCode: code))
        }

        // Never save a poisoned payload as a permanent download (Subsonic error-as-200
        // envelope, empty or truncated body) — unlike the cache it is never evicted,
        // so a broken file would play as silence forever.
        do {
            try AudioResponseValidator.validate(fileAt: tempURL, response: response, songId: song.id, logger: Logger.download)
        } catch {
            throw LoBitError.downloadFailed(songId: song.id, underlying: error)
        }

        let mimeType = response.mimeType ?? "audio/mpeg"
        // Name the file after what it IS, not what the server says it is. Navidrome has been observed
        // declaring suffix "m4a" while sending FLAC bytes; the extension is what the playback engine
        // picks its parser from, so the wrong one makes a healthy file unplayable — it goes to the m4a
        // parser, which finds no ftyp and reports end-of-track instantly.
        // Falls back to the server-declared suffix (then the MIME subtype) when the bytes match nothing
        // known. audio/mpeg → "mpeg", which AVPlayer maps to a video UTI, hence the suffix preference.
        let sniffed = AudioContainer.sniff(atPath: tempURL.path)
        if let sniffed, let declared = song.suffix?.lowercased(), sniffed.rawValue != declared {
            Logger.download.warning("Container mismatch for '\(song.id, privacy: .public)': server declared '\(declared, privacy: .public)', bytes are \(sniffed.rawValue, privacy: .public) — naming the file after the bytes")
        }
        let ext = sniffed?.rawValue ?? song.suffix ?? mimeType.split(separator: "/").last.map(String.init) ?? "bin"
        var relativePath = "\(serverId.uuidString)/\(song.id).\(ext)"
        var fileURL = downloadsDirectory.appendingPathComponent(relativePath)

        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: fileURL)

        // Faststart-remux non-faststart m4a in place so AudioStreaming can play it offline
        // (lossless passthrough; no-op for every other format). MUST run before the fileSize
        // read below so DownloadedTrack.fileSize matches the on-disk (remuxed) file — otherwise
        // downloadedURL's size-validity guard would reject the remuxed file as a mismatch.
        // Logged for every outcome, not just .remuxed: knowing the remuxer ran and decided to do
        // nothing is what distinguishes "the file was already fine" from "the remuxer never fired".
        let remuxOutcome = await AudioFaststartRemuxer().remuxToFaststartIfNeeded(at: fileURL, container: sniffed?.rawValue)
        Logger.download.info("Remux outcome v\(AudioFaststartRemuxer.diagnosticsVersion) for '\(song.id, privacy: .public)' (suffix: \(song.suffix ?? "nil", privacy: .public)): \(String(describing: remuxOutcome), privacy: .public)")

        // Ogg Opus is not parsed by AudioStreaming in its Ogg container, but AudioToolbox
        // decodes Opus from CAF. Re-wrap the packets losslessly (off the main actor: this
        // actor is not MainActor-isolated) and switch the stored path to the .caf sibling.
        // Also try when the server calls it Opus but the bytes did not sniff as Ogg (a tag block
        // before the first page): the remuxer finds the first page itself and checks OpusHead.
        let declaredOpus = PlaybackCodecSupport.oggOpusSuffixes.contains(song.suffix?.lowercased() ?? "")
        if (sniffed == .ogg && AudioContainer.isOggOpus(atPath: fileURL.path))
            || (declaredOpus && sniffed != .ogg && Self.containsOpusHead(atPath: fileURL.path)) {
            let cafRelativePath = (relativePath as NSString).deletingPathExtension + ".caf"
            let cafURL = downloadsDirectory.appendingPathComponent(cafRelativePath)
            switch OggOpusRemuxer().remuxToCAF(inputURL: fileURL, outputURL: cafURL) {
            case .success:
                do {
                    try FileManager.default.removeItem(at: fileURL)
                } catch {
                    Logger.download.warning("Ogg Opus remuxed to CAF for '\(song.id, privacy: .public)' but removing .ogg failed: \(error, privacy: .public)")
                }
                relativePath = cafRelativePath
                fileURL = cafURL
                Logger.download.info("Ogg Opus re-wrapped to CAF for '\(song.id, privacy: .public)': '\(cafRelativePath, privacy: .public)'")
            case .failure(let error):
                try? FileManager.default.removeItem(at: cafURL)
                // The Ogg file cannot be played on device: never keep it as a download. Fetch the
                // song again as a server transcode, which always plays.
                try? FileManager.default.removeItem(at: fileURL)
                guard !forceServerTranscode else {
                    throw LoBitError.downloadFailed(songId: song.id, underlying: error)
                }
                Logger.download.warning("Ogg Opus remux failed for '\(song.id, privacy: .public)' — downloading a server transcode instead: \(String(describing: error), privacy: .public)")
                try await _downloadSong(song, serverId: serverId, format: format, itemId: itemId, forceServerTranscode: true)
                return
            }
        }

        // Capture only Sendable values for the MainActor closure.
        let songId = song.id
        let albumId = song.albumId
        let artistId = song.artistId
        let title = song.title
        let artist = song.artist
        let album = song.album
        let genre = song.genres?.first?.name ?? song.genre
        let track = song.track
        let duration = song.duration
        let coverArtId = song.coverArt
        let suffix = song.suffix
        let storedRelativePath = relativePath
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
        let rgTrackGain    = song.replayGain?.trackGain
        let rgTrackPeak    = song.replayGain?.trackPeak
        let rgAlbumGain    = song.replayGain?.albumGain
        let rgAlbumPeak    = song.replayGain?.albumPeak
        let rgBaseGain     = song.replayGain?.baseGain
        let rgFallbackGain = song.replayGain?.fallbackGain

        // Best-effort: persist cover art so it's available offline (compilations, playlist tracks).
        // song.coverArt may differ from album.coverArt on some servers — download it per track.
        // _downloadCoverArt is idempotent (physical file check), so no redundant network hit
        // when all tracks in a standard album share the same coverArtId.
        if let cid = coverArtId {
            do {
                try await _downloadCoverArt(id: cid)
            } catch {
                Logger.download.error("Cover art download failed for song '\(songId, privacy: .public)' (coverArtId: \(cid, privacy: .public)): \(error, privacy: .public)")
            }
        }

        await MainActor.run {
            let record = DownloadedTrack(
                songId: songId,
                serverId: serverId,
                albumId: albumId,
                filePath: storedRelativePath,
                fileSize: fileSize,
                mimeType: mimeType,
                title: title,
                artist: artist,
                artistId: artistId,
                album: album,
                trackNumber: track,
                durationSeconds: duration,
                coverArtId: coverArtId,
                suffix: suffix,
                genre: genre,
                replayGainTrackGain: rgTrackGain,
                replayGainTrackPeak: rgTrackPeak,
                replayGainAlbumGain: rgAlbumGain,
                replayGainAlbumPeak: rgAlbumPeak,
                replayGainBaseGain: rgBaseGain,
                replayGainFallbackGain: rgFallbackGain
            )
            modelContainer.mainContext.insert(record)
            do {
                try modelContainer.mainContext.save()
            } catch {
                Logger.download.error("DownloadService: track record save failed for '\(songId, privacy: .public)' — \(error)")
            }
        }

        emit(progress: DownloadProgress(songId: song.id, serverId: serverId, progress: 1.0, totalBytes: fileSize, receivedBytes: fileSize))
        Logger.download.info("Downloaded '\(song.id, privacy: .public)' (\(fileSize) bytes)")

        // Best-effort background prefetch so the downloaded track's lyrics stay available offline.
        // Unstructured and unawaited: its failure or cancellation can never fail or slow the download.
        if let lyricsService, !Task.isCancelled {
            Task { await lyricsService.prefetchLyrics(forSongId: songId, serverId: serverId) }
        }
    }

    // MARK: - Album download

    func download(album: AlbumID3, serverId: UUID) async throws {
        guard let songs = album.song else { return }
        let aid = album.id
        let token = UUID()
        activeAlbumDownloads.insert(aid)
        batchTokens[aid] = token
        defer {
            if batchTokens[aid] == token {
                batchTokens.removeValue(forKey: aid)
                activeAlbumDownloads.remove(aid)
            }
        }
        let total = songs.count

        let format = await currentDownloadFormat()
        let (pendingSongs, alreadyDownloaded) = await pendingBatchSongs(songs, serverId: serverId)
        // Cancelled before its songs were even queued.
        guard batchTokens[aid] == token else { return }
        let entries = await enqueueBatch(songs: pendingSongs, serverId: serverId, format: format, batchId: aid)
        let completed = await runBatch(entries, serverId: serverId)
        let succeeded = alreadyDownloaded + completed

        var localCoverPath: String? = nil
        if let coverArtId = album.coverArt {
            do {
                try await _downloadCoverArt(id: coverArtId)
                localCoverPath = coverArtId
            } catch {
                Logger.download.error("Cover art download failed for album '\(album.id, privacy: .public)' (coverArtId: \(coverArtId, privacy: .public)): \(error, privacy: .public)")
            }
        }

        let albumId = album.id
        let albumName = album.name
        let albumArtist = album.artist
        let coverArt = album.coverArt
        let tracksSucceeded = succeeded
        let totalTracks = total
        let coverPath = localCoverPath

        await MainActor.run {
            let context = ModelContext(modelContainer)
            let existing = (try? context.fetch(FetchDescriptor<DownloadedAlbum>()))?
                .first(where: { $0.albumId == albumId && $0.serverId == serverId })

            if let existing {
                existing.tracksCount = tracksSucceeded
                existing.totalTracksCount = totalTracks
                existing.downloadedAt = Date()
                if let coverPath { existing.localCoverArtPath = coverPath }
            } else {
                let record = DownloadedAlbum(
                    albumId: albumId,
                    serverId: serverId,
                    name: albumName,
                    artist: albumArtist,
                    tracksCount: tracksSucceeded,
                    totalTracksCount: totalTracks,
                    coverArtId: coverArt,
                    localCoverArtPath: coverPath
                )
                context.insert(record)
            }
            do {
                try context.save()
            } catch {
                Logger.download.debug("DownloadService: album record save failed — \(error)")
            }
        }
        Logger.download.info("Album '\(album.id, privacy: .public)': \(succeeded)/\(total) tracks downloaded.")
        if succeeded == total {
            await toastService.showSuccess(String(localized: "\(album.name) downloaded"))
        } else {
            await toastService.showError(String(localized: "Download failed"))
        }
    }

    // MARK: - Playlist download

    func download(playlist: PlaylistWithSongs, serverId: UUID) async throws {
        let songs = playlist.entry ?? []
        let total = songs.count
        let pid = playlist.id
        let token = UUID()
        activePlaylistDownloads.insert(pid)
        batchTokens[pid] = token
        defer {
            if batchTokens[pid] == token {
                batchTokens.removeValue(forKey: pid)
                activePlaylistDownloads.remove(pid)
            }
        }

        let format = await currentDownloadFormat()
        let (pendingSongs, _) = await pendingBatchSongs(songs, serverId: serverId)
        // Cancelled before its songs were even queued.
        guard batchTokens[pid] == token else { return }
        let entries = await enqueueBatch(songs: pendingSongs, serverId: serverId, format: format, batchId: pid)
        _ = await runBatch(entries, serverId: serverId)

        let downloadedIds = await downloadedSongIds(serverId: serverId)
        let succeededIds = songs.filter { downloadedIds.contains($0.id) }.map(\.id)

        var localCoverPath: String? = nil
        if let coverArtId = playlist.coverArt {
            do {
                try await _downloadCoverArt(id: coverArtId)
                localCoverPath = coverArtId
            } catch {
                Logger.download.error("Cover art download failed for playlist '\(playlist.id, privacy: .public)' (coverArtId: \(coverArtId, privacy: .public)): \(error, privacy: .public)")
            }
        }

        let playlistId = playlist.id
        let playlistName = playlist.name
        let comment = playlist.comment
        let coverArt = playlist.coverArt
        let tracksSucceeded = succeededIds.count
        let totalTracks = total
        let ids = succeededIds
        let coverPath = localCoverPath

        await MainActor.run {
            let context = ModelContext(modelContainer)
            let existing = (try? context.fetch(FetchDescriptor<DownloadedPlaylist>()))?
                .first(where: { $0.playlistId == playlistId && $0.serverId == serverId })

            if let existing {
                existing.tracksCount = tracksSucceeded
                existing.totalTracksCount = totalTracks
                existing.downloadedAt = Date()
                existing.songIds = ids
                if let coverPath { existing.localCoverArtPath = coverPath }
            } else {
                let record = DownloadedPlaylist(
                    playlistId: playlistId,
                    serverId: serverId,
                    name: playlistName,
                    comment: comment,
                    tracksCount: tracksSucceeded,
                    totalTracksCount: totalTracks,
                    coverArtId: coverArt,
                    localCoverArtPath: coverPath,
                    songIds: ids
                )
                context.insert(record)
            }
            do {
                try context.save()
            } catch {
                Logger.download.debug("DownloadService: playlist record save failed — \(error)")
            }
        }
        Logger.download.info("Playlist '\(playlist.id, privacy: .public)': \(tracksSucceeded)/\(total) tracks downloaded.")
        if tracksSucceeded == totalTracks {
            await toastService.showSuccess(String(localized: "\(playlist.name) downloaded"))
        } else {
            await toastService.showError(String(localized: "Download failed"))
        }
    }

    // MARK: - Batch download

    @discardableResult
    func downloadBatch(songs: [Song], serverId: UUID, batchId: String) async -> Int {
        guard !songs.isEmpty else { return 0 }
        let token = UUID()
        batchTokens[batchId] = token
        defer {
            if batchTokens[batchId] == token {
                batchTokens.removeValue(forKey: batchId)
            }
        }
        let format = await currentDownloadFormat()
        let (pendingSongs, alreadyDownloaded) = await pendingBatchSongs(songs, serverId: serverId)
        // Cancelled before its songs were even queued.
        guard batchTokens[batchId] == token else { return 0 }
        let entries = await enqueueBatch(songs: pendingSongs, serverId: serverId, format: format, batchId: batchId)
        let completed = await runBatch(entries, serverId: serverId)
        return alreadyDownloaded + completed
    }

    func isDownloading(songId: String, serverId: UUID) async -> Bool {
        inFlightTasks[taskKey(songId: songId, serverId: serverId)] != nil
    }

    func isDownloadingAlbum(_ albumId: String) async -> Bool {
        activeAlbumDownloads.contains(albumId)
    }

    func isDownloadingPlaylist(_ playlistId: String) async -> Bool {
        activePlaylistDownloads.contains(playlistId)
    }

    // MARK: - Cancel

    func cancelDownload(songId: String, serverId: UUID) async {
        let matchingIds: [UUID] = await MainActor.run {
            let ids = queue.items
                .filter { $0.songId == songId && $0.serverId == serverId }
                .map(\.id)
            for id in ids { queue.remove(id: id) }
            return ids
        }
        for id in matchingIds {
            cancelQueuedItem(id: id)
        }
        // Defensive: cancel an in-flight task even if its queue item was already gone.
        let key = taskKey(songId: songId, serverId: serverId)
        if matchingIds.isEmpty, let itemId = inFlightTasks[key] {
            itemTasks[itemId]?.cancel()
            itemTasks.removeValue(forKey: itemId)
            inFlightTasks.removeValue(forKey: key)
            songByItemId.removeValue(forKey: itemId)
        } else if let itemId = inFlightTasks[key] {
            inFlightTasks.removeValue(forKey: key)
            songByItemId.removeValue(forKey: itemId)
        }
    }

    func cancel(itemId: UUID) async {
        let exists = await MainActor.run { queue.contains(id: itemId) }
        guard exists else { return }
        await MainActor.run { queue.remove(id: itemId) }
        cancelQueuedItem(id: itemId)
    }

    func cancelBatch(_ batchId: String) async {
        batchTokens.removeValue(forKey: batchId)
        activeAlbumDownloads.remove(batchId)
        activePlaylistDownloads.remove(batchId)
        let matchingIds: [UUID] = await MainActor.run {
            let ids = queue.items
                .filter { $0.batchId == batchId }
                .map(\.id)
            for id in ids { queue.remove(id: id) }
            return ids
        }
        for id in matchingIds {
            cancelQueuedItem(id: id)
        }
    }

    func cancelAll() async {
        batchTokens.removeAll()
        activeAlbumDownloads.removeAll()
        activePlaylistDownloads.removeAll()
        let matchingIds: [UUID] = await MainActor.run {
            let ids = queue.items.map(\.id)
            for id in ids { queue.remove(id: id) }
            return ids
        }
        for id in matchingIds {
            cancelQueuedItem(id: id)
        }
        for (_, task) in itemTasks { task.cancel() }
        itemTasks.removeAll()
        inFlightTasks.removeAll()
        songByItemId.removeAll()
    }

    func retry(itemId: UUID) async {
        guard let item = await MainActor.run(body: { queue.item(id: itemId) }) else { return }
        guard case .failed = item.state else { return }
        guard let song = songByItemId[itemId] else {
            await MainActor.run { queue.remove(id: itemId) }
            return
        }
        let newItem = DownloadQueueItem(
            id: itemId,
            songId: item.songId,
            serverId: item.serverId,
            title: item.title,
            artist: item.artist,
            album: item.album,
            coverArtId: item.coverArtId,
            format: item.format,
            batchId: UUID().uuidString,
            state: .queued
        )
        songByItemId[itemId] = song
        await MainActor.run {
            queue.remove(id: itemId)
            _ = queue.enqueue([newItem])
        }
        let entry = DownloadBatchEntry(item: newItem, song: song, format: item.format)
        _ = await startItem(entry, serverId: item.serverId)
    }

    // MARK: - Remove

    func remove(songId: String, serverId: UUID) async throws {
        let filePath: String? = await MainActor.run {
            let context = ModelContext(modelContainer)
            let predicate = #Predicate<DownloadedTrack> { $0.songId == songId }
            let tracks = (try? context.fetch(FetchDescriptor(predicate: predicate))) ?? []
            return tracks.first(where: { $0.serverId == serverId })?.filePath
        }
        if let filePath {
            let fileURL = downloadsDirectory.appendingPathComponent(filePath)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
        }
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let predicate = #Predicate<DownloadedTrack> { $0.songId == songId }
            let tracks = (try? context.fetch(FetchDescriptor(predicate: predicate))) ?? []
            tracks.filter { $0.serverId == serverId }.forEach { context.delete($0) }
            do {
                try context.save()
            } catch {
                Logger.download.debug("DownloadService: remove track save failed — \(error)")
            }
        }
        // Sync DownloadedPlaylist.songIds — remove this songId from any playlist that contains it.
        // Without this, the cold-start retry would re-download the song silently after removal.
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let sid = serverId
            let playlists = (try? context.fetch(
                FetchDescriptor<DownloadedPlaylist>(predicate: #Predicate { $0.serverId == sid })
            )) ?? []
            var didMutate = false
            for playlist in playlists where playlist.songIds.contains(songId) {
                playlist.songIds.removeAll { $0 == songId }
                didMutate = true
            }
            if didMutate {
                do {
                    try context.save()
                } catch {
                    Logger.download.debug("DownloadService: remove playlist sync save failed — \(error)")
                }
            }
        }
    }

    func remove(albumId: String, serverId: UUID) async throws {
        let songIds: [String] = await MainActor.run {
            let context = ModelContext(modelContainer)
            let all = (try? context.fetch(FetchDescriptor<DownloadedTrack>())) ?? []
            return all.filter { $0.serverId == serverId && $0.albumId == albumId }.map(\.songId)
        }
        for songId in songIds {
            try? await remove(songId: songId, serverId: serverId)
        }
        await MainActor.run {
            let context = ModelContext(modelContainer)
            let albums = (try? context.fetch(FetchDescriptor<DownloadedAlbum>())) ?? []
            albums.filter { $0.albumId == albumId && $0.serverId == serverId }.forEach { context.delete($0) }
            do {
                try context.save()
            } catch {
                Logger.download.debug("DownloadService: remove album save failed — \(error)")
            }
        }
    }

    func remove(playlistId: String, serverId: UUID) async throws {
        // Refcount-safe LOCAL purge (mirrors remove(albumId:)): delete the playlist record AND the track files it
        // owns — but KEEP any file still referenced by another downloaded playlist or a downloaded album, so a
        // song shared between two playlists survives until the LAST one is removed. Purely local: never touches
        // the server, so purging an orphan whose playlist is already gone is safe and idempotent.
        let songsToPurge: [String] = await MainActor.run {
            let context = ModelContext(modelContainer)
            let sid = serverId
            let allPlaylists = (try? context.fetch(FetchDescriptor<DownloadedPlaylist>())) ?? []
            let mine = allPlaylists.filter { $0.playlistId == playlistId && $0.serverId == sid }
            let owned = Set(mine.flatMap { $0.songIds })
            // Songs still referenced by ANOTHER downloaded playlist on this server → keep their files.
            let sharedByOtherPlaylist = Set(
                allPlaylists.filter { $0.serverId == sid && $0.playlistId != playlistId }.flatMap { $0.songIds }
            )
            // Albums downloaded on this server → keep any of their tracks (don't break a co-downloaded album).
            let albums = (try? context.fetch(FetchDescriptor<DownloadedAlbum>())) ?? []
            let downloadedAlbumIds = Set(albums.filter { $0.serverId == sid }.map(\.albumId))
            let allTracks = (try? context.fetch(FetchDescriptor<DownloadedTrack>())) ?? []
            let albumIdBySong = Dictionary(
                allTracks.filter { $0.serverId == sid && owned.contains($0.songId) }
                    .compactMap { track -> (String, String)? in
                        guard let albumId = track.albumId else { return nil }
                        return (track.songId, albumId)
                    },
                uniquingKeysWith: { first, _ in first }
            )
            let toPurge = owned.filter { songId in
                if sharedByOtherPlaylist.contains(songId) { return false }
                if let albumId = albumIdBySong[songId], downloadedAlbumIds.contains(albumId) { return false }
                return true
            }
            // Delete the playlist record FIRST so remove(songId:)'s playlist-sync is a no-op for it.
            mine.forEach { context.delete($0) }
            do {
                try context.save()
            } catch {
                Logger.download.debug("DownloadService: remove playlist save failed — \(error)")
            }
            return Array(toPurge)
        }
        // Delete the files + DownloadedTrack records for the non-shared songs (local + idempotent).
        for songId in songsToPurge {
            try? await remove(songId: songId, serverId: serverId)
        }
    }

    // MARK: - Helpers

    private func taskKey(songId: String, serverId: UUID) -> String {
        "\(songId)::\(serverId.uuidString)"
    }

    /// With "convert only FLAC" on, every non-FLAC song keeps its original file.
    nonisolated static func effectiveFormat(
        _ format: DownloadFormat,
        for song: Song,
        convertsOnlyFLAC: Bool
    ) -> DownloadFormat {
        guard convertsOnlyFLAC, format != .original else { return format }
        return song.suffix?.lowercased() == "flac" ? format : .original
    }

    private func currentDownloadFormat() async -> DownloadFormat {
        await MainActor.run { cacheSettings.downloadFormat }
    }

    /// Filters out songs already downloaded on disk (same skip rule as `download(song:)`,
    /// including the on-disk validity check, so a broken file is fetched again).
    private func pendingBatchSongs(_ songs: [Song], serverId: UUID) async -> (songs: [Song], alreadyDownloaded: Int) {
        guard !songs.isEmpty else { return (songs: [], alreadyDownloaded: 0) }
        let recordedIds = await downloadedSongIds(serverId: serverId)
        var pending: [Song] = []
        pending.reserveCapacity(songs.count)
        for song in songs {
            if recordedIds.contains(song.id) {
                let downloaded = await isDownloaded(songId: song.id, serverId: serverId)
                if downloaded { continue }
            }
            pending.append(song)
        }
        return (songs: pending, alreadyDownloaded: songs.count - pending.count)
    }

    private func enqueueBatch(
        songs: [Song],
        serverId: UUID,
        format: DownloadFormat,
        batchId: String?
    ) async -> [DownloadBatchEntry] {
        guard !songs.isEmpty else { return [] }
        let convertsOnlyFLAC = await MainActor.run { cacheSettings.downloadConvertsOnlyFLAC }
        let entries = songs.map { song -> DownloadBatchEntry in
            let format = Self.effectiveFormat(format, for: song, convertsOnlyFLAC: convertsOnlyFLAC)
            let item = DownloadQueueItem(
                songId: song.id,
                serverId: serverId,
                title: song.title,
                artist: song.artist,
                album: song.album,
                coverArtId: song.coverArt,
                format: format,
                batchId: batchId,
                state: .queued
            )
            return DownloadBatchEntry(item: item, song: song, format: format)
        }
        for entry in entries {
            songByItemId[entry.item.id] = entry.song
        }
        let items = entries.map(\.item)
        await MainActor.run { _ = queue.enqueue(items) }
        return entries
    }

    private func runBatch(_ entries: [DownloadBatchEntry], serverId: UUID) async -> Int {
        guard !entries.isEmpty else { return 0 }
        let maxConcurrent = 3
        var succeeded = 0
        await withTaskGroup(of: Bool.self) { group in
            var nextIndex = 0
            var running = 0

            while running < maxConcurrent, nextIndex < entries.count {
                let entry = entries[nextIndex]
                nextIndex += 1
                let stillQueued = await MainActor.run { queue.contains(id: entry.item.id) }
                if !stillQueued { continue }
                running += 1
                group.addTask { await self.runBatchEntry(entry, serverId: serverId) }
            }

            while running > 0, let didSucceed = await group.next() {
                running -= 1
                if didSucceed { succeeded += 1 }
                while running < maxConcurrent, nextIndex < entries.count {
                    let entry = entries[nextIndex]
                    nextIndex += 1
                    let stillQueued = await MainActor.run { queue.contains(id: entry.item.id) }
                    if !stillQueued { continue }
                    running += 1
                    group.addTask { await self.runBatchEntry(entry, serverId: serverId) }
                    break
                }
            }
        }
        return succeeded
    }

    private func runBatchEntry(_ entry: DownloadBatchEntry, serverId: UUID) async -> Bool {
        switch await startItem(entry, serverId: serverId) {
        case .completed, .duplicate:
            return true
        case .cancelled, .failed:
            return false
        }
    }

    private func startItem(_ entry: DownloadBatchEntry, serverId: UUID) async -> DownloadItemOutcome {
        let itemId = entry.item.id
        let started = await MainActor.run { queue.markActive(id: itemId) }
        guard started else { return .cancelled }

        let key = taskKey(songId: entry.song.id, serverId: serverId)
        if inFlightTasks[key] != nil {
            // Same song already downloading in another task: mirror the old single-song guard.
            await MainActor.run { queue.remove(id: itemId) }
            songByItemId.removeValue(forKey: itemId)
            return .duplicate
        }

        let task = Task { await self.performAndRecord(entry, serverId: serverId) }
        itemTasks[itemId] = task
        inFlightTasks[key] = itemId
        let outcome = await task.value
        itemTasks.removeValue(forKey: itemId)
        if inFlightTasks[key] == itemId {
            inFlightTasks.removeValue(forKey: key)
        }
        return outcome
    }

    private func performAndRecord(_ entry: DownloadBatchEntry, serverId: UUID) async -> DownloadItemOutcome {
        let itemId = entry.item.id
        do {
            try await _downloadSong(entry.song, serverId: serverId, format: entry.format, itemId: itemId)
            await MainActor.run { queue.complete(id: itemId) }
            songByItemId.removeValue(forKey: itemId)
            return .completed
        } catch {
            if isCancellation(error) {
                await MainActor.run { queue.remove(id: itemId) }
                songByItemId.removeValue(forKey: itemId)
                Logger.download.debug("Download cancelled for '\(entry.song.id, privacy: .public)'.")
                return .cancelled
            }
            let message = UserFacingError.from(error).displayMessage
            await MainActor.run { queue.fail(id: itemId, message: message) }
            Logger.download.error("Download failed for '\(entry.song.id, privacy: .public)': \(error, privacy: .public)")
            return .failed(message: message)
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        return false
    }

    /// Cancels and forgets the task behind a queue item that has already been removed from
    /// the queue (or is being removed now).
    private func cancelQueuedItem(id: UUID) {
        itemTasks[id]?.cancel()
        itemTasks.removeValue(forKey: id)
        if let key = inFlightTasks.first(where: { $0.value == id })?.key {
            inFlightTasks.removeValue(forKey: key)
        }
        songByItemId.removeValue(forKey: id)
    }

    private func emit(progress: DownloadProgress) {
        progressContinuation?.yield([progress])
    }

    /// Downloads a cover art image to `coverArtsDirectory/<id>`. No-op if the file already exists.
    /// Throws on network or write error — callers must catch and treat as best-effort.
    private func _downloadCoverArt(id: String) async throws {
        let fileURL = coverArtsDirectory.appendingPathComponent(id)
        guard !FileManager.default.fileExists(atPath: fileURL.path) else {
            Logger.download.debug("Cover art '\(id, privacy: .public)' already on disk — skipping.")
            return
        }

        let creds = try await serverService.activeCredentials()
        let client = try await serverService.makeSwiftSonicClient()
        guard let artURL = client.coverArtURL(id: id, size: 600) else {
            throw LoBitError.mediaNotFound(songId: id)
        }

        var request = URLRequest(url: artURL)
        for (k, v) in creds.customHeaders { request.setValue(v, forHTTPHeaderField: k) }

        let (data, response) = try await downloadSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            struct HTTPError: Error & Sendable { let statusCode: Int }
            throw LoBitError.downloadFailed(songId: id, underlying: HTTPError(statusCode: code))
        }

        try FileManager.default.createDirectory(at: coverArtsDirectory, withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        Logger.download.info("Cover art '\(id, privacy: .public)' downloaded (\(data.count) bytes)")
    }
}

// MARK: - Queue helper types

private nonisolated enum DownloadItemOutcome: Sendable {
    case completed
    case duplicate
    case cancelled
    case failed(message: String)
}

private nonisolated struct DownloadBatchEntry: Sendable {
    let item: DownloadQueueItem
    let song: Song
    let format: DownloadFormat
}

private nonisolated struct DownloadItemError: LocalizedError, Sendable {
    let songId: String
    let message: String

    var errorDescription: String? { message }
}

/// Per-transfer URLSessionTaskDelegate that observes `task.progress` and reports byte progress
/// to `DownloadQueue` on the MainActor, throttled to at most ~4 updates per second per item.
private nonisolated final class DownloadProgressObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private static let minimumInterval: TimeInterval = 0.25

    private let itemId: UUID
    private let queue: DownloadQueue
    private let lock = NSLock()
    private var lastReportTime: TimeInterval = 0
    private var observation: NSKeyValueObservation?

    init(itemId: UUID, queue: DownloadQueue) {
        self.itemId = itemId
        self.queue = queue
        super.init()
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let observation = task.progress.observe(\.fractionCompleted, options: [.new]) { [weak self] _, _ in
            self?.reportProgress(of: task)
        }
        lock.lock()
        self.observation = observation
        lock.unlock()
    }

    private func reportProgress(of task: URLSessionTask) {
        let expected = task.countOfBytesExpectedToReceive
        // Unknown size (server transcodes omit Content-Length): leave progress nil.
        guard expected > 0 else { return }
        let received = max(0, min(task.countOfBytesReceived, expected))
        let fraction = Double(received) / Double(expected)
        let now = Date().timeIntervalSinceReferenceDate
        lock.lock()
        let shouldReport = lastReportTime == 0 || now - lastReportTime >= Self.minimumInterval
        if shouldReport { lastReportTime = now }
        lock.unlock()
        guard shouldReport else { return }
        let id = self.itemId
        let targetQueue = self.queue
        Task { @MainActor in
            targetQueue.setProgress(id: id, progress: fraction)
        }
    }

    deinit {
        observation?.invalidate()
    }
}
