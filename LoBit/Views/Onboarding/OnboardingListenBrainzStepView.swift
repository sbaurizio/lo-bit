// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct OnboardingListenBrainzStepView: View {
    let onSkip: () -> Void
    let onContinue: () -> Void

    @Environment(\.appContainer) private var container
    @State private var vm: ListenBrainzSettingsViewModel?
    @State private var appeared = false
    @State private var showDisconnectAlert = false

    var body: some View {
        Group {
            #if os(iOS)
            pixelBody
            #else
            legacyBody
            #endif
        }
        #if os(iOS)
        .pixelConfirmationDialog(
            "Disconnect from ListenBrainz?",
            isPresented: $showDisconnectAlert,
            message: "Your username will be removed. You can reconnect anytime.",
            confirmTitle: "Disconnect",
            isDestructive: true,
            onConfirm: {
                if let vm {
                    Task { await vm.resetCredentials() }
                }
            }
        )
        #else
        .alert("Disconnect from ListenBrainz?", isPresented: $showDisconnectAlert) {
            if let vm {
                Button("Disconnect", role: .destructive) { Task { await vm.resetCredentials() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your username will be removed. You can reconnect anytime.")
        }
        #endif
        .onAppear { appeared = true }
        .task {
            guard let container else { return }
            if vm == nil {
                vm = ListenBrainzSettingsViewModel(service: container.listenBrainzService)
            }
            await vm?.refreshSnapshot()
            // Pre-fill the field with the stored username if not actively connected
            if let username = vm?.snapshot.username, vm?.snapshot.isEnabled == false {
                vm?.usernameInput = username
            }
        }
    }

    // MARK: - Pixel ListenBrainz step (iOS)

    #if os(iOS)
    private var bottomBarPrimaryTitle: LocalizedStringKey {
        vm?.snapshot.isEnabled == true ? "Continue" : "Set Up Later"
    }

    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                PixelOnboardingStepIndicator(step: 3, isOptional: true)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.15), value: appeared)

                PixelOnboardingStepHero(
                    "Track what you listen to",
                    subtitle: "Connect your ListenBrainz account to log your plays and discover your listening stats."
                ) {
                    PixelOnboardingListenBrainzHero()
                        .opacity(appeared ? 1 : 0)
                        .scaleEffect(appeared ? 1 : 0.7)
                        .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)
                }

                Group {
                    if let vm {
                        pixelConnectionContent(vm: vm)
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
                primaryTitle: bottomBarPrimaryTitle,
                onPrimary: onContinue,
                onSkip: onSkip
            )
        }
    }

    @ViewBuilder
    private func pixelConnectionContent(vm: ListenBrainzSettingsViewModel) -> some View {
        if vm.snapshot.isEnabled, let username = vm.snapshot.username {
            pixelConnectedCard(vm: vm, username: username)
        } else {
            pixelNotConnectedCard(vm: vm)
        }
    }

    private func pixelNotConnectedCard(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        let palette = ThemeStore.shared.palette
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(spacing: 0) {
            PixelPanel(padding: 0) {
                PixelTextField(
                    "ListenBrainz username",
                    text: $vm.usernameInput,
                    placeholder: "your-username",
                    error: vm.usernameInputValidationError.map { LocalizedStringKey($0) },
                    keyboardType: .asciiCapable
                )
                .onChange(of: vm.usernameInput) { _, _ in
                    vm.validateUsernameInputLocally()
                }
            }

            PixelOnboardingPrimaryButton(title: "Connect", isWorking: vm.isProcessing) {
                Task { await vm.connect() }
            }
            .disabled(vm.usernameInput.isEmpty || vm.usernameInputValidationError != nil || vm.isProcessing)
            .padding(.top, 16)

            if let error = vm.userFacingError {
                Text(verbatim: error)
                    .pixelFont(.caption)
                    .foregroundStyle(accent2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 4)
                    .padding(.top, 10)
            }
        }
    }

    private func pixelConnectedCard(vm: ListenBrainzSettingsViewModel, username: String) -> some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)

        return VStack(spacing: 0) {
            PixelPanel(padding: 12) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Connected as")
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                        Text(verbatim: username)
                            .pixelFont(.label)
                            .foregroundStyle(text)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 6) {
                        Rectangle()
                            .fill(accent)
                            .frame(width: 8, height: 8)
                        Text("Active")
                            .pixelFont(.label)
                            .foregroundStyle(accent)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(role: .destructive) {
                showDisconnectAlert = true
            } label: {
                Text("Disconnect")
                    .pixelFont(.body)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.pixelDestructive)
            .disabled(vm.isProcessing)
            .padding(.top, 16)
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

                        Group {
                            if let vm {
                                connectionContent(vm: vm)
                                    .transition(.opacity.animation(.easeInOut(duration: 0.25)))
                            } else {
                                ProgressView()
                                    .padding(.top, LoBitSpacing.xxxxl)
                                    .transition(.opacity.animation(.easeInOut(duration: 0.25)))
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
            MergingCirclesHero()
                .padding(.top, LoBitSpacing.xxl)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared ? 1 : 0.7)
                .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

            VStack(spacing: LoBitSpacing.xs) {
                Text("Track what you listen to")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(LoBitColors.textPrimary)
                    .multilineTextAlignment(.center)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                Text("Connect your ListenBrainz account to log your plays and discover your listening stats.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(LoBitColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 24)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.1), value: appeared)
            }
            .padding(.horizontal, LoBitSpacing.xxxl)

            stepDots(current: 1, total: 3)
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

    // MARK: - Connection content

    @ViewBuilder
    private func connectionContent(vm: ListenBrainzSettingsViewModel) -> some View {
        if vm.snapshot.isEnabled, let username = vm.snapshot.username {
            connectedCard(vm: vm, username: username)
        } else {
            notConnectedCard(vm: vm)
        }
    }

    private func notConnectedCard(vm: ListenBrainzSettingsViewModel) -> some View {
        @Bindable var vm = vm
        return VStack(spacing: LoBitSpacing.m) {
            VStack(alignment: .leading, spacing: LoBitSpacing.s) {
                Text("ListenBrainz username")
                    .font(.system(.caption, design: .rounded, weight: .medium))
                    .foregroundStyle(LoBitColors.textSecondary)

                TextField("your-username", text: $vm.usernameInput)
                    .font(.system(.callout, design: .rounded))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                    #endif
                    .onChange(of: vm.usernameInput) { _, _ in
                        vm.validateUsernameInputLocally()
                    }

                if let error = vm.usernameInputValidationError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(LoBitSpacing.l)
            .background(
                RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                    .fill(LoBitColors.backgroundSecondary)
            )

            Button {
                Task { await vm.connect() }
            } label: {
                HStack(spacing: LoBitSpacing.s) {
                    if vm.isProcessing { ProgressView().scaleEffect(0.8) }
                    Text("Connect")
                        .font(.system(.callout, design: .rounded, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(LoBitColors.accent)
            .controlSize(.large)
            .disabled(vm.usernameInput.isEmpty || vm.usernameInputValidationError != nil || vm.isProcessing)

            if let error = vm.userFacingError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func connectedCard(vm: ListenBrainzSettingsViewModel, username: String) -> some View {
        VStack(spacing: LoBitSpacing.m) {
            HStack {
                VStack(alignment: .leading, spacing: LoBitSpacing.xs) {
                    Text("Connected as")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(LoBitColors.textSecondary)
                    Text(username)
                        .font(.system(.callout, design: .rounded, weight: .semibold))
                        .foregroundStyle(LoBitColors.textPrimary)
                }
                Spacer()
                HStack(spacing: LoBitSpacing.xs) {
                    Circle()
                        .fill(.green)
                        .frame(width: 8, height: 8)
                    Text("Active")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(.green)
                }
            }
            .padding(LoBitSpacing.l)
            .background(
                RoundedRectangle(cornerRadius: LoBitCornerRadius.large)
                    .fill(LoBitColors.backgroundSecondary)
            )

            Button(role: .destructive) {
                showDisconnectAlert = true
            } label: {
                Text("Disconnect")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(vm.isProcessing)
        }
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: LoBitSpacing.m) {
            Button(action: onContinue) {
                Text(vm?.snapshot.isEnabled == true ? "Continue" : "Set Up Later")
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

// MARK: - Merging circles hero (macOS)

#if os(macOS)
private struct MergingCirclesHero: View {
    @State private var merged = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.purple.opacity(0.07))
                .frame(width: 220, height: 220)
                .blur(radius: 50)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.purple.opacity(0.55), Color.purple.opacity(0.25)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 78, height: 78)
                .offset(x: merged ? -20 : -44)
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: merged)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.indigo.opacity(0.55), Color.indigo.opacity(0.25)],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                )
                .frame(width: 78, height: 78)
                .offset(x: merged ? 20 : 44)
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: merged)

            Circle()
                .fill(LoBitColors.accent.opacity(merged ? 0.35 : 0))
                .frame(width: 36, height: 36)
                .blur(radius: 10)
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: merged)
        }
        .frame(height: 100)
        .onAppear { merged = true }
    }
}
#endif
