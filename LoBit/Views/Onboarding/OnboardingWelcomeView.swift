// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct OnboardingWelcomeView: View {
    let onServerConnected: () -> Void

    @Environment(\.appContainer) private var container
    @State private var viewModel: OnboardingViewModel?
    @State private var showingServerForm = false
    @State private var appeared = false

    var body: some View {
        Group {
            #if os(iOS)
            pixelBody
            #else
            legacyBody
            #endif
        }
        .onAppear {
            guard viewModel == nil, let container else { return }
            viewModel = OnboardingViewModel(serverService: container.serverService)
            appeared = true
        }
        .onChange(of: container?.serverState.activeServer != nil) { _, connected in
            if connected { showingServerForm = false }
        }
        .sheet(isPresented: $showingServerForm, onDismiss: {
            if container?.serverState.activeServer != nil {
                onServerConnected()
            }
        }) {
            if let viewModel {
                NavigationStack {
                    ServerFormView(viewModel: viewModel)
                        .enableSwipeBack()
                }
            }
        }
    }

    // MARK: - Pixel welcome (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    PixelOnboardingStepIndicator(step: 1)

                    PixelOnboardingWordmark()
                        .padding(.top, 4)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 16)
                        .animation(.spring(duration: 0.5, bounce: 0.3), value: appeared)

                    PixelOnboardingAnnaHero()
                        .padding(.top, 12)
                        .opacity(appeared ? 1 : 0)
                        .scaleEffect(appeared ? 1 : 0.7)
                        .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

                    Text("Your music. Your rules.")
                        .pixelOnboardingFont(size: 26, readableSize: 24)
                        .foregroundStyle(text)
                        .shadow(color: accent2, radius: 0, x: 2, y: 2)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 12)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                    Text("Stream your library from your own server.\nNo subscriptions. No big tech.")
                        .pixelFont(.caption)
                        .foregroundStyle(dim)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .padding(.top, 8)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.1), value: appeared)

                    Spacer(minLength: 14)

                    PixelOnboardingPrimaryButton(title: "Connect a server") {
                        triggerHaptic()
                        showingServerForm = true
                    }
                    .disabled(viewModel == nil)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 30)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(minHeight: proxy.size.height, alignment: .top)
                .frame(maxWidth: .infinity)
            }
        }
    }
    #endif

    // MARK: - Legacy welcome (macOS)

    #if os(macOS)
    private var legacyBody: some View {
        ZStack {
            LoBitColors.backgroundPrimary.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                AnimatedLoBitHero()
                    .opacity(appeared ? 1 : 0)
                    .scaleEffect(appeared ? 1 : 0.7)
                    .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

                Spacer().frame(height: LoBitSpacing.xxxxl)

                VStack(spacing: LoBitSpacing.m) {
                    Text("Your music.\nYour rules.")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(LoBitColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.05), value: appeared)

                    Text("Stream your library from your own server.\nNo subscriptions. No big tech.")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(LoBitColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.1), value: appeared)
                }
                .padding(.horizontal, LoBitSpacing.xxxl)

                Spacer()

                getStartedButton
                    .padding(.horizontal, LoBitSpacing.xxxl)
                    .padding(.bottom, LoBitSpacing.xxxl)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 30)
                    .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)
            }
        }
    }

    private var getStartedButton: some View {
        Button {
            triggerHaptic()
            showingServerForm = true
        } label: {
            Text("Get Started")
                .font(.system(.body, design: .rounded, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(LoBitColors.accent)
        .disabled(viewModel == nil)
    }
    #endif

    private func triggerHaptic() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }
}

// MARK: - Animated Lo-Bit Hero (macOS)

#if os(macOS)
private struct AnimatedLoBitHero: View {
    @State private var reelAngle: Double = 0

    private let w: CGFloat = 200
    private let h: CGFloat = 130
    private var reelR: CGFloat { w * 0.16 }

    // Reel centers relative to frame center (100, 65)
    private var leftOffset: CGSize {
        CGSize(width: w * 0.285 - w / 2, height: h * 0.40 + reelR / 2 - h / 2)
    }
    private var rightOffset: CGSize {
        CGSize(width: w * 0.715 - w / 2, height: h * 0.40 + reelR / 2 - h / 2)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(LoBitColors.accent.opacity(0.08))
                .frame(width: 290, height: 290)
                .blur(radius: 60)

            ZStack {
                reel
                    .rotationEffect(.degrees(reelAngle))
                    .offset(leftOffset)
                reel
                    .rotationEffect(.degrees(reelAngle))
                    .offset(rightOffset)
            }
            .frame(width: w, height: h)

            LoBitTapeIcon()
                .fill(LoBitColors.backgroundTertiary, style: FillStyle(eoFill: true))
                .frame(width: w, height: h)

            LoBitTapeIcon()
                .stroke(LoBitColors.accent.opacity(0.65), lineWidth: 1.5)
                .frame(width: w, height: h)
        }
        .onAppear {
            withAnimation(.linear(duration: 3.5).repeatForever(autoreverses: false)) {
                reelAngle = 360
            }
        }
    }

    private var reel: some View {
        ZStack {
            Circle()
                .fill(LoBitColors.backgroundPrimary)
                .frame(width: reelR * 2, height: reelR * 2)
            Circle()
                .stroke(LoBitColors.accent.opacity(0.4), lineWidth: 1)
                .frame(width: reelR * 2, height: reelR * 2)
            Circle()
                .fill(LoBitColors.accentBackground)
                .frame(width: reelR * 0.45, height: reelR * 0.45)
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(LoBitColors.accent.opacity(0.5))
                    .frame(width: 2, height: reelR * 0.62)
                    .offset(y: -(reelR * 0.14))
                    .rotationEffect(.degrees(Double(i) * 120))
            }
        }
    }
}
#endif
