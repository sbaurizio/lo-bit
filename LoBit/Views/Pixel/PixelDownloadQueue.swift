// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import Foundation
import SwiftUI

/// "In progress" section at the top of the pixel Downloads screen (prototype 09 phones 6/7):
/// header with the done/total count and "Cancel all", then one row per queued, active or failed
/// queue item with its 44-pt cover, title, "album · format", a compact 20-segment bar and state
/// text plus cancel (and Retry when failed). Hidden while the queue is empty.
struct PixelDownloadQueueSection: View {
    @Environment(\.appContainer) private var container

    var body: some View {
        if let container {
            let queue = container.downloadQueue
            let items = queue.items
            if !items.isEmpty {
                section(
                    items: items,
                    completed: queue.completedInSession,
                    total: queue.totalCount,
                    service: container.downloadService
                )
            }
        }
    }

    /// Queued rows drawn at most: a 300-song album would otherwise build 300 rows (each with a
    /// pixelated cover) and redraw them on every progress tick.
    private nonisolated static let maxQueuedRows = 20

    private func section(
        items: [DownloadQueueItem],
        completed: Int,
        total: Int,
        service: any DownloadServiceProtocol
    ) -> some View {
        var visible: [DownloadQueueItem] = []
        var queuedShown = 0
        var hiddenQueued = 0
        for item in items {
            if case .queued = item.state {
                if queuedShown < Self.maxQueuedRows {
                    queuedShown += 1
                    visible.append(item)
                } else {
                    hiddenQueued += 1
                }
            } else {
                visible.append(item)
            }
        }
        let dim = Color(pixelHex: ThemeStore.shared.palette.dim)

        return VStack(alignment: .leading, spacing: 0) {
            PixelDiscoverSectionHeaderRow("In progress · \(completed)/\(total)") {
                Button {
                    Task { await service.cancelAll() }
                } label: {
                    PixelDiscoverTextLinkLabel("Cancel all")
                }
                .buttonStyle(.plain)
            }

            PixelPanel(padding: 0) {
                LazyVStack(spacing: 0) {
                    ForEach(visible) { item in
                        PixelDownloadQueueRow(
                            item: item,
                            onCancel: {
                                Task { await service.cancel(itemId: item.id) }
                            },
                            onRetry: {
                                Task { await service.retry(itemId: item.id) }
                            }
                        )
                        .equatable()

                        if item.id != visible.last?.id || hiddenQueued > 0 {
                            PixelDivider()
                        }
                    }
                    if hiddenQueued > 0 {
                        Text("+\(hiddenQueued) more queued")
                            .pixelFont(.label)
                            .foregroundStyle(dim)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .pixelReadableWidth()
    }
}

/// One row of the "In progress" queue (prototype `.lrow.dl-row`): 44-pt cover, title,
/// "album · format", compact 20-segment bar, state text (percent / Queued / Failed — Retry) and
/// a cancel (x) button.
struct PixelDownloadQueueRow: View, Equatable {
    let item: DownloadQueueItem
    let onCancel: () -> Void
    let onRetry: () -> Void

    /// Rows redraw only when their own item changes, not on every other row's progress tick.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        HStack(alignment: .top, spacing: 10) {
            PixelCoverArt(coverArtId: item.coverArtId)
                .frame(width: 44, height: 44)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title)
                    .pixelFont(.body)
                    .foregroundStyle(text)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(verbatim: subtitle)
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .lineLimit(1)
                    .truncationMode(.tail)

                PixelDownloadQueueSegmentBar(state: item.state)
                    .padding(.top, 5)
                    .padding(.bottom, 3)

                stateContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onCancel) {
                PixelIcon(.close, size: 16, color: dim)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Cancel download of \(item.title)"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: String {
        let format = item.format.displayName
        if let album = item.album, !album.isEmpty {
            return "\(album) · \(format)"
        }
        return format
    }

    @ViewBuilder
    private var stateContent: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        switch item.state {
        case .queued:
            Text("Queued")
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .lineLimit(1)

        case .active(let progress):
            if let progress {
                let clamped = min(max(progress, 0), 1)
                Text(verbatim: "\(Int((clamped * 100).rounded()))%")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Text("Downloading…")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .lineLimit(1)
            }

        case .failed:
            HStack(spacing: 4) {
                Text("Failed —")
                    .pixelFont(.caption)
                    .foregroundStyle(accent2)
                    .lineLimit(1)
                Button(action: onRetry) {
                    Text("Retry")
                        .pixelFont(.caption)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Compact 20-segment progress bar of the queue rows (prototype `.segbar.dl-segbar`, same
/// segments as prototype 04's album download bar): accent fill with an accent2 head on the last
/// filled segment while active. Indeterminate active items (nil progress) sweep a single accent
/// segment across the bar; frozen at 8/20 when motion is reduced.
struct PixelDownloadQueueSegmentBar: View {
    let state: DownloadQueueItem.State

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private nonisolated static let segmentCount = 20
    private nonisolated static let stepInterval: TimeInterval = 0.15
    private nonisolated static let staticMovingIndex = 8

    var body: some View {
        let store = ThemeStore.shared
        let isStatic = store.reduceMotion || systemReduceMotion
        if isIndeterminate {
            if isStatic {
                bar(filledCount: 0, headIndex: nil, movingIndex: Self.staticMovingIndex)
            } else {
                TimelineView(.periodic(from: .now, by: Self.stepInterval)) { timeline in
                    let tick = Int(timeline.date.timeIntervalSinceReferenceDate / Self.stepInterval)
                    let moving = ((tick % Self.segmentCount) + Self.segmentCount) % Self.segmentCount
                    bar(filledCount: 0, headIndex: nil, movingIndex: moving)
                }
            }
        } else {
            let filled = determinateFilledCount
            bar(
                filledCount: filled,
                headIndex: isActive && filled > 0 ? filled - 1 : nil,
                movingIndex: nil
            )
        }
    }

    private var isIndeterminate: Bool {
        switch state {
        case .active(let progress):
            return progress == nil
        case .queued, .failed:
            return false
        }
    }

    private var isActive: Bool {
        switch state {
        case .active:
            return true
        case .queued, .failed:
            return false
        }
    }

    private var determinateFilledCount: Int {
        switch state {
        case .active(let progress):
            guard let progress else { return 0 }
            let clamped = min(max(progress, 0), 1)
            return Int((clamped * Double(Self.segmentCount)).rounded())
        case .queued, .failed:
            return 0
        }
    }

    /// One Canvas instead of 20 rectangle views per row.
    private func bar(filledCount: Int, headIndex: Int?, movingIndex: Int?) -> some View {
        let palette = ThemeStore.shared.palette
        let empty = Color(pixelHex: palette.bg2)
        let fill = Color(pixelHex: palette.accent)
        let head = Color(pixelHex: palette.accent2)
        let count = Self.segmentCount

        return Canvas { context, size in
            let gap: CGFloat = 2
            let width = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            guard width > 0 else { return }
            for index in 0..<count {
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                let color = Self.segmentColor(
                    index: index,
                    filledCount: filledCount,
                    headIndex: headIndex,
                    movingIndex: movingIndex,
                    empty: empty,
                    fill: fill,
                    head: head
                )
                context.fill(Path(rect), with: .color(color))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private nonisolated static func segmentColor(
        index: Int,
        filledCount: Int,
        headIndex: Int?,
        movingIndex: Int?,
        empty: Color,
        fill: Color,
        head: Color
    ) -> Color {
        if let movingIndex, index == movingIndex { return fill }
        if index < filledCount {
            if let headIndex, index == headIndex { return head }
            return fill
        }
        return empty
    }
}
#endif

#if os(iOS)
/// Trailing cue under an album/playlist download bar that says it opens the Downloads queue.
struct PixelDownloadQueueLinkHint: View {
    var body: some View {
        let accent = Color(pixelHex: ThemeStore.shared.palette.accent)
        HStack(spacing: 4) {
            Text("View queue")
                .pixelFont(.label)
                .foregroundStyle(accent)
            PixelIcon(.chevronRight, size: 12, color: accent)
        }
        .accessibilityHidden(true)
    }
}
#endif
