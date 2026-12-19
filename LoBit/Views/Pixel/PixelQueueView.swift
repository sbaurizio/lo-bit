// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import OSLog
import SwiftUI

/// Pixel-art Queue screen (prototype 05, style C): Now Playing panel, Shuffle / Repeat / Endless
/// toggles, drag-reorderable Up Next list with swipe removal and 5-second Undo toast, Smart Shuffle
/// panel and the empty-queue state with Anna. Presented as a full-height sheet from the player.
struct PixelQueueView: View {
    @Environment(\.appContainer) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var toast: PixelQueueToastState? = nil
    @State private var toastDismissTask: Task<Void, Never>? = nil
    @State private var showActionDialog = false
    @State private var actionIndex = 0
    @State private var actionIsNextRow = false

    var body: some View {
        ZStack {
            PixelGridBackground()

            if let playerState = container?.playerState {
                if playerState.queue.isEmpty {
                    emptyState
                } else {
                    queueContent(playerState)
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .pixelScanlines()
        .overlay(alignment: .bottom) {
            toastOverlay
        }
        .animation(.easeOut(duration: 0.2), value: toast?.id)
        .pixelMenuActionSheet(
            "Track options",
            isPresented: $showActionDialog,
            actions: trackActions
        )
        .onDisappear {
            toastDismissTask?.cancel()
        }
    }

    /// Actions of the Queue "Track options" bottom sheet (Play, Play Next on rows after the first
    /// Up Next row, Remove from Queue). Cancel is appended by the sheet.
    private var trackActions: [PixelMenuAction] {
        var actions: [PixelMenuAction] = [
            PixelMenuAction("Play") {
                playFromQueue(at: actionIndex)
            }
        ]
        if !actionIsNextRow {
            actions.append(PixelMenuAction("Play Next") {
                playNextFromQueue(at: actionIndex)
            })
        }
        actions.append(PixelMenuAction("Remove from Queue", role: .destructive) {
            removeUpNext(at: actionIndex)
        })
        return actions
    }

    // MARK: - Layout

    private var emptyState: some View {
        VStack(spacing: 0) {
            headerBar(centeredKicker: "Queue")
            ScrollView {
                PixelQueueEmptyState()
                    .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .pixelReadableWidth()
    }

    private func queueContent(_ playerState: PlayerState) -> some View {
        let upNextCount = max(playerState.queue.count - playerState.currentIndex - 1, 0)
        return VStack(spacing: 0) {
            headerBar(centeredKicker: nil)
            titleRow(clearDisabled: upNextCount == 0)
            queueList(playerState)
        }
        .pixelReadableWidth()
    }

    private func headerBar(centeredKicker: LocalizedStringKey?) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return ZStack {
            if let centeredKicker {
                Text(centeredKicker)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            HStack(spacing: 0) {
                Button {
                    dismiss()
                } label: {
                    PixelIcon(.chevronDown, size: 32, color: text)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close queue")
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }

    private func titleRow(clearDisabled: Bool) -> some View {
        let palette = ThemeStore.shared.palette
        let clearColor = Color(pixelHex: clearDisabled ? palette.line : palette.accent)

        return HStack(alignment: .center, spacing: 8) {
            PixelBigTitle("Queue")
            Button {
                clearUpNext()
            } label: {
                Text("Clear")
                    .pixelFont(.body)
                    .foregroundStyle(clearColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(clearDisabled)
            .accessibilityLabel("Clear queue")
        }
        .padding(.horizontal, 16)
    }

    private func queueList(_ playerState: PlayerState) -> some View {
        let palette = ThemeStore.shared.palette
        let queue = playerState.queue
        let currentIndex = playerState.currentIndex
        let upNext = Array(queue.dropFirst(currentIndex + 1))
        let current = playerState.currentTrack
            ?? (queue.indices.contains(currentIndex) ? queue[currentIndex] : nil)
        let isPlaying = playerState.playbackState == .playing || playerState.playbackState == .loading

        return List {
            if let current {
                PixelQueueNowPlayingPanel(song: current, isPlaying: isPlaying)
                    .padding(.top, 4)
                    .pixelQueueListRow()
            }

            controlsRow(playerState)
                .pixelQueueListRow()

            upNextHeader(upNext: upNext)
                .pixelQueueListRow()

            ForEach(Array(upNext.enumerated()), id: \.offset) { offset, song in
                let absoluteIndex = currentIndex + 1 + offset
                PixelQueueUpNextRow(
                    song: song,
                    showsDivider: offset < upNext.count - 1,
                    onTap: { openActions(at: absoluteIndex, isNextRow: offset == 0) }
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        removeUpNext(at: absoluteIndex)
                    } label: {
                        Label("Remove", systemImage: "minus.circle")
                    }
                    .tint(Color(pixelHex: palette.accent2))
                }
                .pixelQueueListRow()
            }
            .onMove { source, destination in
                // Same absolute-index maths as InlineQueueList: native offset-based reorder,
                // duplicate-safe; destination is the moveInQueue toOffset.
                guard let relativeSource = source.first else { return }
                let absoluteSource = currentIndex + 1 + relativeSource
                let absoluteDestination = currentIndex + 1 + destination
                HapticFeedback.light.trigger()
                Task { await container?.playerService.moveInQueue(fromIndex: absoluteSource, toIndex: absoluteDestination) }
            }

            smartShuffleSection(playerState)
                .pixelQueueListRow()
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
    }

    // MARK: - Sections

    private func controlsRow(_ playerState: PlayerState) -> some View {
        let shuffleValue: LocalizedStringKey = playerState.isShuffled ? "On" : "Off"
        let endlessValue: LocalizedStringKey = playerState.isAutoExtendEnabled ? "On" : "Off"
        let repeatValue: LocalizedStringKey
        switch playerState.repeatMode {
        case .off: repeatValue = "Off"
        case .all: repeatValue = "All"
        case .one: repeatValue = "One"
        }

        return HStack(spacing: 8) {
            PixelQueueModeButton(
                icon: .shuffle,
                title: "Shuffle",
                value: shuffleValue,
                isOn: playerState.isShuffled,
                showsOneBadge: false,
                action: {
                    HapticFeedback.light.trigger()
                    Task { await container?.playerService.toggleShuffle() }
                }
            )
            PixelQueueModeButton(
                icon: .`repeat`,
                title: "Repeat",
                value: repeatValue,
                isOn: playerState.repeatMode != .off,
                showsOneBadge: playerState.repeatMode == .one,
                action: {
                    HapticFeedback.light.trigger()
                    Task { await container?.playerService.setRepeatMode(playerState.repeatMode.next) }
                }
            )
            PixelQueueModeButton(
                icon: .infinity,
                title: "Endless",
                value: endlessValue,
                isOn: playerState.isAutoExtendEnabled,
                showsOneBadge: false,
                action: {
                    HapticFeedback.light.trigger()
                    Task { await container?.playerService.setAutoExtendEnabled(!playerState.isAutoExtendEnabled) }
                }
            )
        }
        .padding(.top, 12)
    }

    private func upNextHeader(upNext: [DisplayableSong]) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let totalSeconds = upNext.reduce(0.0) { $0 + max($1.duration, 0) }
        let minutes = Int((totalSeconds / 60).rounded())
        let summary: LocalizedStringKey
        if upNext.isEmpty {
            summary = "Nothing queued"
        } else if upNext.count == 1 {
            summary = "1 track · \(minutes) min"
        } else {
            summary = "\(upNext.count) tracks · \(minutes) min"
        }

        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Up Next")
            Text(summary)
                .pixelFont(.label)
                .foregroundStyle(dim)
                .lineLimit(1)
                .padding(.bottom, 6)
        }
    }

    private func smartShuffleSection(_ playerState: PlayerState) -> some View {
        let autoAdded: Int = {
            guard let end = playerState.originalQueueEndIndex else { return 0 }
            return max(0, playerState.queue.count - end)
        }()
        return VStack(alignment: .leading, spacing: 0) {
            PixelSectionHeader("Smart Shuffle")
            PixelQueueSmartShufflePanel(
                isActive: playerState.isSmartShuffleActive,
                autoAddedCount: autoAdded,
                onToggle: {
                    Task { await SmartShuffleControl.toggle(container) }
                }
            )
        }
        .padding(.bottom, 24)
    }

    // MARK: - Toast

    @ViewBuilder
    private var toastOverlay: some View {
        if let toast {
            PixelQueueToastView(
                message: toast.message,
                showsUndo: toast.undo != nil,
                onUndo: {
                    let action = toast.undo
                    dismissToast()
                    action?()
                }
            )
            .pixelReadableWidth(480)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func presentToast(_ message: LocalizedStringKey, undo: (() -> Void)? = nil) {
        toastDismissTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            toast = PixelQueueToastState(message: message, undo: undo)
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                toast = nil
            }
        }
    }

    private func dismissToast() {
        toastDismissTask?.cancel()
        toastDismissTask = nil
        withAnimation(.easeOut(duration: 0.2)) {
            toast = nil
        }
    }

    // MARK: - Actions

    private func openActions(at absoluteIndex: Int, isNextRow: Bool) {
        actionIndex = absoluteIndex
        actionIsNextRow = isNextRow
        showActionDialog = true
    }

    private func playFromQueue(at absoluteIndex: Int) {
        guard let service = container?.playerService,
              let playerState = container?.playerState,
              playerState.queue.indices.contains(absoluteIndex) else { return }
        let queue = playerState.queue
        HapticFeedback.medium.trigger()
        Task {
            do {
                try await service.play(tracks: queue, startIndex: absoluteIndex)
            } catch {
                Logger.player.error("[PLAYBACK] play failed: \(error, privacy: .public)")
            }
        }
    }

    /// A row already in the queue moves up instead of adding a copy, as in InlineQueueList.
    private func playNextFromQueue(at absoluteIndex: Int) {
        guard let service = container?.playerService,
              let playerState = container?.playerState else { return }
        let destination = playerState.currentIndex + 1
        guard absoluteIndex != destination else { return }
        HapticFeedback.light.trigger()
        Task { await service.moveInQueue(fromIndex: absoluteIndex, toIndex: destination) }
    }

    private func removeUpNext(at absoluteIndex: Int) {
        guard let service = container?.playerService,
              let playerState = container?.playerState,
              absoluteIndex > playerState.currentIndex,
              absoluteIndex < playerState.queue.count else { return }
        let song = playerState.queue[absoluteIndex]
        HapticFeedback.light.trigger()
        Task {
            let countBeforeRemoval = playerState.queue.count
            await service.removeFromQueue(at: absoluteIndex)
            guard playerState.queue.count < countBeforeRemoval else { return }
            let message: LocalizedStringKey = "Removed “\(song.title)”"
            presentToast(message, undo: {
                Task {
                    // addToQueue appends the song at the end; moveInQueue then puts it back at its
                    // old absolute index (fromIndex > toIndex lands exactly at toIndex, and the
                    // fromIndex == toIndex guard makes "already at the end" a no-op).
                    let countBefore = playerState.queue.count
                    await service.addToQueue(song)
                    let countAfter = playerState.queue.count
                    guard countAfter == countBefore + 1 else { return }
                    let target = min(max(absoluteIndex, 0), countAfter - 1)
                    await service.moveInQueue(fromIndex: countAfter - 1, toIndex: target)
                }
            })
        }
    }

    private func clearUpNext() {
        guard let service = container?.playerService,
              let playerState = container?.playerState else { return }
        let queue = playerState.queue
        let start = playerState.currentIndex + 1
        guard start < queue.count else { return }
        let cleared = Array(queue[start...])
        HapticFeedback.light.trigger()
        Task {
            let countBeforeClear = playerState.queue.count
            // Descending absolute indices stay valid as the queue shrinks.
            for index in stride(from: queue.count - 1, through: start, by: -1) {
                await service.removeFromQueue(at: index)
            }
            guard playerState.queue.count < countBeforeClear else { return }
            let message: LocalizedStringKey
            if cleared.count == 1 {
                message = "Cleared 1 track"
            } else {
                message = "Cleared \(cleared.count) tracks"
            }
            presentToast(message, undo: {
                Task {
                    // Everything after the current track was removed, so appending the cleared
                    // songs in order restores the original queue exactly.
                    await service.addToQueue(cleared)
                }
            })
        }
    }
}

/// The message and optional Undo action of the currently visible pixel toast.
private struct PixelQueueToastState {
    let message: LocalizedStringKey
    let undo: (() -> Void)?
    let id = UUID()
}
