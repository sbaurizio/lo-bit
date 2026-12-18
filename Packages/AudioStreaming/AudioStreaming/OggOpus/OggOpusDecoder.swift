// Lo-Bit addition to AudioStreaming (MIT). Ogg Opus decoding.

import Foundation
import AudioCodecs
import AVFoundation
import OSLog

enum OggOpusDecoderError: Error {
    case notOpus
    case unsupported
    case notCreated
}

/// A decoder for Ogg Opus streams using libogg and libopus (multistream).
final class OggOpusDecoder {
    let sampleRate: Int = 48_000

    private(set) var channels: Int = 0
    private(set) var preSkip: Int = 0
    /// Float32, 48 kHz, `channels`, non-interleaved, in Vorbis channel order.
    private(set) var processingFormat: AVAudioFormat?

    private var stream: OOStreamRef?
    private var isPrepared = false

    private let decoderLock = NSLock()

    // Interleaved scratch buffer used to de-interleave PCM into the output buffer.
    private var interleavedBuffer: UnsafeMutablePointer<Float>?
    private var interleavedCapacity = 0

    /// Granule position (48 kHz, includes pre-skip) of the last decoded page, -1 unknown.
    var lastGranule: Int64 {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard let stream = stream else { return -1 }
        return OOStreamLastGranule(stream)
    }

    deinit {
        destroy()
    }

    func create() {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard stream == nil else { return }

        stream = OOStreamCreate()
        channels = 0
        preSkip = 0
        processingFormat = nil
        isPrepared = false
    }

    func destroy() {
        decoderLock.lock()
        defer { decoderLock.unlock() }

        if let stream = stream {
            OOStreamDestroy(stream)
            self.stream = nil
        }
        if let interleavedBuffer = interleavedBuffer {
            interleavedBuffer.deallocate()
            self.interleavedBuffer = nil
            interleavedCapacity = 0
        }
        channels = 0
        preSkip = 0
        processingFormat = nil
        isPrepared = false
    }

    func push(_ data: Data) {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard let stream = stream else { return }

        data.withUnsafeBytes { rawBuf in
            guard rawBuf.count > 0,
                  let base = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                return
            }
            _ = OOStreamPush(stream, base, rawBuf.count)
        }
    }

    func markEOF() {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard let stream = stream else { return }
        OOStreamMarkEOF(stream)
    }

    func bufferedBytes() -> Int {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard let stream = stream else { return 0 }
        return Int(OOStreamBufferedBytes(stream))
    }

    /// false = need more data; true = ready (channels, preSkip, processingFormat set).
    func prepareIfNeeded() throws -> Bool {
        decoderLock.lock()
        defer { decoderLock.unlock() }

        guard let stream = stream else {
            throw OggOpusDecoderError.notCreated
        }
        if isPrepared { return true }

        var info = OOStreamInfo()
        let status = OOStreamGetInfo(stream, &info)
        switch status {
        case 0:
            return false
        case 1:
            let newChannels = Int(info.channels)
            guard let format = makeProcessingFormat(channels: newChannels) else {
                Logger.error("Unsupported Ogg Opus channel layout (\(info.channels) channels)", category: .audioRendering)
                throw OggOpusDecoderError.unsupported
            }
            channels = newChannels
            preSkip = Int(info.pre_skip)
            processingFormat = format
            isPrepared = true
            return true
        case -1:
            Logger.error("Stream is not Ogg Opus", category: .audioRendering)
            throw OggOpusDecoderError.notOpus
        default:
            Logger.error("Unsupported Ogg Opus stream (status \(status))", category: .audioRendering)
            throw OggOpusDecoderError.unsupported
        }
    }

    /// Up to min(frameCount, buffer.frameCapacity) frames, de-interleaved into buffer.floatChannelData.
    /// Returns frames read, 0 = need more data / end, <0 = error. Does NOT set buffer.frameLength.
    func readFrames(into buffer: AVAudioPCMBuffer, frameCount: Int) -> Int {
        decoderLock.lock()
        defer { decoderLock.unlock() }

        guard let stream = stream, isPrepared, channels > 0,
              let floatChannelData = buffer.floatChannelData else {
            return 0
        }

        let maxFrames = min(frameCount, Int(buffer.frameCapacity))
        guard maxFrames > 0 else { return 0 }

        ensureInterleavedCapacity(maxFrames)
        guard let interleaved = interleavedBuffer else { return -1 }

        let framesRead = Int(OOStreamReadFloat(stream, interleaved, Int32(maxFrames)))
        if framesRead <= 0 {
            return framesRead
        }

        let channelCount = min(Int(buffer.format.channelCount), channels)
        for channel in 0..<channelCount {
            let destination = floatChannelData[channel]
            for frame in 0..<framesRead {
                destination[frame] = interleaved[frame * channels + channel]
            }
        }
        return framesRead
    }

    func resetForSeek() {
        decoderLock.lock()
        defer { decoderLock.unlock() }
        guard let stream = stream else { return }
        OOStreamResetForSeek(stream)
    }

    /// Exact last granule of a local Ogg Opus file (reads at most the last 256 KiB), nil if none.
    static func lastGranule(ofFileAt url: URL) -> Int64? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        do {
            let size = try handle.seekToEnd()
            let tailSize = min(size, 262_144)
            guard tailSize > 0 else { return nil }

            try handle.seek(toOffset: size - tailSize)
            guard let data = try handle.readToEnd(), !data.isEmpty else { return nil }

            let granule = data.withUnsafeBytes { rawBuf -> Int64 in
                guard let base = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
                    return -1
                }
                return OOFindLastGranule(base, rawBuf.count)
            }
            return granule >= 0 ? granule : nil
        } catch {
            return nil
        }
    }

    // MARK: - Helpers

    private func makeProcessingFormat(channels: Int) -> AVAudioFormat? {
        guard channels >= 1, channels <= 8 else { return nil }

        let layoutTag: AudioChannelLayoutTag
        switch channels {
        case 1:
            layoutTag = kAudioChannelLayoutTag_Mono
        case 2:
            layoutTag = kAudioChannelLayoutTag_Stereo
        default:
            layoutTag = kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels)
        }

        guard let channelLayout = AVAudioChannelLayout(layoutTag: layoutTag) else {
            return nil
        }

        return AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(sampleRate),
            interleaved: false,
            channelLayout: channelLayout
        )
    }

    private func ensureInterleavedCapacity(_ frames: Int) {
        guard channels > 0 else { return }
        if interleavedBuffer != nil, interleavedCapacity >= frames {
            return
        }
        let newCapacity = max(frames, 1024)
        let newBuffer = UnsafeMutablePointer<Float>.allocate(capacity: newCapacity * channels)
        if let old = interleavedBuffer {
            old.deallocate()
        }
        interleavedBuffer = newBuffer
        interleavedCapacity = newCapacity
    }
}
