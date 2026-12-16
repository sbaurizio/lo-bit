// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation

/// What the playback engine (AudioStreaming + AudioToolbox) can decode, by the server's file suffix.
///
/// AudioStreaming parses MP3, AAC/M4A/ALAC, FLAC, WAV, AIFF, CAF and Ogg Vorbis. Ogg Opus is not parsed
/// by it, but AudioToolbox decodes Opus, so downloaded/cached Opus files are re-wrapped from Ogg into CAF
/// (packet copy, no re-encode) by `OggOpusRemuxer` and play from there. Everything else in
/// `serverTranscodeSuffixes` cannot be decoded on device at all and must be transcoded by the server.
nonisolated enum PlaybackCodecSupport {
    /// Suffixes whose original file can never be played on device: stream and download them through a
    /// server transcode (`fallbackFormat` / `fallbackMaxBitRate`) instead of `format=raw`.
    static let serverTranscodeSuffixes: Set<String> = [
        "wma", "ape", "wv", "dsf", "dff", "mpc", "tta", "ofr", "ofs", "spx", "tak", "mka", "webm"
    ]

    /// Suffixes in an Ogg Opus container. Playable on device only from a local file after
    /// `OggOpusRemuxer` has converted it; a live stream of one must be server-transcoded.
    static let oggOpusSuffixes: Set<String> = ["opus"]

    /// Subsonic `format` used when the original cannot be played as-is.
    static let fallbackFormat = "mp3"
    /// Subsonic `maxBitRate` (kbps) used with `fallbackFormat`.
    static let fallbackMaxBitRate = 320

    /// True when a raw stream of a file with this suffix cannot be played (server must transcode).
    static func needsServerTranscodeForStreaming(suffix: String?) -> Bool {
        guard let suffix = suffix?.lowercased() else { return false }
        return serverTranscodeSuffixes.contains(suffix) || oggOpusSuffixes.contains(suffix)
    }

    /// True when a raw download of a file with this suffix cannot be made playable on device.
    /// Ogg Opus is NOT included: it is downloaded raw and re-wrapped into CAF.
    static func needsServerTranscodeForDownload(suffix: String?) -> Bool {
        guard let suffix = suffix?.lowercased() else { return false }
        return serverTranscodeSuffixes.contains(suffix)
    }
}
