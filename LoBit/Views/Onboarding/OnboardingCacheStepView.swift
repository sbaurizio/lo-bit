// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct OnboardingCacheStepView: View {
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.appContainer) private var container
    @State private var appeared = false

    var body: some View {
        Group {
            #if os(iOS)
            pixelBody
            #else
            legacyBody
            #endif
        }
        .onAppear { appeared = true }
    }

    // MARK: - Pixel cache step (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PixelOnboardingStepIndicator(step: 2, isOptional: true)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.15), value: appeared)

                PixelOnboardingStepHero(
                    "Speed things up",
                    subtitle: "Keep your recent tracks ready instantly,\neven on a slow connection."
                ) {
                    PixelOnboardingWaveformHero()
                }
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                if let settings = container?.cacheSettings {
                    pixelCacheContent(settings: settings)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PixelOnboardingBottomBar(
                primaryTitle: "Continue",
                onPrimary: onContinue,
                onSkip: onSkip
            )
        }
    }

    private func pixelCacheContent(settings: CacheSettings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            pixelMaxTracksCard(settings: settings)
            pixelFormatPills(settings: settings)
                .padding(.top, 2)
            pixelCellularToggle(settings: settings)
                .padding(.top, 2)
        }
    }

    private func pixelMaxTracksCard(settings: CacheSettings) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)
        let text = Color(pixelHex: palette.text)
        let accent = Color(pixelHex: palette.accent)
        let line = Color(pixelHex: palette.line)

        return PixelPanel(padding: 0) {
            VStack(spacing: 0) {
                Text("Tracks to cache")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .textCase(.uppercase)
                    .tracking(1)

                HStack(spacing: 26) {
                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            settings.maxTracks = max(CacheSettings.minMaxTracks, settings.maxTracks - 1)
                        }
                    } label: {
                        PixelIcon(
                            .minusCircle,
                            size: 48,
                            color: settings.maxTracks <= CacheSettings.minMaxTracks ? line : accent
                        )
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(settings.maxTracks <= CacheSettings.minMaxTracks)
                    .accessibilityLabel("Fewer tracks")

                    Text(verbatim: "\(settings.maxTracks)")
                        .pixelOnboardingFont(size: 84, readableSize: 56)
                        .foregroundStyle(text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .animation(.spring(duration: 0.3), value: settings.maxTracks)
                        .frame(minWidth: 90, alignment: .center)

                    Button {
                        withAnimation(.spring(duration: 0.3)) {
                            settings.maxTracks = min(CacheSettings.maxMaxTracks, settings.maxTracks + 1)
                        }
                    } label: {
                        PixelOnboardingGlyph(
                            .plusCircle,
                            size: 48,
                            color: settings.maxTracks >= CacheSettings.maxMaxTracks ? line : accent
                        )
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(settings.maxTracks >= CacheSettings.maxMaxTracks)
                    .accessibilityLabel("More tracks")
                }
                .padding(.top, 4)
                .padding(.bottom, 2)

                Text("Oldest track replaced when limit is reached")
                    .pixelFont(.caption)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 14)
        }
    }

    private func pixelFormatPills(settings: CacheSettings) -> some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return VStack(alignment: .leading, spacing: 6) {
            Text("Cache format")
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .textCase(.uppercase)
                .tracking(0.8)
                .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CacheFormat.allCases) { format in
                        pixelFormatPill(format, isSelected: settings.cacheFormat == format) {
                            withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                                settings.cacheFormat = format
                            }
                        }
                    }
                }
                .padding(.top, 2)
                .padding(.bottom, 4)
            }
        }
    }

    private func pixelFormatPill(
        _ format: CacheFormat,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let palette = ThemeStore.shared.palette
        let bg = Color(pixelHex: palette.bg)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let line = Color(pixelHex: palette.line)
        let title = formatShortName(format)

        return Button(action: action) {
            Text(verbatim: title)
                .pixelFont(.label)
                .foregroundStyle(isSelected ? bg : dim)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? accent : bg)
                .overlay {
                    if !isSelected {
                        PixelClippedRectangle(cut: 4)
                            .stroke(line, lineWidth: 2)
                            .padding(1)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(PixelClippedRectangle(cut: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func pixelCellularToggle(settings: CacheSettings) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)

        return PixelPanel(padding: 0) {
            Toggle(
                isOn: Binding(
                    get: { settings.cacheOverCellular },
                    set: { settings.cacheOverCellular = $0 }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use cellular data")
                        .pixelFont(.label)
                        .foregroundStyle(text)
                    Text("Allow caching when not on Wi‑Fi")
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                }
            }
            .toggleStyle(.pixel)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .accessibilityLabel(Text("Use cellular data"))
            .accessibilityHint(Text("Allow caching when not on Wi‑Fi"))
        }
    }
    #endif

    // MARK: - Legacy screen (macOS)

    #if os(macOS)
    private var legacyBody: some View {
        ZStack {
            LoBitColors.backgroundPrimary.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        stepHeader
                        if let settings = container?.cacheSettings {
                            cacheContent(settings: settings)
                                .padding(.horizontal, LoBitSpacing.l)
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 24)
                                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)
                        }
                        Spacer(minLength: 120)
                    }
                }
                .safeAreaInset(edge: .bottom) { bottomBar }
            }
        }
    }

    // MARK: - Header

    private var stepHeader: some View {
        VStack(spacing: LoBitSpacing.l) {
            WaveformHero()
                .padding(.top, LoBitSpacing.xxl)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared ? 1 : 0.7)
                .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

            VStack(spacing: LoBitSpacing.xs) {
                Text("Speed things up")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(LoBitColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                Text("Keep your recent tracks ready instantly,\neven on a slow connection.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(LoBitColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.1), value: appeared)
            }
            .padding(.horizontal, LoBitSpacing.xxxl)

            stepDots(current: 0, total: 3)
                .opacity(appeared ? 1 : 0)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.15), value: appeared)
        }
        .padding(.bottom, LoBitSpacing.xxl)
    }

    private func stepDots(current: Int, total: Int) -> some View {
        HStack(spacing: LoBitSpacing.s) {
            ForEach(0..<total, id: \.self) { i in
                Capsule()
                    .fill(i == current ? LoBitColors.accent : Color.secondary.opacity(0.3))
                    .frame(width: i == current ? 20 : 6, height: 6)
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private func cacheContent(settings: CacheSettings) -> some View {
        VStack(spacing: LoBitSpacing.l) {
            maxTracksCard(settings: settings)
            formatPills(settings: settings)
            cellularToggle(settings: settings)
        }
    }

    private func maxTracksCard(settings: CacheSettings) -> some View {
        VStack(spacing: LoBitSpacing.s) {
            Text("Tracks to cache")
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(LoBitColors.textSecondary)

            HStack(spacing: LoBitSpacing.xxl) {
                Button {
                    withAnimation(.spring(duration: 0.3)) {
                        settings.maxTracks = max(CacheSettings.minMaxTracks, settings.maxTracks - 1)
                    }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title)
                        .foregroundStyle(
                            settings.maxTracks <= CacheSettings.minMaxTracks
                                ? LoBitColors.textTertiary : LoBitColors.accent
                        )
                }
                .buttonStyle(.plain)
                .disabled(settings.maxTracks <= CacheSettings.minMaxTracks)

                Text("\(settings.maxTracks)")
                    .font(.system(size: 80, weight: .bold, design: .rounded))
                    .foregroundStyle(LoBitColors.textPrimary)
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.3), value: settings.maxTracks)
                    .frame(minWidth: 90, alignment: .center)

                Button {
                    withAnimation(.spring(duration: 0.3)) {
                        settings.maxTracks = min(CacheSettings.maxMaxTracks, settings.maxTracks + 1)
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title)
                        .foregroundStyle(
                            settings.maxTracks >= CacheSettings.maxMaxTracks
                                ? LoBitColors.textTertiary : LoBitColors.accent
                        )
                }
                .buttonStyle(.plain)
                .disabled(settings.maxTracks >= CacheSettings.maxMaxTracks)
            }

            Text("Oldest track replaced when limit is reached")
                .font(.system(.caption2, design: .rounded))
                .foregroundStyle(LoBitColors.textTertiary)
        }
        .padding(.vertical, LoBitSpacing.xl)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                .fill(LoBitColors.backgroundSecondary)
        )
    }

    private func formatPills(settings: CacheSettings) -> some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            Text("Cache format")
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(LoBitColors.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LoBitSpacing.s) {
                    ForEach(CacheFormat.allCases) { format in
                        Button {
                            withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                                settings.cacheFormat = format
                            }
                        } label: {
                            Text(formatShortName(format))
                                .font(.system(.subheadline, design: .rounded, weight: .medium))
                                .foregroundStyle(
                                    settings.cacheFormat == format ? .white : LoBitColors.textSecondary
                                )
                                .padding(.horizontal, LoBitSpacing.l)
                                .padding(.vertical, LoBitSpacing.s)
                                .background(
                                    Capsule()
                                        .fill(
                                            settings.cacheFormat == format
                                                ? LoBitColors.accent : LoBitColors.backgroundSecondary
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func cellularToggle(settings: CacheSettings) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                Text("Use cellular data")
                    .font(.system(.callout, design: .rounded, weight: .medium))
                    .foregroundStyle(LoBitColors.textPrimary)
                Text("Allow caching when not on Wi‑Fi")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(LoBitColors.textSecondary)
            }
            Spacer()
            Toggle(
                "",
                isOn: Binding(
                    get: { settings.cacheOverCellular },
                    set: { settings.cacheOverCellular = $0 }
                )
            )
            .labelsHidden()
            .tint(LoBitColors.accent)
        }
        .padding(LoBitSpacing.l)
        .background(
            RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                .fill(LoBitColors.backgroundSecondary)
        )
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: LoBitSpacing.m) {
            Button(action: onContinue) {
                Text("Continue")
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(LoBitColors.accent)

            Button("Skip", action: onSkip)
                .font(.subheadline)
                .foregroundStyle(LoBitColors.textSecondary)
        }
        .padding(.horizontal, LoBitSpacing.xxxl)
        .padding(.top, LoBitSpacing.l)
        .padding(.bottom, LoBitSpacing.xxl)
        .background(.regularMaterial)
    }
    #endif

    // MARK: - Helpers

    private func formatShortName(_ format: CacheFormat) -> String {
        switch format {
        case .matchStream:  return "Auto"
        case .flacOriginal: return "FLAC"
        case .mp3_320:      return "MP3 320"
        case .mp3_192:      return "MP3 192"
        case .opus_128:     return "Opus"
        }
    }
}

// MARK: - Waveform hero (macOS)

#if os(macOS)
private struct WaveformHero: View {
    @State private var animate = false

    private let heights: [CGFloat] = [28, 52, 38, 72, 44, 56, 30]
    private let delays: [Double]   = [0.0, 0.12, 0.22, 0.06, 0.17, 0.09, 0.20]
    private let durations: [Double] = [0.72, 0.65, 0.78, 0.60, 0.70, 0.68, 0.75]

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            ForEach(0..<7, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4)
                    .fill(LoBitColors.accent.opacity(0.35 + Double(i % 3) * 0.18))
                    .frame(width: 9, height: animate ? heights[i] : heights[i] * 0.28)
                    .animation(
                        .easeInOut(duration: durations[i])
                            .repeatForever(autoreverses: true)
                            .delay(delays[i]),
                        value: animate
                    )
            }
        }
        .frame(height: 90)
        .onAppear { animate = true }
    }
}
#endif
