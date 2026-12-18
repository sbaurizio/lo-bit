// Lo-Bit addition to AudioStreaming (MIT). Ogg Opus decoding.

import Foundation
import AVFoundation
import CoreAudio
import OSLog

/// A processor for Ogg Opus audio streams using `OggOpusDecoder` (libopus + libogg)
final class OggOpusStreamProcessor {
    /// The callback to notify when processing is complete or an error occurs
    var processorCallback: ((FileStreamProcessorEffect) -> Void)?

    // MARK: - Constants

    /// Fallback bitrate estimate when the stream bitrate cannot be derived yet
    private let fallbackBitrate: Double = 160_000
    /// Minimum number of consumed bytes before estimating the bitrate of a remote stream
    private let minimumBytesForBitrateEstimate = 65_536

    // MARK: - Properties

    private let playerContext: AudioPlayerContext
    private let rendererContext: AudioRendererContext
    private let outputAudioFormat: AudioStreamBasicDescription

    private let decoder = OggOpusDecoder()
    private var isInitialized = false
    private var didReportError = false

    // Audio converter for format conversion
    private var audioConverter: AVAudioConverter?

    // Buffer for PCM conversion
    private var pcmBuffer: AVAudioPCMBuffer?
    private let frameCount = 1024

    // Remote bitrate estimation state
    private var bytesPushedInSession = 0
    /// Bytes consumed before the first audio page (OpusHead + OpusTags, which can hold a large cover).
    private var estimationBaseBytes = 0
    private var estimationBaseGranule: Int64 = 0
    /// After a seek the byte/granule origin is unknown: keep the bitrate estimated so far.
    private var estimationFrozen = false
    private var isLocalFile = false

    // Debug logging
    private var totalFramesProcessed = 0

    // MARK: - Initialization

    /// Initialize the OggOpusStreamProcessor
    /// - Parameters:
    ///   - playerContext: The audio player context
    ///   - rendererContext: The audio renderer context
    ///   - outputAudioFormat: The output audio format
    init(playerContext: AudioPlayerContext,
         rendererContext: AudioRendererContext,
         outputAudioFormat: AudioStreamBasicDescription) {
        self.playerContext = playerContext
        self.rendererContext = rendererContext
        self.outputAudioFormat = outputAudioFormat
    }

    deinit {
        cleanup()
    }

    /// Clean up all resources and reset state
    func cleanup() {
        cleanupBuffers()

        audioConverter = nil

        // Destroy and reset the decoder
        if isInitialized {
            decoder.destroy()
            isInitialized = false
        }
        didReportError = false
        isLocalFile = false
        bytesPushedInSession = 0
        estimationBaseBytes = 0
        estimationBaseGranule = 0
        estimationFrozen = false
        totalFramesProcessed = 0
    }

    // MARK: - Data Processing

    /// Parse Ogg Opus data
    /// - Parameter data: The Ogg Opus data to parse
    /// - Returns: An OSStatus indicating success or failure
    func parseOggOpusData(data: Data) -> OSStatus {
        guard let entry = playerContext.audioReadingEntry else { return 0 }
        guard !didReportError else { return noErr }

        if !isInitialized {
            decoder.create()
            isInitialized = true
            totalFramesProcessed = 0
            isLocalFile = false
            bytesPushedInSession = 0
            estimationBaseBytes = 0
            estimationBaseGranule = 0
            estimationFrozen = false
        }

        decoder.push(data)
        bytesPushedInSession += data.count

        if !entry.audioStreamState.processedDataFormat {
            do {
                let ready = try decoder.prepareIfNeeded()
                guard ready else { return noErr }

                setupAudioFormat()
                if pcmBuffer == nil, let processingFormat = decoder.processingFormat {
                    pcmBuffer = AVAudioPCMBuffer(pcmFormat: processingFormat, frameCapacity: UInt32(frameCount))
                }
            } catch {
                Logger.error("Failed to prepare Ogg Opus decoder: \(error)", category: .audioRendering)
                didReportError = true
                processorCallback?(.raiseError(.codecError))
                return noErr
            }
        }

        guard entry.audioStreamState.processedDataFormat else {
            return noErr
        }

        // Handle seek requests
        if let playingEntry = playerContext.audioPlayingEntry,
           playingEntry.seekRequest.requested, playingEntry.calculatedBitrate() > 0 {
            // This is the correct usage of .processSource - only for seek requests
            processorCallback?(.processSource)
            if rendererContext.waiting.value {
                rendererContext.packetsSemaphore.signal()
            }
            return noErr
        }

        // Decode frames continuously - matching AudioFileStreamProcessor behavior
        // Wait for renderer buffer space if needed, just like regular audio processing
        var totalDecoded = 0

        decodeLoop: while true {
            // Check player state
            if playerContext.internalState == .disposed
                || playerContext.internalState == .pendingNext
                || playerContext.internalState == .stopped {
                break
            }

            // Check if there's space in the buffer
            rendererContext.lock.lock()
            let totalFrames = rendererContext.bufferContext.totalFrameCount
            let usedFrames = rendererContext.bufferContext.frameUsedCount
            rendererContext.lock.unlock()

            guard usedFrames <= totalFrames else {
                break decodeLoop
            }

            var framesLeft = totalFrames - usedFrames

            if framesLeft == 0 {
                while true {
                    rendererContext.lock.lock()
                    let totalFrames = rendererContext.bufferContext.totalFrameCount
                    let usedFrames = rendererContext.bufferContext.frameUsedCount
                    rendererContext.lock.unlock()

                    if usedFrames > totalFrames {
                        break decodeLoop
                    }

                    framesLeft = totalFrames - usedFrames

                    if framesLeft > 0 {
                        break
                    }

                    if playerContext.internalState == .disposed
                        || playerContext.internalState == .pendingNext
                        || playerContext.internalState == .stopped {
                        break decodeLoop
                    }

                    if let playingEntry = playerContext.audioPlayingEntry,
                       playingEntry.seekRequest.requested, playingEntry.calculatedBitrate() > 0 {
                        processorCallback?(.processSource)
                        if rendererContext.waiting.value {
                            rendererContext.packetsSemaphore.signal()
                        }
                        break decodeLoop
                    }

                    rendererContext.waiting.write { $0 = true }
                    rendererContext.packetsSemaphore.wait()
                    rendererContext.waiting.write { $0 = false }
                }
            }

            let status = decodeAndFillBuffer()
            if status != noErr {
                break decodeLoop
            }
            totalDecoded += 1
        }

        if totalDecoded > 0 && rendererContext.waiting.value {
            rendererContext.packetsSemaphore.signal()
        }

        updateRemoteBitrateIfNeeded(entry: entry)

        return noErr
    }

    /// Decode audio and fill the renderer buffer
    /// - Returns: noErr if frames were decoded, otherwise an error/no-data status
    private func decodeAndFillBuffer() -> OSStatus {
        guard let pcmBuffer = pcmBuffer else {
            return OSStatus(-1)
        }

        let framesRead = decoder.readFrames(into: pcmBuffer, frameCount: frameCount)

        if framesRead < 0 {
            if !didReportError {
                didReportError = true
                Logger.error("Ogg Opus decoder error: \(framesRead)", category: .audioRendering)
                processorCallback?(.raiseError(.codecError))
            }
            return OSStatus(-1)
        }

        if framesRead == 0 {
            return OSStatus(-1)
        }

        pcmBuffer.frameLength = UInt32(framesRead)
        processDecodedAudio(pcmBuffer: pcmBuffer, framesRead: framesRead)
        totalFramesProcessed += framesRead

        return noErr
    }

    // MARK: - Audio Format Setup

    // Setup audio format using the processingFormat from OggOpusDecoder
    private func setupAudioFormat() {
        guard let entry = playerContext.audioReadingEntry,
              let processingFormat = decoder.processingFormat else { return }

        let sampleRate = decoder.sampleRate
        let preSkip = decoder.preSkip

        // Use the decoder's deinterleaved format directly
        let asbd = processingFormat.streamDescription.pointee

        // For local files, read the exact length from the last Ogg page granule position
        var localTotalFrames: Int64 = 0
        var localDuration: Double = 0
        var hasLocalGranule = false
        if let url = URL(string: entry.id.id), url.isFileURL,
           let lastGranule = OggOpusDecoder.lastGranule(ofFileAt: url) {
            let frames = lastGranule - Int64(preSkip)
            if frames > 0, sampleRate > 0 {
                localTotalFrames = frames
                localDuration = Double(frames) / Double(sampleRate)
                hasLocalGranule = true
            }
        }

        let entryLength = entry.length

        entry.lock.lock()

        // Store the format in the entry
        entry.audioStreamFormat = asbd
        entry.sampleRate = Float(sampleRate)
        entry.packetDuration = Double(1) / Double(sampleRate)

        if hasLocalGranule, localTotalFrames > 0 {
            // Exact duration: dataPacketOffset is the total number of PCM frames
            entry.audioStreamState.dataPacketOffset = UInt64(localTotalFrames)
            if localDuration > 0, entryLength > 0 {
                // Average bitrate used to map a requested time to a byte offset for seeking
                entry.audioStreamState.bitRate = Double(entryLength) * 8.0 / localDuration
            } else {
                entry.audioStreamState.bitRate = fallbackBitrate
            }
        } else {
            // Remote stream: start from a fallback bitrate and refine it from decoded granules
            entry.audioStreamState.dataPacketOffset = nil
            entry.audioStreamState.bitRate = fallbackBitrate
        }
        entry.audioStreamState.isOggOpus = true
        entry.audioStreamState.processedDataFormat = true
        entry.audioStreamState.readyForDecoding = true
        entry.lock.unlock()

        if hasLocalGranule {
            isLocalFile = true
        } else {
            isLocalFile = false
            // Audio starts at granule 0; skip the header bytes already parsed.
            estimationBaseGranule = 0
            estimationBaseBytes = max(0, bytesPushedInSession - decoder.bufferedBytes())
        }

        // Create audio converter from decoder format to output format
        createAudioConverter(from: processingFormat, to: outputAudioFormat)
    }

    /// Create audio converter from decoder format to output format
    private func createAudioConverter(from sourceFormat: AVAudioFormat, to destFormat: AudioStreamBasicDescription) {
        audioConverter = nil

        var dest = destFormat

        guard let destAVFormat = AVAudioFormat(streamDescription: &dest) else {
            Logger.error("Failed to create output AVAudioFormat", category: .audioRendering)
            return
        }

        guard let converter = AVAudioConverter(from: sourceFormat, to: destAVFormat) else {
            Logger.error("Failed to create AVAudioConverter", category: .audioRendering)
            return
        }

        audioConverter = converter
    }

    // MARK: - Audio Processing

    /// Process decoded audio using AVAudioConverter
    /// - Parameters:
    ///   - pcmBuffer: The PCM buffer containing decoded audio
    ///   - framesRead: Number of frames read
    private func processDecodedAudio(pcmBuffer: AVAudioPCMBuffer, framesRead: Int) {
        guard let converter = audioConverter else { return }

        // Set the input buffer's frame length
        pcmBuffer.frameLength = UInt32(framesRead)

        // Create output buffer with converter's output format
        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: converter.outputFormat,
            frameCapacity: UInt32(framesRead)
        ) else { return }

        // Process through AudioConverter
        rendererContext.lock.lock()
        let bufferContext = rendererContext.bufferContext
        let used = bufferContext.frameUsedCount
        let totalFrames = bufferContext.totalFrameCount
        rendererContext.lock.unlock()

        guard used <= totalFrames else {
            return
        }

        var framesLeft = totalFrames - used

        // Wait for buffer space if needed
        if framesLeft == 0 {
            while true {
                rendererContext.lock.lock()
                let currentUsed = rendererContext.bufferContext.frameUsedCount
                let currentTotal = rendererContext.bufferContext.totalFrameCount
                rendererContext.lock.unlock()

                if currentUsed > currentTotal {
                    return
                }

                framesLeft = currentTotal - currentUsed
                if framesLeft > 0 {
                    break
                }

                if playerContext.internalState == .disposed
                    || playerContext.internalState == .pendingNext
                    || playerContext.internalState == .stopped {
                    return
                }

                if let playingEntry = playerContext.audioPlayingEntry,
                   playingEntry.seekRequest.requested, playingEntry.calculatedBitrate() > 0 {
                    processorCallback?(.processSource)
                    if rendererContext.waiting.value {
                        rendererContext.packetsSemaphore.signal()
                    }
                    return
                }

                rendererContext.waiting.write { $0 = true }
                rendererContext.packetsSemaphore.wait()
                rendererContext.waiting.write { $0 = false }
            }
        }

        var error: NSError?
        var inputConsumed = false

        let status = converter.convert(to: outputBuffer, error: &error) { _, outStatus in
            if inputConsumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            inputConsumed = true
            outStatus.pointee = .haveData
            return pcmBuffer
        }

        guard status != .error, outputBuffer.frameLength > 0 else {
            return
        }

        rendererContext.lock.lock()
        let start = rendererContext.bufferContext.frameStartIndex
        let currentEnd = (rendererContext.bufferContext.frameStartIndex + rendererContext.bufferContext.frameUsedCount) % rendererContext.bufferContext.totalFrameCount
        let totalFrameCount = rendererContext.bufferContext.totalFrameCount
        let currentUsed = rendererContext.bufferContext.frameUsedCount
        rendererContext.lock.unlock()

        // Calculate actual space available
        let actualFramesLeft = totalFrameCount - currentUsed
        let framesToCopy = min(UInt32(outputBuffer.frameLength), actualFramesLeft)

        guard let sourceData = outputBuffer.audioBufferList.pointee.mBuffers.mData?.assumingMemoryBound(to: UInt8.self) else { return }
        let bytesPerFrame = Int(rendererContext.bufferContext.sizeInBytes)
        let destData = rendererContext.audioBuffer.mData?.assumingMemoryBound(to: UInt8.self)

        if currentEnd >= start {
            // Ring buffer wraps
            let framesToEnd = totalFrameCount - currentEnd
            let firstChunkFrames = min(framesToCopy, framesToEnd)
            let firstChunkBytes = Int(firstChunkFrames) * bytesPerFrame
            let firstChunkOffset = Int(currentEnd) * bytesPerFrame

            // Copy first chunk to end of buffer
            memcpy(destData?.advanced(by: firstChunkOffset), sourceData, firstChunkBytes)

            // Copy second chunk to start of buffer if needed
            if firstChunkFrames < framesToCopy {
                let secondChunkFrames = framesToCopy - firstChunkFrames
                let secondChunkBytes = Int(secondChunkFrames) * bytesPerFrame
                memcpy(destData, sourceData.advanced(by: firstChunkBytes), secondChunkBytes)
            }
        } else {
            // No wrap
            let chunkBytes = Int(framesToCopy) * bytesPerFrame
            let offset = Int(currentEnd) * bytesPerFrame
            memcpy(destData?.advanced(by: offset), sourceData, chunkBytes)
        }

        fillUsedFrames(framesCount: framesToCopy)
        updateProcessedPackets(inNumberPackets: framesToCopy)
    }

    /// Mark the end of the stream so the decoder knows no more bytes will be pushed
    func markEOF() {
        guard isInitialized else { return }
        decoder.markEOF()
    }

    /// Process a seek request for an Ogg Opus stream
    func processSeek() {
        guard let readingEntry = playerContext.audioReadingEntry else { return }

        guard readingEntry.calculatedBitrate() > 0.0 || (playerContext.audioPlayingEntry?.length ?? 0) > 0 else {
            return
        }

        readingEntry.seekRequest.lock.lock()
        let requestedTime = readingEntry.seekRequest.time
        readingEntry.seekRequest.lock.unlock()

        let dataOffset = Double(readingEntry.audioStreamState.dataOffset)
        let dataLengthInBytes = Double(readingEntry.audioDataLengthBytes())
        let entryDuration = readingEntry.duration()
        let duration = entryDuration < readingEntry.progress && entryDuration > 0 ? readingEntry.progress : entryDuration

        guard duration > 0.0, duration.isFinite, requestedTime.isFinite else { return }

        var seekByteOffset = Int64(dataOffset + (requestedTime / duration) * dataLengthInBytes)
        let maxSeekOffset = readingEntry.length - (2 * Int(readingEntry.processedPacketsState.bufferSize))
        if seekByteOffset > Int64(maxSeekOffset) {
            seekByteOffset = Int64(max(0, maxSeekOffset))
        }
        if seekByteOffset < 0 {
            seekByteOffset = 0
        }

        readingEntry.lock.lock()
        readingEntry.seekTime = requestedTime
        readingEntry.lock.unlock()

        // Reset the decoder before the new bytes from the seek offset are pushed
        decoder.resetForSeek()
        audioConverter?.reset()
        bytesPushedInSession = 0
        estimationFrozen = true
        totalFramesProcessed = 0

        readingEntry.reset()
        readingEntry.seek(at: Int(seekByteOffset))
        rendererContext.waitingForDataAfterSeekFrameCount.write { $0 = 0 }
        playerContext.setInternalState(to: .waitingForDataAfterSeek)
        rendererContext.resetBuffers()
    }

    // MARK: - Helper Methods

    /// Refine the bitrate estimate of a remote stream from consumed bytes and the last decoded granule
    private func updateRemoteBitrateIfNeeded(entry: AudioEntry) {
        guard !isLocalFile, !estimationFrozen else { return }

        let buffered = decoder.bufferedBytes()
        let consumed = max(0, bytesPushedInSession - buffered - estimationBaseBytes)
        guard consumed >= minimumBytesForBitrateEstimate else { return }

        let lastGranule = decoder.lastGranule
        guard lastGranule > estimationBaseGranule else { return }

        let duration = Double(lastGranule - estimationBaseGranule) / Double(decoder.sampleRate)
        guard duration > 0 else { return }

        let estimatedBitrate = Double(consumed) * 8.0 / duration
        guard estimatedBitrate.isFinite, estimatedBitrate > 0 else { return }

        entry.lock.lock()
        entry.audioStreamState.bitRate = estimatedBitrate
        entry.lock.unlock()
    }

    /// Update the processed packets information
    /// - Parameter inNumberPackets: The number of packets processed
    private func updateProcessedPackets(inNumberPackets: UInt32) {
        guard let readingEntry = playerContext.audioReadingEntry else { return }
        let processedPackCount = readingEntry.processedPacketsState.count
        let maxPackets = 4096

        if processedPackCount < maxPackets {
            let count = min(Int(inNumberPackets), maxPackets - Int(processedPackCount))
            let packetSize: UInt32 = UInt32(readingEntry.audioStreamFormat.mBytesPerFrame)

            readingEntry.lock.lock()
            readingEntry.processedPacketsState.sizeTotal += (packetSize * UInt32(count))
            readingEntry.processedPacketsState.count += UInt32(count)
            readingEntry.lock.unlock()
        }
    }

    /// Advances the processed frames for buffer and reading entry
    /// - Parameter framesCount: The number of frames to advance
    @inline(__always)
    private func fillUsedFrames(framesCount: UInt32) {
        rendererContext.lock.lock()
        rendererContext.bufferContext.frameUsedCount += framesCount
        rendererContext.lock.unlock()

        playerContext.audioReadingEntry?.lock.lock()
        playerContext.audioReadingEntry?.framesState.queued += Int(framesCount)
        playerContext.audioReadingEntry?.lock.unlock()
    }

    /// Clean up allocated buffers
    private func cleanupBuffers() {
        pcmBuffer = nil
    }
}
