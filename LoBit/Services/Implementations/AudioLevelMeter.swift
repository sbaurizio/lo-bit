// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Accelerate
import AudioStreaming
import AVFoundation
import Dispatch
import Foundation
import Observation
import os
import QuartzCore

/// Observable spectrum levels published for the equalizer UI.
///
/// Written only on the main actor by the polling loop driven by `AudioLevelMeter`, at about
/// 30 Hz. Views that read `bands` follow the music without ever touching the audio thread.
@Observable
@MainActor
final class AudioLevels {
    /// Smoothed 0...1 levels, one per log-spaced band ordered low → high.
    private(set) var bands: [Float] = Array(repeating: 0, count: AudioLevelMeter.bandCount)
    /// True while buffers from the live audio engine are feeding the meter.
    private(set) var isLive = false

    @ObservationIgnored private var pollTask: Task<Void, Never>?

    /// Called on the main actor by the meter the first time a buffer arrives after idle.
    func consumerDidWake(from meter: AudioLevelMeter) {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            guard let self else { return }
            await self.poll(meter: meter)
        }
    }

    private func poll(meter: AudioLevelMeter) async {
        var current = bands
        while !Task.isCancelled {
            let reading = meter.read()
            var peak: Float = 0
            if reading.isLive {
                current = reading.levels
                if !isLive { isLive = true }
                if current != bands { bands = current }
            } else {
                // Audio stopped (paused, stopped, buffering): let the bars fall to zero, then park.
                for index in 0..<current.count {
                    let decayed = current[index] * Self.decayFactor
                    current[index] = decayed < Self.silenceThreshold ? 0 : decayed
                    peak = max(peak, current[index])
                }
                if peak <= 0 {
                    if isLive || bands.contains(where: { $0 > 0 }) {
                        isLive = false
                        bands = Array(repeating: 0, count: AudioLevelMeter.bandCount)
                    }
                    current = Array(repeating: 0, count: AudioLevelMeter.bandCount)
                    if !meter.endPollingIfSilent() {
                        pollTask = nil
                        return
                    }
                } else {
                    bands = current
                }
            }
            try? await Task.sleep(for: .milliseconds(Self.pollIntervalMilliseconds))
        }
        pollTask = nil
    }

    private static let pollIntervalMilliseconds = 33
    private static let decayFactor: Float = 0.8
    private static let silenceThreshold: Float = 0.004
}

/// Thread-safe audio spectrum analyser that feeds the pixel equalizer from the real output.
///
/// `process(buffer:)` runs on the audio thread (AudioStreaming's mixer tap): it mixes the buffer
/// down to mono, runs a 1024-point vDSP FFT with Accelerate and folds the spectrum into
/// log-spaced bands with fast attack / slow release smoothing. It uses only preallocated scratch
/// memory and a tiny unfair lock to hand the latest snapshot to the main actor; the main actor
/// polls that snapshot at ~30 Hz, so there is no main-actor hop per buffer. The single wake-up
/// dispatch happens only when audio starts after being idle.
nonisolated final class AudioLevelMeter: @unchecked Sendable {
    /// Band count, matching the 12 bars of the player equalizer.
    static let bandCount = 12

    private static let fftSize = 1024
    private static let complexCount = fftSize / 2
    /// Buffers are considered live while the newest one is at most this old (seconds).
    private static let liveWindow: Double = 0.16
    /// Spectrum range mapped to 0...1: floor → 0, floor + range → 1.
    private static let floorDecibels: Float = -60
    private static let rangeDecibels: Float = 45
    /// Per-band dB lift so the higher bands of typical music stay visible.
    private static let tiltPerBand: Float = 0.6
    /// Per-buffer exponential smoothing (tap rate ≈ 43–47 Hz).
    private static let attack: Float = 0.65
    private static let release: Float = 0.16
    private static let minFrequency: Double = 45
    private static let maxFrequency: Double = 16000

    private let levels: AudioLevels
    private let shared: OSAllocatedUnfairLock<AudioLevelSharedState>

    // Reusable scratch memory. Only touched inside `process(buffer:)`, which the mixer tap calls
    // serially, so no synchronisation is needed for it.
    private let mono: UnsafeMutablePointer<Float>
    private let window: UnsafeMutablePointer<Float>
    private let windowed: UnsafeMutablePointer<Float>
    private let real: UnsafeMutablePointer<Float>
    private let imag: UnsafeMutablePointer<Float>
    private let magnitudes: UnsafeMutablePointer<Float>
    private let smoothed: UnsafeMutablePointer<Float>
    private let fftSetup: FFTSetup?
    private let log2n: vDSP_Length
    private let powerNormalization: Float
    private var bandLo: [Int]
    private var bandHi: [Int]
    private var configuredSampleRate: Double = 0
    private var lastProcessTime: Double = 0

    init(levels: AudioLevels) {
        self.levels = levels
        self.shared = OSAllocatedUnfairLock(initialState: AudioLevelSharedState())
        let fftSize = Self.fftSize
        let complexCount = Self.complexCount
        self.mono = UnsafeMutablePointer<Float>.allocate(capacity: fftSize)
        self.window = UnsafeMutablePointer<Float>.allocate(capacity: fftSize)
        self.windowed = UnsafeMutablePointer<Float>.allocate(capacity: fftSize)
        self.real = UnsafeMutablePointer<Float>.allocate(capacity: complexCount)
        self.imag = UnsafeMutablePointer<Float>.allocate(capacity: complexCount)
        self.magnitudes = UnsafeMutablePointer<Float>.allocate(capacity: complexCount)
        self.smoothed = UnsafeMutablePointer<Float>.allocate(capacity: Self.bandCount)
        self.mono.initialize(repeating: 0, count: fftSize)
        self.window.initialize(repeating: 0, count: fftSize)
        self.windowed.initialize(repeating: 0, count: fftSize)
        self.real.initialize(repeating: 0, count: complexCount)
        self.imag.initialize(repeating: 0, count: complexCount)
        self.magnitudes.initialize(repeating: 0, count: complexCount)
        self.smoothed.initialize(repeating: 0, count: Self.bandCount)
        let log2n = vDSP_Length(fftSize.trailingZeroBitCount)
        self.log2n = log2n
        self.fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        self.powerNormalization = 1 / Float(fftSize * fftSize)
        self.bandLo = Array(repeating: 0, count: Self.bandCount)
        self.bandHi = Array(repeating: 0, count: Self.bandCount)
        vDSP_hann_window(window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        configureBands(sampleRate: 44100)
    }

    deinit {
        if let fftSetup {
            vDSP_destroy_fftsetup(fftSetup)
        }
        mono.deallocate()
        window.deallocate()
        windowed.deallocate()
        real.deallocate()
        imag.deallocate()
        magnitudes.deallocate()
        smoothed.deallocate()
    }

    /// Builds the `FrameFiltering` callback that feeds this meter.
    static func filterCallback(for meter: AudioLevelMeter) -> FilterCallback {
        let filter: FilterCallback = { buffer, _ in
            meter.process(buffer: buffer)
        }
        return filter
    }

    /// Snapshot for the main actor: fresh levels when buffers arrived recently, otherwise not live.
    fileprivate func read() -> AudioLevelReading {
        let now = CACurrentMediaTime()
        return shared.withLock { state in
            guard state.lastBufferTime > 0, now - state.lastBufferTime < Self.liveWindow else {
                return AudioLevelReading(levels: [], isLive: false)
            }
            var copy = [Float](repeating: 0, count: Self.bandCount)
            for band in 0..<Self.bandCount {
                copy[band] = state.levels[band]
            }
            return AudioLevelReading(levels: copy, isLive: true)
        }
    }

    /// Marks the polling consumer asleep unless audio arrived meanwhile. Returns true when it arrived.
    fileprivate func endPollingIfSilent() -> Bool {
        let now = CACurrentMediaTime()
        return shared.withLock { state in
            if state.lastBufferTime > 0, now - state.lastBufferTime < Self.liveWindow {
                return true
            }
            state.consumerAwake = false
            return false
        }
    }

    /// Consumes one tap buffer on the audio thread. Allocation-free.
    func process(buffer: AVAudioPCMBuffer) {
        guard let setup = fftSetup else { return }
        guard let channelData = buffer.floatChannelData else { return }
        let format = buffer.format
        let channelCount = Int(format.channelCount)
        let frameCount = Int(buffer.frameLength)
        let frames = min(frameCount, Self.fftSize)
        guard channelCount > 0, frames > 0 else { return }

        let now = CACurrentMediaTime()
        if lastProcessTime > 0, now - lastProcessTime > 0.3 {
            // Resuming after a pause: start from silence instead of the stale bar heights.
            for band in 0..<Self.bandCount {
                smoothed[band] = 0
            }
        }
        lastProcessTime = now

        // Mono mix into the reusable scratch buffer.
        let scale = 1 / Float(channelCount)
        if format.isInterleaved {
            let samples = channelData[0]
            for frame in 0..<frames {
                let base = frame * channelCount
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += samples[base + channel]
                }
                mono[frame] = sum * scale
            }
        } else {
            for frame in 0..<frames {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += channelData[channel][frame]
                }
                mono[frame] = sum * scale
            }
        }
        if frames < Self.fftSize {
            vDSP_vclr(mono.advanced(by: frames), 1, vDSP_Length(Self.fftSize - frames))
        }
        if abs(format.sampleRate - configuredSampleRate) > 1 {
            configureBands(sampleRate: format.sampleRate)
        }

        vDSP_vmul(mono, 1, window, 1, windowed, 1, vDSP_Length(Self.fftSize))
        var split = DSPSplitComplex(realp: real, imagp: imag)
        let complexInput = UnsafeRawPointer(windowed).assumingMemoryBound(to: DSPComplex.self)
        vDSP_ctoz(complexInput, 2, &split, 1, vDSP_Length(Self.complexCount))
        vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
        vDSP_zvmags(&split, 1, magnitudes, 1, vDSP_Length(Self.complexCount))

        // Fold FFT bins into log-spaced bands and smooth each band.
        for band in 0..<Self.bandCount {
            let lo = bandLo[band]
            let hi = bandHi[band]
            var powerSum: Float = 0
            if lo < hi {
                for bin in lo..<hi {
                    powerSum += magnitudes[bin]
                }
            }
            let power = powerSum * powerNormalization
            let decibels = Float(10.0 * log10(Double(max(power, 1e-12)))) + Float(band) * Self.tiltPerBand
            let target = min(1, max(0, (decibels - Self.floorDecibels) / Self.rangeDecibels))
            let current = smoothed[band]
            let coefficient = target > current ? Self.attack : Self.release
            smoothed[band] = current + (target - current) * coefficient
        }

        let shouldWake = shared.withLock { state -> Bool in
            for band in 0..<Self.bandCount {
                state.levels[band] = self.smoothed[band]
            }
            state.lastBufferTime = now
            if !state.consumerAwake {
                state.consumerAwake = true
                return true
            }
            return false
        }
        if shouldWake {
            let store = levels
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    store.consumerDidWake(from: self)
                }
            }
        }
    }

    private func configureBands(sampleRate: Double) {
        configuredSampleRate = sampleRate
        let binWidth = sampleRate / Double(Self.fftSize)
        let top = min(Self.maxFrequency, sampleRate * 0.45)
        guard binWidth > 0, top > Self.minFrequency else { return }
        let logRatio = log(top / Self.minFrequency)
        let bandCount = Self.bandCount
        for band in 0..<bandCount {
            let f0 = Self.minFrequency * exp(logRatio * Double(band) / Double(bandCount))
            let f1 = Self.minFrequency * exp(logRatio * Double(band + 1) / Double(bandCount))
            var lo = Int((f0 / binWidth).rounded())
            var hi = Int((f1 / binWidth).rounded())
            lo = max(1, min(Self.complexCount - 1, lo))
            hi = max(lo + 1, min(Self.complexCount, hi))
            bandLo[band] = lo
            bandHi[band] = hi
        }
    }
}

fileprivate nonisolated struct AudioLevelSharedState: Sendable {
    var levels: [Float] = Array(repeating: 0, count: AudioLevelMeter.bandCount)
    var lastBufferTime: Double = 0
    var consumerAwake: Bool = false
}

fileprivate nonisolated struct AudioLevelReading: Sendable {
    let levels: [Float]
    let isLive: Bool
}
