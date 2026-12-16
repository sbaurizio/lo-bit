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

        Section {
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

            if rg?.enabled == true {
                Picker(selection: Binding(
                    get: { rg?.mode ?? .track },
                    set: { newVal in
                        rg?.mode = newVal
                        Task { await container?.playerService.replayGainSettingsDidChange() }
                    }
                )) {
                    Text("Track").tag(ReplayGainMode.track)
                    Text("Album").tag(ReplayGainMode.album)
                } label: {
                    PixelSettingsRowLabel(
                        "Mode",
                        icon: .note,
                        systemImage: "music.note",
                        legacyColor: .purple
                    )
                }
                .pickerStyle(.menu)
                .pixelSettingsRow()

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
            }
        } header: {
            PixelSettingsSectionHeader("Playback")
        } footer: {
            Text("When Lo-Bit opens or becomes active while paused, load the queue, song, and position from the same server account. Playback remains paused until you press Play. This setting applies only to this device.")
                .pixelSettingsFooter()
        }
    }

    private func preAmpLabel(_ dB: Double) -> String {
        let sign = dB > 0 ? "+" : ""
        return "\(sign)\(String(format: "%.1f", dB)) dB"
    }
}
