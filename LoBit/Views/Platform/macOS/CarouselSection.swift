// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(macOS)
import SwiftUI

struct CarouselSection<Content: View>: View {
    let title: LocalizedStringKey
    var onSeeAll: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: LoBitSpacing.s) {
            HStack {
                Text(title)
                    .font(.loBitSectionTitle)
                    .padding(.leading, LoBitSpacing.m)
                Spacer()
                if let onSeeAll {
                    Button("See All", action: onSeeAll)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.loBitAccent)
                        .buttonStyle(.plain)
                        .padding(.trailing, LoBitSpacing.m)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: LoBitSpacing.m) {
                    content()
                }
                .scrollTargetLayout()
                .padding(.horizontal, LoBitSpacing.m)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }
}
#endif
