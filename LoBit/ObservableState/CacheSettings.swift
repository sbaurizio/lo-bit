// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import Observation

/// User-configurable cache preferences persisted in UserDefaults.
/// @Observable so SettingsView updates live when the user changes settings.
/// Injected into AppContainer; services read values via MainActor.run when needed.
@Observable
@MainActor
final class CacheSettings {
    // MARK: - Storage (observation ignored)

    @ObservationIgnored private var _maxTracks: Int
    @ObservationIgnored private var _cacheFormat: CacheFormat
    @ObservationIgnored private var _cacheOverCellular: Bool
    @ObservationIgnored private var _downloadFormat: DownloadFormat
    @ObservationIgnored private var _downloadConvertsOnlyFLAC: Bool

    // MARK: - Visible properties (manual observation hooks)

    var maxTracks: Int {
        get {
            access(keyPath: \.maxTracks)
            return _maxTracks
        }
        set {
            let clamped = max(Self.minMaxTracks, min(Self.maxMaxTracks, newValue))
            withMutation(keyPath: \.maxTracks) {
                _maxTracks = clamped
            }
            UserDefaults.standard.set(clamped, forKey: Self.maxTracksKey)
        }
    }

    var cacheFormat: CacheFormat {
        get {
            access(keyPath: \.cacheFormat)
            return _cacheFormat
        }
        set {
            withMutation(keyPath: \.cacheFormat) {
                _cacheFormat = newValue
            }
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.cacheFormatKey)
        }
    }

    var cacheOverCellular: Bool {
        get {
            access(keyPath: \.cacheOverCellular)
            return _cacheOverCellular
        }
        set {
            withMutation(keyPath: \.cacheOverCellular) {
                _cacheOverCellular = newValue
            }
            UserDefaults.standard.set(newValue, forKey: Self.cacheOverCellularKey)
        }
    }

    /// The audio format explicit (offline) downloads are fetched at. Independent of the
    /// sliding-window cache format above — `DownloadService` reads it per download.
    var downloadFormat: DownloadFormat {
        get {
            access(keyPath: \.downloadFormat)
            return _downloadFormat
        }
        set {
            withMutation(keyPath: \.downloadFormat) {
                _downloadFormat = newValue
            }
            UserDefaults.standard.set(newValue.rawValue, forKey: Self.downloadFormatKey)
        }
    }

    /// When on, only FLAC files are converted to `downloadFormat`; every other file is
    /// downloaded as the original. No effect when `downloadFormat` is `.original`.
    var downloadConvertsOnlyFLAC: Bool {
        get {
            access(keyPath: \.downloadConvertsOnlyFLAC)
            return _downloadConvertsOnlyFLAC
        }
        set {
            withMutation(keyPath: \.downloadConvertsOnlyFLAC) {
                _downloadConvertsOnlyFLAC = newValue
            }
            UserDefaults.standard.set(newValue, forKey: Self.downloadConvertsOnlyFLACKey)
        }
    }

    // MARK: - Defaults & keys

    static let defaultMaxTracks: Int = 10
    static let minMaxTracks: Int = 1
    static let maxMaxTracks: Int = 10
    static let defaultFormat: CacheFormat = .matchStream
    static let defaultCacheOverCellular: Bool = false
    static let defaultDownloadFormat: DownloadFormat = .default

    private static let maxTracksKey = "lo-bit.cache.maxTracks"
    private static let cacheFormatKey = "lo-bit.cache.format"
    private static let cacheOverCellularKey = "lo-bit.cache.cellular"
    private static let downloadFormatKey = "lo-bit.download.format"
    private static let downloadConvertsOnlyFLACKey = "lo-bit.download.convertsOnlyFlac"

    // MARK: - Init

    init() {
        let loadedMaxTracks = UserDefaults.standard.integer(forKey: Self.maxTracksKey)
        self._maxTracks = (loadedMaxTracks == 0)
            ? Self.defaultMaxTracks
            : max(Self.minMaxTracks, min(Self.maxMaxTracks, loadedMaxTracks))

        let loadedFormatRaw = UserDefaults.standard.string(forKey: Self.cacheFormatKey)
        self._cacheFormat = CacheFormat(rawValue: loadedFormatRaw ?? "") ?? Self.defaultFormat

        self._cacheOverCellular = UserDefaults.standard.bool(forKey: Self.cacheOverCellularKey)

        let loadedDownloadFormatRaw = UserDefaults.standard.string(forKey: Self.downloadFormatKey)
        self._downloadFormat = DownloadFormat(rawValue: loadedDownloadFormatRaw ?? "") ?? Self.defaultDownloadFormat
        self._downloadConvertsOnlyFLAC = UserDefaults.standard.bool(forKey: Self.downloadConvertsOnlyFLACKey)
    }
}
