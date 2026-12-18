// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

struct OnboardingExternalProvidersStepView: View {
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.appContainer) private var container
    @State private var vm: ExternalProvidersSettingsViewModel?
    @State private var appeared = false
    @State private var showingAdd = false
    @State private var editingProvider: ExternalReleaseProvider?
    #if os(iOS)
    @State private var menuProvider: ExternalReleaseProvider?
    @State private var rowFrames: [UUID: CGRect] = [:]
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            pixelBody
            #else
            legacyBody
            #endif
        }
        .sheet(isPresented: $showingAdd) {
            if let vm {
                NavigationStack {
                    ExternalProviderEditView(mode: .new) { vm.save($0) }
                        .enableSwipeBack()
                }
            }
        }
        .sheet(item: $editingProvider) { provider in
            if let vm {
                NavigationStack {
                    ExternalProviderEditView(mode: .edit(provider), onSave: { vm.save($0) }) {
                        vm.delete(provider)
                    }
                    .enableSwipeBack()
                }
            }
        }
        .onAppear {
            if vm == nil, let store = container?.externalProvidersStore {
                vm = ExternalProvidersSettingsViewModel(store: store)
            }
            appeared = true
        }
    }

    // MARK: - Pixel external providers step (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        return ZStack(alignment: .topLeading) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    PixelOnboardingStepIndicator(step: 4, isOptional: true)
                        .opacity(appeared ? 1 : 0)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.15), value: appeared)

                    PixelOnboardingStepHero(
                        "Open releases your way",
                        subtitle: "Add a provider to look up albums on Discogs,\nMusicBrainz, or anywhere you like."
                    ) {
                        PixelOnboardingProvidersHero()
                            .opacity(appeared ? 1 : 0)
                            .scaleEffect(appeared ? 1 : 0.7)
                            .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)
                    }

                    Group {
                        if let vm {
                            pixelProvidersContent(vm: vm)
                                .transition(.opacity.animation(.easeInOut(duration: 0.25)))
                        } else {
                            PixelOnboardingSpinner(color: accent)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 48)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text("Loading"))
                                .transition(.opacity.animation(.easeInOut(duration: 0.25)))
                        }
                    }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PixelOnboardingBottomBar(
                    primaryTitle: "Done",
                    onPrimary: onContinue,
                    onSkip: onSkip
                )
            }

            if let vm, let provider = menuProvider, let frame = rowFrames[provider.id] {
                pixelContextMenuOverlay(provider: provider, frame: frame, vm: vm)
            }
        }
        .coordinateSpace(name: "externalProviders")
    }

    @ViewBuilder
    private func pixelProvidersContent(vm: ExternalProvidersSettingsViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if vm.providers.isEmpty {
                pixelEmptyCard
            } else {
                VStack(spacing: 10) {
                    ForEach(vm.providers) { provider in
                        pixelProviderRow(provider: provider, vm: vm)
                    }
                }
            }
            pixelAddProviderButton
                .padding(.top, 12)
        }
    }

    private var pixelEmptyCard: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return PixelPanel(padding: 0) {
            VStack(spacing: 6) {
                Text("No providers yet")
                    .pixelFont(.label)
                    .foregroundStyle(dim)
                    .multilineTextAlignment(.center)
                Text("Releases open in ListenBrainz by default.")
                    .pixelFont(.caption)
                    .foregroundStyle(dim.opacity(0.82))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 22)
        }
    }

    private func pixelProviderRow(
        provider: ExternalReleaseProvider,
        vm: ExternalProvidersSettingsViewModel
    ) -> some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let isHighlighted = menuProvider?.id == provider.id

        return PixelPanel(padding: 0) {
            pixelProviderRowLabel(provider)
                .background(isHighlighted ? accent.opacity(0.07) : Color.clear)
                .contentShape(Rectangle())
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named("externalProviders"))
                } action: { frame in
                    rowFrames[provider.id] = frame
                }
                .gesture(
                    LongPressGesture(minimumDuration: 0.45)
                        .onEnded { _ in
                            menuProvider = provider
                        }
                        .exclusively(
                            before: TapGesture()
                                .onEnded {
                                    editingProvider = provider
                                }
                        )
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: provider.name))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    editingProvider = provider
                }
                .accessibilityAction(named: Text("Edit")) {
                    editingProvider = provider
                }
                .accessibilityAction(named: Text("Delete")) {
                    vm.delete(provider)
                }
        }
    }

    private func pixelProviderRowLabel(_ provider: ExternalReleaseProvider) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let line = Color(pixelHex: palette.line)

        return HStack(spacing: 10) {
            Text(verbatim: provider.name)
                .pixelFont(.body)
                .foregroundStyle(text)
                .lineLimit(1)
            Spacer(minLength: 8)
            PixelIcon(.chevronRight, size: 16, color: line)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 54)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var pixelAddProviderButton: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        return PixelPanel(padding: 0) {
            Button {
                showingAdd = true
            } label: {
                HStack(spacing: 10) {
                    PixelOnboardingGlyph(.plusCircle, size: 32, color: accent)
                    Text("Add Provider")
                        .pixelFont(.body)
                        .foregroundStyle(accent)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 54)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .overlay {
            PixelClippedRectangle()
                .stroke(accent, lineWidth: 2)
                .padding(1)
                .allowsHitTesting(false)
        }
    }

    private func pixelContextMenuOverlay(
        provider: ExternalReleaseProvider,
        frame: CGRect,
        vm: ExternalProvidersSettingsViewModel
    ) -> some View {
        let palette = ThemeStore.shared.palette

        return GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color(pixelHex: palette.bg)
                    .opacity(0.85)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { menuProvider = nil }
                    .accessibilityHidden(true)

                PixelPanel(padding: 0) {
                    pixelProviderRowLabel(provider)
                }
                .pixelBrackets()
                .frame(width: min(frame.width + 8, max(proxy.size.width - 16, 0)))
                .shadow(color: Color.black.opacity(0.75), radius: 0, x: 5, y: 5)
                .offset(x: max(frame.minX - 4, 8), y: frame.minY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                PixelMenuPanel(minWidth: 196) {
                    PixelMenuRow("Edit") {
                        menuProvider = nil
                        editingProvider = provider
                    }
                    PixelDivider()
                    PixelMenuRow("Delete", isDestructive: true) {
                        menuProvider = nil
                        vm.delete(provider)
                    }
                }
                .offset(
                    x: max(proxy.size.width - 16 - 196, 8),
                    y: min(frame.maxY + 8, max(proxy.size.height - 104, 8))
                )
            }
        }
        .accessibilityAddTraits(.isModal)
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

                        Group {
                            if let vm {
                                providersContent(vm: vm)
                                    .transition(.opacity.animation(.easeInOut(duration: 0.25)))
                            } else {
                                ProgressView()
                                    .padding(.top, LoBitSpacing.xxxxl)
                            }
                        }
                        .padding(.horizontal, LoBitSpacing.l)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)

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
            BouncingIconHero()
                .padding(.top, LoBitSpacing.xxl)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared ? 1 : 0.7)
                .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

            VStack(spacing: LoBitSpacing.xs) {
                Text("Open releases your way")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(LoBitColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                Text("Add a provider to look up albums on Discogs,\nMusicBrainz, or anywhere you like.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(LoBitColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.1), value: appeared)
            }
            .padding(.horizontal, LoBitSpacing.xxxl)

            stepDots(current: 2, total: 3)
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

    // MARK: - Providers content

    @ViewBuilder
    private func providersContent(vm: ExternalProvidersSettingsViewModel) -> some View {
        VStack(spacing: LoBitSpacing.m) {
            if vm.providers.isEmpty {
                emptyState
            } else {
                ForEach(vm.providers) { provider in
                    providerRow(provider: provider, vm: vm)
                }
            }

            Button {
                showingAdd = true
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(LoBitColors.accent)
                    Text("Add Provider")
                        .font(.system(.callout, design: .rounded, weight: .medium))
                        .foregroundStyle(LoBitColors.accent)
                    Spacer()
                }
                .padding(LoBitSpacing.l)
                .background(
                    RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                        .fill(LoBitColors.accentBackground)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyState: some View {
        VStack(spacing: LoBitSpacing.s) {
            Text("No providers yet")
                .font(.system(.callout, design: .rounded, weight: .medium))
                .foregroundStyle(LoBitColors.textSecondary)
            Text("Releases open in ListenBrainz by default.")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(LoBitColors.textTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, LoBitSpacing.xxl)
        .padding(.horizontal, LoBitSpacing.l)
        .background(
            RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                .fill(LoBitColors.backgroundSecondary)
        )
    }

    private func providerRow(provider: ExternalReleaseProvider, vm: ExternalProvidersSettingsViewModel) -> some View {
        Button {
            editingProvider = provider
        } label: {
            HStack {
                Text(provider.name)
                    .font(.system(.callout, design: .rounded, weight: .medium))
                    .foregroundStyle(LoBitColors.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(LoBitColors.textTertiary)
            }
            .padding(LoBitSpacing.l)
            .background(
                RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                    .fill(LoBitColors.backgroundSecondary)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit") { editingProvider = provider }
            Button("Delete", role: .destructive) { vm.delete(provider) }
        }
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: LoBitSpacing.m) {
            Button(action: onContinue) {
                Text("Done")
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
}

// MARK: - Bouncing icon hero (macOS)

#if os(macOS)
private struct BouncingIconHero: View {
    @State private var bouncing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.orange.opacity(0.07))
                .frame(width: 220, height: 220)
                .blur(radius: 50)

            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.14))
                    .frame(width: 96, height: 96)

                Image(systemName: "arrow.up.right.square.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }
            .scaleEffect(bouncing ? 1.08 : 0.94)
            .offset(y: bouncing ? -5 : 5)
            .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: bouncing)
        }
        .frame(height: 110)
        .onAppear { bouncing = true }
    }
}
#endif
