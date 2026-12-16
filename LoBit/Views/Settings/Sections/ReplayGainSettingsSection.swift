// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

struct ReplayGainSettingsSection: View {
    @Environment(\.appContainer) private var container
    @AppStorage(PlaybackContinuationPreference.userDefaultsKey) private var isPlaybackContinuationEnabled = false

    var body: some View {
        let rg = container?.replayGainSettings

        #if os(iOS)
        PixelSettingsSection(
            "Playback",
            footer: "When Lo-Bit opens or becomes active while paused, load the queue, song, and position from the same server account. Playback remains paused until you press Play. This setting applies only to this device."
        ) {
            playbackRows(rg: rg)
        }
        #else
        Section {
            playbackRows(rg: rg)
        } header: {
            PixelSettingsSectionHeader("Playback")
        } footer: {
            Text("When Lo-Bit opens or becomes active while paused, load the queue, song, and position from the same server account. Playback remains paused until you press Play. This setting applies only to this device.")
                .pixelSettingsFooter()
        }
        #endif
    }

    @ViewBuilder
    private func playbackRows(rg: ReplayGainSettings?) -> some View {
        Toggle(isOn: $isPlaybackContinuationEnabled) {
            PixelSettingsRowLabel(
                "Continue Across Devices",
                icon: .output,
                systemImage: "iphone.and.arrow.forward",
                legacyColor: .blue
            )
        }
        .pixelSettingsToggle()
        .pixelSettingsRow()

        Toggle(isOn: Binding(
            get: { rg?.enabled ?? false },
            set: { newVal in
                rg?.enabled = newVal
                Task { await container?.playerService.replayGainSettingsDidChange() }
            }
        )) {
            PixelSettingsRowLabel(
                "ReplayGain",
                icon: .speaker,
                systemImage: "speaker.wave.3",
                legacyColor: .purple
            )
        }
        .pixelSettingsToggle()
        .pixelSettingsRow()
        .pixelSettingsRowDivider()

        if rg?.enabled == true {
            PixelSettingsPickerRow(
                selection: Binding<ReplayGainMode>(
                    get: { rg?.mode ?? .track },
                    set: { newVal in
                        rg?.mode = newVal
                        Task { await container?.playerService.replayGainSettingsDidChange() }
                    }
                ),
                options: [ReplayGainMode.track, ReplayGainMode.album],
                optionTitle: { (mode: ReplayGainMode) -> LocalizedStringKey in
                    switch mode {
                    case .track: return "Track"
                    case .album: return "Album"
                    }
                }
            ) {
                PixelSettingsRowLabel(
                    "Mode",
                    icon: .note,
                    systemImage: "music.note",
                    legacyColor: .purple
                )
            }
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            Stepper(
                value: Binding(
                    get: { rg?.preAmp ?? 0 },
                    set: { newVal in
                        rg?.preAmp = newVal
                        Task { await container?.playerService.replayGainSettingsDidChange() }
                    }
                ),
                in: ReplayGainSettings.minPreAmp...ReplayGainSettings.maxPreAmp,
                step: 0.5
            ) {
                HStack {
                    PixelSettingsRowLabel(
                        "Pre-amp",
                        icon: .sort,
                        systemImage: "slider.horizontal.3",
                        legacyColor: .purple
                    )
                    Spacer()
                    PixelSettingsValue(macStyle: .emphasized) {
                        Text(preAmpLabel(rg?.preAmp ?? 0))
                    }
                }
            }
            .pixelSettingsTint()
            .pixelSettingsRow()
            .pixelSettingsRowDivider()

            Toggle(isOn: Binding(
                get: { rg?.preventClipping ?? true },
                set: { newVal in
                    rg?.preventClipping = newVal
                    Task { await container?.playerService.replayGainSettingsDidChange() }
                }
            )) {
                PixelSettingsRowLabel(
                    "Prevent clipping",
                    icon: .signal,
                    systemImage: "waveform.path.ecg",
                    legacyColor: .purple
                )
            }
            .pixelSettingsToggle()
            .pixelSettingsRow()
            .pixelSettingsRowDivider()
        }
    }

    private func preAmpLabel(_ dB: Double) -> String {
        let sign = dB > 0 ? "+" : ""
        return "\(sign)\(String(format: "%.1f", dB)) dB"
    }
}
