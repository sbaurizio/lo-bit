// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import AudioToolbox
import OSLog

/// Re-wraps an Ogg Opus file into a CAF file containing the same Opus packets
/// (no re-encode), so AudioToolbox can decode it from local storage.
nonisolated struct OggOpusRemuxer: Sendable {
    struct Stats: Sendable, Equatable {
        let packetCount: Int
        let totalFrames: Int64
        let preSkip: Int
        let channels: Int
    }

    enum RemuxError: Error, Sendable, Equatable, CustomStringConvertible {
        case unreadableInput(String)
        case malformedOgg(String)
        case invalidOpusHead(String)
        case unsupportedChannelLayout
        case emptyPacket(Int)
        case malformedPacket(Int)
        case audioToolbox(operation: String, status: OSStatus)
        case verificationFailed(String)

        var description: String {
            switch self {
            case .unreadableInput(let detail):
                return "cannot read input: \(detail)"
            case .malformedOgg(let detail):
                return "malformed Ogg: \(detail)"
            case .invalidOpusHead(let detail):
                return "invalid OpusHead: \(detail)"
            case .unsupportedChannelLayout:
                return "unsupported channel layout"
            case .emptyPacket(let index):
                return "empty audio packet \(index)"
            case .malformedPacket(let index):
                return "malformed audio packet \(index)"
            case .audioToolbox(let operation, let status):
                return "\(operation) failed (OSStatus \(status))"
            case .verificationFailed(let detail):
                return "verification failed: \(detail)"
            }
        }
    }

    /// Parsed packets and Opus header fields, kept together in one contiguous byte
    /// buffer so writing a batch of packets needs no extra copy.
    private struct ParsedOgg {
        let channels: Int
        let preSkip: Int
        let lastGranule: Int64
        let packetsBytes: [UInt8]
        let packetEnds: [Int]
        let audioFrames: [UInt32]
        let totalFrames: Int64
        let uniformFramesPerPacket: UInt32

        var audioPacketCount: Int { audioFrames.count }
    }

    /// Converts Ogg Opus at `inputURL` to CAF at `outputURL`. Synchronous: callers run it
    /// off the main actor.
    func remuxToCAF(inputURL: URL, outputURL: URL) -> Result<Stats, RemuxError> {
        let parsed: ParsedOgg
        switch Self.loadAndParse(inputURL: inputURL) {
        case .success(let value):
            parsed = value
        case .failure(let error):
            return loggedFailure(error, inputURL: inputURL)
        }

        var asbd = AudioStreamBasicDescription()
        asbd.mSampleRate = 48000
        asbd.mFormatID = kAudioFormatOpus
        asbd.mFormatFlags = 0
        asbd.mBytesPerPacket = 0
        asbd.mFramesPerPacket = parsed.uniformFramesPerPacket
        asbd.mBytesPerFrame = 0
        asbd.mChannelsPerFrame = UInt32(parsed.channels)
        asbd.mBitsPerChannel = 0
        asbd.mReserved = 0

        var fileID: AudioFileID?
        let createStatus = AudioFileCreateWithURL(
            outputURL as CFURL,
            kAudioFileCAFType,
            &asbd,
            .eraseFile,
            &fileID
        )
        guard createStatus == 0, let audioFile = fileID else {
            try? FileManager.default.removeItem(at: outputURL)
            return loggedFailure(
                .audioToolbox(operation: "AudioFileCreateWithURL", status: createStatus),
                inputURL: inputURL
            )
        }

        let audioCount = parsed.audioPacketCount
        var writeFailure: RemuxError?

        parsed.packetsBytes.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else {
                writeFailure = .malformedOgg("empty packet buffer")
                return
            }
            var written = 0
            let maxPacketsPerBatch = 256
            let maxBytesPerBatch = 512 * 1024

            while written < audioCount {
                var batchEnd = written
                var batchBytes = 0
                while batchEnd < audioCount, batchEnd - written < maxPacketsPerBatch {
                    let packetStart = parsed.packetEnds[batchEnd + 1]
                    let packetEnd = parsed.packetEnds[batchEnd + 2]
                    let size = packetEnd - packetStart
                    if batchEnd > written, batchBytes + size > maxBytesPerBatch { break }
                    batchBytes += size
                    batchEnd += 1
                }
                guard batchEnd > written else {
                    writeFailure = .malformedOgg("could not build write batch")
                    return
                }
                let batchStartOffset = parsed.packetEnds[written + 1]
                var descriptions: [AudioStreamPacketDescription] = []
                descriptions.reserveCapacity(batchEnd - written)
                for audioIndex in written..<batchEnd {
                    let packetStart = parsed.packetEnds[audioIndex + 1]
                    let packetEnd = parsed.packetEnds[audioIndex + 2]
                    guard let dataByteSize = UInt32(exactly: packetEnd - packetStart) else {
                        writeFailure = .malformedOgg("packet too large at \(audioIndex)")
                        return
                    }
                    var description = AudioStreamPacketDescription()
                    description.mStartOffset = Int64(packetStart - batchStartOffset)
                    description.mVariableFramesInPacket = parsed.uniformFramesPerPacket == 0 ? parsed.audioFrames[audioIndex] : 0
                    description.mDataByteSize = dataByteSize
                    descriptions.append(description)
                }
                guard let byteCount = UInt32(exactly: batchBytes) else {
                    writeFailure = .malformedOgg("batch too large")
                    return
                }
                let batchCount = batchEnd - written
                let result: (status: OSStatus, writtenPackets: UInt32) = descriptions.withUnsafeBufferPointer { descBuffer -> (status: OSStatus, writtenPackets: UInt32) in
                    var count = UInt32(batchCount)
                    let status = AudioFileWritePackets(
                        audioFile,
                        false,
                        byteCount,
                        descBuffer.baseAddress,
                        Int64(written),
                        &count,
                        base.advanced(by: batchStartOffset)
                    )
                    return (status: status, writtenPackets: count)
                }
                if result.status != 0 {
                    writeFailure = .audioToolbox(operation: "AudioFileWritePackets", status: result.status)
                    return
                }
                guard result.writtenPackets == UInt32(batchCount) else {
                    writeFailure = .audioToolbox(
                        operation: "AudioFileWritePackets (short write)",
                        status: -1
                    )
                    return
                }
                written = batchEnd
            }
        }

        if let writeFailure {
            _ = AudioFileClose(audioFile)
            try? FileManager.default.removeItem(at: outputURL)
            return loggedFailure(writeFailure, inputURL: inputURL)
        }

        let totalMinusPreSkip = max(0, parsed.totalFrames - Int64(parsed.preSkip))
        let rawValid = max(0, parsed.lastGranule - Int64(parsed.preSkip))
        let validFrames = min(rawValid, totalMinusPreSkip)
        let remainderFrames = max(0, totalMinusPreSkip - validFrames)

        var tableInfo = AudioFilePacketTableInfo()
        tableInfo.mNumberValidFrames = validFrames
        tableInfo.mPrimingFrames = Int32(clamping: parsed.preSkip)
        tableInfo.mRemainderFrames = Int32(clamping: remainderFrames)
        let tableStatus = AudioFileSetProperty(
            audioFile,
            kAudioFilePropertyPacketTableInfo,
            UInt32(MemoryLayout<AudioFilePacketTableInfo>.size),
            &tableInfo
        )
        if tableStatus != 0 {
            Logger.download.warning("[OGG-OPUS] packet table info failed for '\(outputURL.lastPathComponent, privacy: .public)' (OSStatus \(tableStatus, privacy: .public)) — continuing")
        }

        let closeStatus = AudioFileClose(audioFile)
        guard closeStatus == 0 else {
            try? FileManager.default.removeItem(at: outputURL)
            return loggedFailure(
                .audioToolbox(operation: "AudioFileClose", status: closeStatus),
                inputURL: inputURL
            )
        }

        var verifyID: AudioFileID?
        let openStatus = AudioFileOpenURL(outputURL as CFURL, .readPermission, kAudioFileCAFType, &verifyID)
        guard openStatus == 0, let verifyFile = verifyID else {
            try? FileManager.default.removeItem(at: outputURL)
            return loggedFailure(
                .audioToolbox(operation: "AudioFileOpenURL(verify)", status: openStatus),
                inputURL: inputURL
            )
        }
        var outFormat = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let formatStatus = AudioFileGetProperty(
            verifyFile,
            kAudioFilePropertyDataFormat,
            &formatSize,
            &outFormat
        )
        var diskPacketCount: UInt64 = 0
        var packetCountSize = UInt32(MemoryLayout<UInt64>.size)
        let countStatus = AudioFileGetProperty(
            verifyFile,
            kAudioFilePropertyAudioDataPacketCount,
            &packetCountSize,
            &diskPacketCount
        )
        let verifyCloseStatus = AudioFileClose(verifyFile)

        var verifyError: RemuxError?
        if formatStatus != 0 {
            verifyError = .audioToolbox(operation: "AudioFileGetProperty(DataFormat)", status: formatStatus)
        } else if outFormat.mFormatID != kAudioFormatOpus {
            verifyError = .verificationFailed("format \(outFormat.mFormatID) is not Opus")
        } else if countStatus != 0 {
            verifyError = .audioToolbox(operation: "AudioFileGetProperty(AudioDataPacketCount)", status: countStatus)
        } else if diskPacketCount != UInt64(audioCount) {
            verifyError = .verificationFailed("packet count \(diskPacketCount) != \(audioCount)")
        } else if verifyCloseStatus != 0 {
            verifyError = .audioToolbox(operation: "AudioFileClose(verify)", status: verifyCloseStatus)
        }
        if let verifyError {
            try? FileManager.default.removeItem(at: outputURL)
            return loggedFailure(verifyError, inputURL: inputURL)
        }

        let stats = Stats(
            packetCount: audioCount,
            totalFrames: parsed.totalFrames,
            preSkip: parsed.preSkip,
            channels: parsed.channels
        )
        Logger.download.info("[OGG-OPUS] remuxed '\(inputURL.lastPathComponent, privacy: .public)' -> '\(outputURL.lastPathComponent, privacy: .public)': packets=\(stats.packetCount, privacy: .public) frames=\(stats.totalFrames, privacy: .public) preSkip=\(stats.preSkip, privacy: .public) channels=\(stats.channels, privacy: .public)")
        return .success(stats)
    }

    // MARK: - Logging

    private func loggedFailure(_ error: RemuxError, inputURL: URL) -> Result<Stats, RemuxError> {
        Logger.download.warning("[OGG-OPUS] remux failed for '\(inputURL.lastPathComponent, privacy: .public)': \(String(describing: error), privacy: .public)")
        return .failure(error)
    }

    // MARK: - Ogg parsing

    private static func loadAndParse(inputURL: URL) -> Result<ParsedOgg, RemuxError> {
        let data: Data
        do {
            data = try Data(contentsOf: inputURL)
        } catch {
            return .failure(.unreadableInput(error.localizedDescription))
        }
        return parseOgg(data)
    }

    private static func parseOgg(_ data: Data) -> Result<ParsedOgg, RemuxError> {
        data.withUnsafeBytes { buffer -> Result<ParsedOgg, RemuxError> in
            let totalSize = buffer.count
            guard totalSize >= 27 else {
                return .failure(.malformedOgg("truncated page header"))
            }
            var packetsBytes: [UInt8] = []
            packetsBytes.reserveCapacity(totalSize)
            var packetEnds: [Int] = []
            var followedSerial: UInt32?
            var lastGranule: Int64 = 0
            // Tagging tools can put an ID3v2 block before the first page or an ID3v1/APE tag
            // after the last one: skip to the first capture pattern, and stop at trailing bytes
            // that do not start a page instead of rejecting the whole file.
            guard var offset = nextCapture(buffer, from: 0) else {
                return .failure(.malformedOgg("missing OggS capture"))
            }

            while offset < totalSize {
                guard totalSize - offset >= 27 else {
                    if packetEnds.isEmpty {
                        return .failure(.malformedOgg("truncated page header at \(offset)"))
                    }
                    break
                }
                guard isCapture(buffer, at: offset) else {
                    guard let next = nextCapture(buffer, from: offset + 1) else { break }
                    offset = next
                    continue
                }
                guard buffer[offset + 4] == 0 else {
                    return .failure(.malformedOgg("unsupported Ogg version \(buffer[offset + 4]) at \(offset)"))
                }
                let granule = readInt64LE(buffer, at: offset + 6)
                let serial = readUInt32LE(buffer, at: offset + 14)
                let segmentCount = Int(buffer[offset + 26])
                let tableStart = offset + 27
                guard segmentCount <= totalSize - tableStart else {
                    return .failure(.malformedOgg("truncated segment table at \(offset)"))
                }
                var bodySize = 0
                for index in 0..<segmentCount {
                    bodySize += Int(buffer[tableStart + index])
                }
                let bodyStart = tableStart + segmentCount
                guard bodySize <= totalSize - bodyStart else {
                    return .failure(.malformedOgg("truncated page body at \(offset)"))
                }
                if followedSerial == nil {
                    followedSerial = serial
                }
                if let followed = followedSerial, serial == followed {
                    if granule >= 0 {
                        lastGranule = granule
                    }
                    var position = bodyStart
                    for index in 0..<segmentCount {
                        let length = Int(buffer[tableStart + index])
                        if length > 0 {
                            packetsBytes.append(contentsOf: buffer[position..<(position + length)])
                        }
                        position += length
                        if length < 255 {
                            packetEnds.append(packetsBytes.count)
                        }
                    }
                }
                offset = bodyStart + bodySize
            }

            guard let lastEnd = packetEnds.last else {
                return .failure(.malformedOgg("no packets"))
            }
            if lastEnd != packetsBytes.count {
                // A packet left open by a cut last page: drop it and keep every complete one.
                packetsBytes.removeSubrange(lastEnd..<packetsBytes.count)
            }
            return validatePackets(
                packetsBytes: packetsBytes,
                packetEnds: packetEnds,
                lastGranule: lastGranule
            )
        }
    }

    private static func validatePackets(
        packetsBytes: [UInt8],
        packetEnds: [Int],
        lastGranule: Int64
    ) -> Result<ParsedOgg, RemuxError> {
        func packetRange(_ index: Int) -> Range<Int> {
            let start = index == 0 ? 0 : packetEnds[index - 1]
            return start..<packetEnds[index]
        }

        let headRange = packetRange(0)
        guard headRange.count >= 19 else {
            return .failure(.invalidOpusHead("packet too short (\(headRange.count) bytes)"))
        }
        let headStart = headRange.lowerBound
        guard Array(packetsBytes[headStart..<(headStart + 8)]) == Array("OpusHead".utf8) else {
            return .failure(.invalidOpusHead("missing OpusHead magic"))
        }
        let channels = Int(packetsBytes[headStart + 9])
        let preSkip = Int(readUInt16LE(packetsBytes, at: headStart + 10))
        let mappingFamily = packetsBytes[headStart + 18]
        guard channels > 0, channels <= 2, mappingFamily == 0 else {
            return .failure(.unsupportedChannelLayout)
        }

        guard packetEnds.count >= 2 else {
            return .failure(.malformedOgg("missing OpusTags packet"))
        }
        let tagsRange = packetRange(1)
        guard tagsRange.count >= 8,
              Array(packetsBytes[tagsRange.lowerBound..<(tagsRange.lowerBound + 8)]) == Array("OpusTags".utf8) else {
            return .failure(.malformedOgg("packet 1 does not start with OpusTags"))
        }

        guard packetEnds.count >= 3 else {
            return .failure(.malformedOgg("no audio packets"))
        }

        var audioFrames: [UInt32] = []
        audioFrames.reserveCapacity(packetEnds.count - 2)
        var totalFrames: Int64 = 0
        var firstFrames: UInt32?
        var allSame = true
        for index in 2..<packetEnds.count {
            let range = packetRange(index)
            guard !range.isEmpty else {
                return .failure(.emptyPacket(index))
            }
            guard let frames = opusPacketFrames(packetsBytes, range: range),
                  let frames32 = UInt32(exactly: frames) else {
                return .failure(.malformedPacket(index))
            }
            audioFrames.append(frames32)
            totalFrames += Int64(frames)
            if let expected = firstFrames {
                if expected != frames32 { allSame = false }
            } else {
                firstFrames = frames32
            }
        }
        let uniformFramesPerPacket: UInt32 = allSame ? (firstFrames ?? 0) : 0
        return .success(ParsedOgg(
            channels: channels,
            preSkip: preSkip,
            lastGranule: lastGranule,
            packetsBytes: packetsBytes,
            packetEnds: packetEnds,
            audioFrames: audioFrames,
            totalFrames: totalFrames,
            uniformFramesPerPacket: uniformFramesPerPacket
        ))
    }

    /// Frames (48 kHz samples) in one Opus packet, from its TOC byte and frame count.
    private static func opusPacketFrames(_ bytes: [UInt8], range: Range<Int>) -> Int? {
        guard !range.isEmpty else { return nil }
        let start = range.lowerBound
        let toc = bytes[start]
        let config = toc >> 3
        let frameSize: Int
        if config <= 11 {
            frameSize = [480, 960, 1920, 2880][Int(config % 4)]
        } else if config <= 15 {
            frameSize = [480, 960][Int(config % 2)]
        } else {
            frameSize = [120, 240, 480, 960][Int(config % 4)]
        }
        let code = toc & 0x03
        let frameCount: Int
        switch code {
        case 0:
            frameCount = 1
        case 1, 2:
            frameCount = 2
        default:
            guard range.count >= 2 else { return nil }
            let countByte = bytes[start + 1] & 0x3F
            guard countByte > 0 else { return nil }
            frameCount = Int(countByte)
        }
        return frameCount * frameSize
    }

    private static func isCapture(_ buffer: UnsafeRawBufferPointer, at offset: Int) -> Bool {
        offset + 4 <= buffer.count
            && buffer[offset] == 0x4F
            && buffer[offset + 1] == 0x67
            && buffer[offset + 2] == 0x67
            && buffer[offset + 3] == 0x53
    }

    private static func nextCapture(_ buffer: UnsafeRawBufferPointer, from start: Int) -> Int? {
        var index = max(0, start)
        while index + 4 <= buffer.count {
            if isCapture(buffer, at: index) { return index }
            index += 1
        }
        return nil
    }

    private static func readUInt16LE(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ buffer: UnsafeRawBufferPointer, at offset: Int) -> UInt32 {
        UInt32(buffer[offset])
            | (UInt32(buffer[offset + 1]) << 8)
            | (UInt32(buffer[offset + 2]) << 16)
            | (UInt32(buffer[offset + 3]) << 24)
    }

    private static func readInt64LE(_ buffer: UnsafeRawBufferPointer, at offset: Int) -> Int64 {
        var value: UInt64 = 0
        for index in 0..<8 {
            value |= UInt64(buffer[offset + index]) << UInt64(index * 8)
        }
        return Int64(bitPattern: value)
    }
}
