// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Testing
import Foundation
import SwiftData
@testable import LoBit

// MARK: - PlaybackCodecSupport

@Suite("PlaybackCodecSupport — Opus plays as-is")
struct PlaybackCodecSupportOpusTests {

    @Test("Opus is neither server-transcoded when streaming nor when downloading")
    func opusNeedsNoServerTranscode() {
        #expect(PlaybackCodecSupport.needsServerTranscodeForStreaming(suffix: "opus") == false)
        #expect(PlaybackCodecSupport.needsServerTranscodeForStreaming(suffix: "OPUS") == false)
        #expect(PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: "opus") == false)
        #expect(PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: "OPUS") == false)
    }

    @Test("Unknown suffixes never trigger a server transcode")
    func nilSuffix() {
        #expect(PlaybackCodecSupport.needsServerTranscodeForStreaming(suffix: nil) == false)
        #expect(PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: nil) == false)
    }

    @Test("Undecodable originals still go through the server transcode")
    func unsupportedFormatsStillTranscode() {
        for suffix in ["wma", "ape", "wv", "dsf", "dff", "mpc", "tta", "ofr", "ofs", "spx", "tak", "mka", "webm"] {
            #expect(PlaybackCodecSupport.needsServerTranscodeForStreaming(suffix: suffix))
            #expect(PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: suffix))
        }
    }

    @Test("Playable formats keep streaming and downloading raw")
    func playableFormats() {
        for suffix in ["flac", "mp3", "m4a", "aac", "wav", "aiff", "ogg"] {
            #expect(PlaybackCodecSupport.needsServerTranscodeForStreaming(suffix: suffix) == false)
            #expect(PlaybackCodecSupport.needsServerTranscodeForDownload(suffix: suffix) == false)
        }
    }
}

// MARK: - PlayerService.sourceFormatLabel

@Suite("PlayerService — source format label")
struct SourceFormatLabelOpusTests {

    @Test("Local Opus downloads and cache entries are labelled OPUS")
    func localOpusFiles() {
        let opusURL = URL(fileURLWithPath: "/tmp/song.opus")
        #expect(PlayerService.sourceFormatLabel(for: .downloaded(opusURL), songSuffix: "opus") == "OPUS")
        #expect(PlayerService.sourceFormatLabel(for: .cached(opusURL), songSuffix: nil) == "OPUS")
    }

    @Test("Legacy CAF Opus downloads keep the OPUS label")
    func legacyCafFile() {
        let cafURL = URL(fileURLWithPath: "/tmp/song.caf")
        #expect(PlayerService.sourceFormatLabel(for: .downloaded(cafURL), songSuffix: "opus") == "OPUS")
    }

    @Test("Raw Opus streams are labelled OPUS; server transcodes keep their format label")
    func streams() {
        let rawURL = URL(string: "https://music.example.com/rest/stream.view?id=1&format=raw")!
        #expect(PlayerService.sourceFormatLabel(for: .stream(rawURL, customHeaders: [:]), songSuffix: "opus") == "OPUS")

        let mp3URL = URL(string: "https://music.example.com/rest/stream.view?id=1&format=mp3&maxBitRate=320")!
        #expect(PlayerService.sourceFormatLabel(for: .stream(mp3URL, customHeaders: [:]), songSuffix: "opus") == "MP3 320")

        let radioURL = URL(string: "https://radio.example.com/stream")!
        #expect(PlayerService.sourceFormatLabel(for: .liveStream(radioURL, customHeaders: [:], stationId: "r"), songSuffix: "opus") == nil)
    }
}

// MARK: - AudioStreamCache

@Suite("AudioStreamCache — Opus cache files")
@MainActor
struct AudioStreamCacheOpusTests {

    @Test("Ogg Opus payload is stored as .opus without remuxing")
    func storesOpusAsOpus() async throws {
        let container = try ModelContainer.loBit(inMemory: true)
        let cache = AudioStreamCache(modelContainer: container)
        let songId = "opus-test-\(UUID().uuidString)"
        let serverId = UUID()
        let bytes = OpusSample.oggOpusPrefix

        let url = try await cache.store(data: bytes, forSongId: songId, serverId: serverId, mimeType: "audio/ogg")
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(url.pathExtension == "opus")
        let storedBytes = try Data(contentsOf: url)
        #expect(storedBytes == bytes)
        let cached = await cache.cachedURL(forSongId: songId, serverId: serverId)
        #expect(cached?.pathExtension == "opus")
        await cache.invalidate(songId: songId, serverId: serverId)
    }

    @Test("Non-Opus Ogg stays .ogg")
    func nonOpusOggStaysOgg() async throws {
        let container = try ModelContainer.loBit(inMemory: true)
        let cache = AudioStreamCache(modelContainer: container)
        let songId = "vorbis-test-\(UUID().uuidString)"
        let serverId = UUID()
        let bytes = Data(Array("OggS".utf8) + [UInt8](repeating: 0, count: 32))

        let url = try await cache.store(data: bytes, forSongId: songId, serverId: serverId, mimeType: "audio/ogg")
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(url.pathExtension == "ogg")
        await cache.invalidate(songId: songId, serverId: serverId)
    }
}

// MARK: - DownloadService

@Suite("DownloadService — Opus downloads resolve")
@MainActor
struct DownloadServiceOpusTests {

    private func makeService(base: URL) throws -> (DownloadService, ModelContainer) {
        let container = try ModelContainer.loBit(inMemory: true)
        let service = DownloadService(
            serverService: MockServerService(),
            modelContainer: container,
            toastService: ToastService(),
            cacheSettings: CacheSettings(),
            queue: DownloadQueue(),
            baseDirectory: base
        )
        return (service, container)
    }

    private func insertTrack(
        container: ModelContainer,
        base: URL,
        songId: String,
        serverId: UUID,
        ext: String,
        bytes: Data
    ) throws {
        let relativePath = "\(serverId.uuidString)/\(songId).\(ext)"
        let fileURL = base.appendingPathComponent("downloads").appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: fileURL, options: .atomic)
        container.mainContext.insert(
            DownloadedTrack(
                songId: songId,
                serverId: serverId,
                filePath: relativePath,
                fileSize: Int64(bytes.count),
                mimeType: "audio/opus",
                title: songId
            )
        )
        try container.mainContext.save()
    }

    @Test("an Opus download kept as .opus is returned")
    func opusDownloadResolves() async throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("lo-bit-opus-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let (service, container) = try makeService(base: base)
        let serverId = UUID()

        try insertTrack(container: container, base: base, songId: "s1", serverId: serverId, ext: "opus", bytes: OpusSample.oggOpusPrefix)
        let url = await service.downloadedURL(forSongId: "s1", serverId: serverId)
        #expect(url?.pathExtension == "opus")
        #expect(url?.lastPathComponent == "s1.opus")
    }

    @Test("legacy .caf Opus downloads and old Ogg-kept Opus downloads still resolve")
    func legacyDownloadsResolve() async throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("lo-bit-opus-legacy-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let (service, container) = try makeService(base: base)
        let serverId = UUID()

        try insertTrack(container: container, base: base, songId: "caf", serverId: serverId, ext: "caf", bytes: Data([0x01]))
        try insertTrack(container: container, base: base, songId: "ogg", serverId: serverId, ext: "ogg", bytes: OpusSample.oggOpusPrefix)

        let cafURL = await service.downloadedURL(forSongId: "caf", serverId: serverId)
        #expect(cafURL?.pathExtension == "caf")
        let oggURL = await service.downloadedURL(forSongId: "ogg", serverId: serverId)
        #expect(oggURL?.pathExtension == "ogg")
    }
}

// MARK: - Sample bytes

private enum OpusSample {
    /// Minimal Ogg page prefix whose first packet begins with "OpusHead".
    static var oggOpusPrefix: Data {
        var bytes = [UInt8](repeating: 0, count: 28)
        bytes.replaceSubrange(0..<4, with: Array("OggS".utf8))
        bytes[26] = 1
        bytes[27] = 19
        bytes.append(contentsOf: Array("OpusHead".utf8))
        return Data(bytes)
    }
}
