// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct OnboardingCompleteView: View {
    let onComplete: () -> Void

    @State private var appeared = false
    @State private var transitioning = false
    #if os(iOS)
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    #endif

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

    // MARK: - Pixel complete screen (iOS)

    #if os(iOS)
    private var pixelBody: some View {
        let reduceMotion = ThemeStore.shared.reduceMotion || systemReduceMotion
        let fadeAnimation: Animation? = reduceMotion ? nil : Animation.easeInOut(duration: 0.4)

        return ZStack {
            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        PixelOnboardingStepIndicator(step: 5)

                        Spacer(minLength: 0)

                        pixelDoneBody

                        Spacer(minLength: 0)

                        PixelOnboardingPrimaryButton(title: "Start Listening") {
                            startTransition()
                        }
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 30)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.5), value: appeared)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .frame(minHeight: proxy.size.height, alignment: .top)
                    .frame(maxWidth: .infinity)
                }
            }

            // Fade-to-black overlay — fully opaque before handoff to main app
            Color.black
                .ignoresSafeArea()
                .opacity(transitioning ? 1 : 0)
                .animation(fadeAnimation, value: transitioning)
                .allowsHitTesting(false)
        }
    }

    private var pixelDoneBody: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        return VStack(spacing: 0) {
            PixelOnboardingCheckDisc()
                .scaleEffect(appeared ? 1 : 0.3)
                .opacity(appeared ? 1 : 0)
                .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)
                .padding(.bottom, 26)

            Text("You're all set.")
                .pixelFont(.title)
                .foregroundStyle(text)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .multilineTextAlignment(.center)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)
                .padding(.bottom, 12)

            Text("Your library is waiting.\nTime to press play.")
                .pixelFont(.label)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.3), value: appeared)
                .padding(.bottom, 10)

            Text("You can adjust everything anytime in Settings.")
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.4), value: appeared)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
    }
    #endif

    // MARK: - Legacy complete screen (macOS)

    #if os(macOS)
    private var legacyBody: some View {
        ZStack {
            LoBitColors.backgroundPrimary.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(LoBitColors.accent)
                    .scaleEffect(appeared ? 1 : 0.3)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(duration: 0.6, bounce: 0.4), value: appeared)

                Spacer().frame(height: LoBitSpacing.xxxxl)

                VStack(spacing: LoBitSpacing.m) {
                    Text("You're all set.")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(LoBitColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.2), value: appeared)

                    Text("Your library is waiting.\nTime to press play.")
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(LoBitColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.3), value: appeared)

                    Text("You can adjust everything anytime in Settings.")
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(LoBitColors.textTertiary)
                        .multilineTextAlignment(.center)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 24)
                        .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.4), value: appeared)
                }
                .padding(.horizontal, LoBitSpacing.xxxl)

                Spacer()

                Button {
                    startTransition()
                } label: {
                    Text("Start Listening")
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(LoBitColors.accent)
                .padding(.horizontal, LoBitSpacing.xxxl)
                .padding(.bottom, LoBitSpacing.xxxl)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 30)
                .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.5), value: appeared)
            }

            // Fade-to-black overlay — fully opaque before handoff to main app
            Color.black
                .ignoresSafeArea()
                .opacity(transitioning ? 1 : 0)
                .animation(.easeInOut(duration: 0.4), value: transitioning)
                .allowsHitTesting(false)
        }
    }
    #endif

    private func startTransition() {
        transitioning = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            onComplete()
        }
    }
}
