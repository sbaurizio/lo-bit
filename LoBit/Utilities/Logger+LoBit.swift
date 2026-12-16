// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import OSLog

// All properties are `nonisolated` to prevent SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor
// from implicitly isolating them, which would cause concurrency warnings when accessed
// from non-MainActor contexts (actors, background tasks, etc.). Logger is Sendable.
extension Logger {
    nonisolated static let server     = Logger(subsystem: "com.sbaurizio.lobit.server",     category: "ServerService")
    nonisolated static let player     = Logger(subsystem: "com.sbaurizio.lobit.player",     category: "PlayerService")
    /// Opt-in audio-session diagnostics (AudioSessionLog). Same subsystem as `player` so one Console filter shows both.
    nonisolated static let audioSession = Logger(subsystem: "com.sbaurizio.lobit.player",   category: "AudioSession")
    nonisolated static let library    = Logger(subsystem: "com.sbaurizio.lobit.library",    category: "LibraryService")
    nonisolated static let cache      = Logger(subsystem: "com.sbaurizio.lobit.cache",      category: "AudioStreamCache")
    nonisolated static let download   = Logger(subsystem: "com.sbaurizio.lobit.download",   category: "DownloadService")
    nonisolated static let resolver   = Logger(subsystem: "com.sbaurizio.lobit.resolver",   category: "MediaResolver")
    nonisolated static let nowPlaying = Logger(subsystem: "com.sbaurizio.lobit.nowplaying", category: "NowPlayingService")
    nonisolated static let keychain   = Logger(subsystem: "com.sbaurizio.lobit.keychain",   category: "KeychainService")
    nonisolated static let network     = Logger(subsystem: "com.sbaurizio.lobit.network",    category: "NetworkMonitor")
    nonisolated static let ui         = Logger(subsystem: "com.sbaurizio.lobit.ui",         category: "UI")
    nonisolated static let favorites   = Logger(subsystem: "com.sbaurizio.lobit.favorites",  category: "FavoritesService")
    nonisolated static let pin         = Logger(subsystem: "com.sbaurizio.lobit.pin",        category: "PinService")
    nonisolated static let session     = Logger(subsystem: "com.sbaurizio.lobit.session",    category: "PlaybackSessionService")
    nonisolated static let playlist    = Logger(subsystem: "com.sbaurizio.lobit.playlist",   category: "PlaylistService")
    nonisolated static let radio       = Logger(subsystem: "com.sbaurizio.lobit.radio",      category: "RadioService")
    nonisolated static let share       = Logger(subsystem: "com.sbaurizio.lobit.share",      category: "ShareService")
    nonisolated static let discover      = Logger(subsystem: "com.sbaurizio.lobit.discover",      category: "DiscoverViewModel")
    nonisolated static let dominantColor = Logger(subsystem: "com.sbaurizio.lobit.dominantColor", category: "DominantColorExtractor")
    nonisolated static let stats         = Logger(subsystem: "com.sbaurizio.lobit.stats",         category: "StatsService")
    nonisolated static let wrapped       = Logger(subsystem: "com.sbaurizio.lobit.wrapped",       category: "WrappedPlaylistService")
    nonisolated static let wrappedStory  = Logger(subsystem: "com.sbaurizio.lobit.wrappedstory",  category: "WrappedStoryPlayer")
    nonisolated static let lyrics        = Logger(subsystem: "com.sbaurizio.lobit.lyrics",        category: "LyricsService")
    nonisolated static let moodPlaylists = Logger(subsystem: "com.sbaurizio.lobit.moodplaylists", category: "MoodPlaylistService")
    nonisolated static let widget           = Logger(subsystem: "com.sbaurizio.lobit.widget",           category: "WidgetSyncService")
    nonisolated static let recommendations  = Logger(subsystem: "com.sbaurizio.lobit.recommendations",  category: "RecommendationService")
    nonisolated static let listenBrainz     = Logger(subsystem: "com.sbaurizio.lobit.listenbrainz",     category: "ListenBrainz")
    nonisolated static let integrations       = Logger(subsystem: "com.sbaurizio.lobit.integrations",       category: "Integrations")
    nonisolated static let externalArtwork    = Logger(subsystem: "com.sbaurizio.lobit.externalartwork",    category: "ExternalArtworkCache")
    nonisolated static let artistArtwork      = Logger(subsystem: "com.sbaurizio.lobit.artistartwork",      category: "ExternalArtistImageResolver")
    nonisolated static let httpTransport      = Logger(subsystem: "com.sbaurizio.lobit.transport",          category: "CustomHeadersTransport")
    nonisolated static let artworkCache       = Logger(subsystem: "com.sbaurizio.lobit.artworkcache",       category: "ArtworkCache")
    nonisolated static let settings           = Logger(subsystem: "com.sbaurizio.lobit.settings",           category: "Settings")
    nonisolated static let boot               = Logger(subsystem: "com.sbaurizio.lobit.boot",               category: "Boot")
    nonisolated static let migration          = Logger(subsystem: "com.sbaurizio.lobit.migration",          category: "Migration")
    nonisolated static let crossfade          = Logger(subsystem: "com.sbaurizio.lobit.crossfade",          category: "Crossfade")
    nonisolated static let carPlay            = Logger(subsystem: "com.sbaurizio.lobit.carplay",            category: "CarPlay")
}
