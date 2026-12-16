// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

// Architecture note — navigation regression guard:
// iOS uses NavigationLink(value:) + .navigationDestination(for: AlbumRecommendation.self)
// registered on this view. Do NOT switch to .navigationDestination(item:) or .sheet(item:) —
// state-driven item presentation produces duplicate-push bugs inside a pushed NavigationStack
// context. Do NOT pass a SwiftData @Model as the NavigationLink value; AlbumRecommendation
// is a plain struct and must remain so.

import SwiftUI

struct AllFreshReleasesView: View {
    @Environment(\.appContainer) private var container
    let vm: AllFreshReleasesViewModel

    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    @Namespace private var releaseZoomNamespace
    #else
    @State private var selectedRelease: AlbumRecommendation?
    #endif

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "LLLL yyyy"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        return f
    }()

    #if os(macOS)
    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 130))]
    }
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            pixelContent
            #else
            legacyContent
            #endif
        }
        .navigationTitle("Fresh Releases")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .enableSwipeBack()
        .pixelScreenBackground()
        .tint(Color(pixelHex: ThemeStore.shared.palette.accent))
        .navigationDestination(for: AlbumRecommendation.self) { release in
            FreshReleaseDetailView(
                release: release,
                providers: container?.externalProvidersStore.load() ?? []
            )
            .loBitZoomTransition(
                sourceID: release.id ?? "\(release.artistName)-\(release.title)",
                in: releaseZoomNamespace
            )
        }
        #else
        .sheet(isPresented: Binding(
            get: { selectedRelease != nil },
            set: { if !$0 { selectedRelease = nil } }
        )) {
            if let release = selectedRelease {
                NavigationStack {
                    FreshReleaseDetailView(
                        release: release,
                        providers: container?.externalProvidersStore.load() ?? []
                    )
                }
            }
        }
        #endif
        .task { await vm.loadReleases() }
    }

    @ViewBuilder
    private var legacyContent: some View {
        if vm.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if vm.groupedReleases.isEmpty {
            ContentUnavailableView {
                Label("No Recent Releases", systemImage: "sparkles")
            } description: {
                Text("Nothing in the past 3 months from artists you listen to.")
            }
        } else {
            scrollContent
        }
    }

    #if os(iOS)
    /// Pixel-styled Fresh Releases list: back row, big title, month sections with checkered
    /// panels of pixel rows, pixel spinner while loading and pixel empty state.
    private var pixelContent: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                PixelDiscoverNavRow(title: "Discover") {
                    dismiss()
                }
                .padding(.horizontal, 16)

                PixelBigTitle("Fresh Releases")
                    .padding(.horizontal, 16)

                if vm.isLoading {
                    PixelDiscoverSpinner()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 96)
                        .padding(.bottom, 24)
                } else if vm.groupedReleases.isEmpty {
                    PixelDiscoverEmptyState(
                        icon: .sparkles,
                        title: "No Recent Releases",
                        message: "Nothing in the past 3 months from artists you listen to."
                    )
                } else {
                    ForEach(vm.groupedReleases, id: \.month) { section in
                        PixelSectionHeader(verbatim: Self.monthFormatter.string(from: section.month))
                            .padding(.horizontal, 16)

                        PixelPanel(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(section.items.enumerated()), id: \.offset) { index, release in
                                    NavigationLink(value: release) {
                                        PixelDiscoverFreshReleaseRow(
                                            release: release,
                                            zoomSourceId: release.id ?? "\(release.artistName)-\(release.title)",
                                            zoomNamespace: releaseZoomNamespace
                                        )
                                    }
                                    .buttonStyle(.plain)

                                    if index < section.items.count - 1 {
                                        PixelDivider()
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .miniPlayerBottomMargin()
        .refreshable { await vm.loadReleases() }
    }
    #endif

    // MARK: - Scroll content

    @ViewBuilder
    private var scrollContent: some View {
        #if os(iOS)
        List {
            ForEach(vm.groupedReleases, id: \.month) { section in
                Section(Self.monthFormatter.string(from: section.month)) {
                    ForEach(Array(section.items.enumerated()), id: \.offset) { _, release in
                        NavigationLink(value: release) {
                            FreshReleaseRow(
                                release: release,
                                zoomSourceId: release.id ?? "\(release.artistName)-\(release.title)",
                                zoomNamespace: releaseZoomNamespace
                            )
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .miniPlayerBottomMargin()
        .refreshable { await vm.loadReleases() }
        #else
        let sv = ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                ForEach(vm.groupedReleases, id: \.month) { section in
                    Section {
                        LazyVGrid(columns: gridColumns, spacing: LoBitSpacing.m) {
                            ForEach(Array(section.items.enumerated()), id: \.offset) { _, release in
                                FreshReleaseAlbumCell(release: release, onTap: { selectedRelease = release })
                            }
                        }
                        .padding(.horizontal, LoBitSpacing.m)
                        .padding(.bottom, LoBitSpacing.l)
                    } header: {
                        Text(Self.monthFormatter.string(from: section.month))
                            .font(.title3.bold())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, LoBitSpacing.m)
                            .padding(.vertical, LoBitSpacing.xs)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.regularMaterial)
                    }
                }
            }
        }
        // .hiddenTitleBar + fullSizeContentView gives the detail column a top safe-area
        // equal to the toolbar height. With titlebarAppearsTransparent = true the toolbar
        // is invisible, but pinned section headers still stick at the safe-area boundary
        // (bottom of the invisible toolbar) rather than at the true window top.
        // ignoresSafeArea(.container, edges: .top) extends the scroll view frame to y = 0
        // so pinned headers pin at the actual visible top of the detail column.
        if #available(macOS 26.0, *) {
            sv
                .ignoresSafeArea(.container, edges: .top)
                .scrollEdgeEffectHidden(true, for: .top)
        } else {
            sv.ignoresSafeArea(.container, edges: .top)
        }
        #endif
    }

    // MARK: - iOS row

    #if os(iOS)
    private struct FreshReleaseRow: View {
        let release: AlbumRecommendation
        var zoomSourceId: String? = nil
        var zoomNamespace: Namespace.ID? = nil

        private static let relativeFormatter: RelativeDateTimeFormatter = {
            let f = RelativeDateTimeFormatter()
            f.unitsStyle = .full
            return f
        }()

        var body: some View {
            HStack(spacing: LoBitSpacing.m) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        ExternalCoverView(url: release.coverArtURL) {
                            Color.secondary.opacity(0.2)
                        }
                    }
                    .loBitCoverStyle()
                    .frame(width: 52, height: 52)
                    .loBitMatchedTransitionSource(id: zoomSourceId, in: zoomNamespace)

                VStack(alignment: .leading, spacing: 2) {
                    Text(release.title)
                        .font(.loBitCellTitle)
                        .lineLimit(1)
                    Text(release.artistName)
                        .font(.loBitCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let date = release.releaseDate {
                        Text(Self.relativeFormatter.localizedString(for: date, relativeTo: Date()))
                            .font(.loBitCaption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }
    #endif
}
