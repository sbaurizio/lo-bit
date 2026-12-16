// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(macOS)
import SwiftUI

struct LoBitCommands: Commands {
    /// Passed in rather than read from the environment: a `Commands` body sits outside the
    /// view hierarchy, so it has no `appContainer`. Same shape as `LoBitSettingsScene`.
    let container: AppContainer?

    /// Seeking is meaningless without a track, and impossible on a live stream.
    private var seekUnavailable: Bool {
        guard let state = container?.playerState else { return true }
        return state.currentTrack == nil || state.isLiveStream
    }

    var body: some Commands {
        CommandMenu("Playback") {
            Button("Play / Pause") {
                NotificationCenter.default.post(name: .loBitTogglePlayPause, object: nil)
            }
            .keyboardShortcut(.space, modifiers: [])

            Divider()

            Button("Next Track") {
                NotificationCenter.default.post(name: .loBitSkipNext, object: nil)
            }
            .keyboardShortcut(.rightArrow, modifiers: [])

            Button("Previous Track") {
                NotificationCenter.default.post(name: .loBitSkipPrevious, object: nil)
            }
            .keyboardShortcut(.leftArrow, modifiers: [])

            Button("Skip Back 10 Seconds") {
                NotificationCenter.default.post(name: .loBitSeekBackward, object: nil)
            }
            .keyboardShortcut(.leftArrow, modifiers: .option)
            .disabled(seekUnavailable)

            Button("Skip Forward 10 Seconds") {
                NotificationCenter.default.post(name: .loBitSeekForward, object: nil)
            }
            .keyboardShortcut(.rightArrow, modifiers: .option)
            .disabled(seekUnavailable)

            Divider()

            Button("Toggle Shuffle") {
                NotificationCenter.default.post(name: .loBitToggleShuffle, object: nil)
            }
            .keyboardShortcut("s", modifiers: .command)

            Button("Toggle Repeat") {
                NotificationCenter.default.post(name: .loBitToggleRepeat, object: nil)
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Toggle Favorite") {
                NotificationCenter.default.post(name: .loBitToggleFavorite, object: nil)
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(container?.playerState.currentTrack == nil)

            Divider()

            Button("Show Queue") {
                NotificationCenter.default.post(name: .loBitToggleQueue, object: nil)
            }
            .keyboardShortcut("e", modifiers: .command)
        }

        CommandGroup(after: .toolbar) {
            Button("Search") {
                NotificationCenter.default.post(name: .loBitFocusSearch, object: nil)
            }
            .keyboardShortcut("f", modifiers: .command)
        }
    }
}
#endif
