// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI

/// The Apple-Music-style cover-picker carousel shared by the create and edit flows: a leading option
/// (None / Current) + (where available) a Photo option + the six gradient forms, as tappable swatches.
/// Pure render + callbacks — the caller owns all selection state. Cross-platform.
struct PlaylistCoverPicker: View {
    let selectedGradient: PlaylistGradientShape?
    let isPhotoSelected: Bool
    var photoPreview: PlatformImage? = nil
    var showsPhotoOption: Bool = true
    var leadingLabel: LocalizedStringKey = "None"
    /// When set (edit flow), the leading swatch shows the current cover instead of the "none" glyph.
    var leadingCoverArtId: String? = nil
    let onSelectLeading: () -> Void
    var onSelectPhoto: () -> Void = {}
    let onSelectGradient: (PlaylistGradientShape) -> Void

    private var isLeadingSelected: Bool { selectedGradient == nil && !isPhotoSelected }

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    #if os(iOS)
    /// Pixel-art cover picker (prototype 08): checkered clipped swatches, pixel glyphs and captions.
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let dim = Color(pixelHex: palette.dim)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LoBitSpacing.m) {
                PlaylistCoverSwatch(isSelected: isLeadingSelected, label: leadingLabel, action: onSelectLeading) {
                    if let leadingCoverArtId {
                        PixelCoverArt(coverArtId: leadingCoverArtId)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        PixelPlaylistSheetsGlyph(.nosign, size: 32, color: dim)
                    }
                }

                if showsPhotoOption {
                    PlaylistCoverSwatch(isSelected: isPhotoSelected, label: "Photo", action: onSelectPhoto) {
                        if let photoPreview {
                            platformImage(photoPreview)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 60, height: 60)
                                .clipped()
                        } else {
                            PixelPlaylistSheetsGlyph(.photo, size: 32, color: dim)
                        }
                    }
                }

                ForEach(PlaylistGradientShape.allCases) { shape in
                    PlaylistCoverSwatch(
                        isSelected: selectedGradient == shape,
                        label: LocalizedStringKey(shape.displayName),
                        action: { onSelectGradient(shape) }
                    ) {
                        PlaylistGradientView(spec: .neutral(shape: shape))
                    }
                }
            }
            .padding(.vertical, LoBitSpacing.xs)
        }
    }
    #else
    /// macOS keeps the original rounded swatch strip.
    private var legacyBody: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LoBitSpacing.m) {
                PlaylistCoverSwatch(isSelected: isLeadingSelected, label: leadingLabel, action: onSelectLeading) {
                    if let leadingCoverArtId {
                        CoverArtView(id: leadingCoverArtId, size: 120)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: LoBitCornerRadius.standard).fill(Color.secondary.opacity(0.15))
                            Image(systemName: "nosign").font(.title3).foregroundStyle(.secondary)
                        }
                    }
                }

                if showsPhotoOption {
                    PlaylistCoverSwatch(isSelected: isPhotoSelected, label: "Photo", action: onSelectPhoto) {
                        ZStack {
                            if let photoPreview {
                                platformImage(photoPreview).resizable().aspectRatio(1, contentMode: .fill)
                            } else {
                                RoundedRectangle(cornerRadius: LoBitCornerRadius.standard).fill(Color.secondary.opacity(0.15))
                                Image(systemName: "photo").font(.title3).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                ForEach(PlaylistGradientShape.allCases) { shape in
                    PlaylistCoverSwatch(
                        isSelected: selectedGradient == shape,
                        label: LocalizedStringKey(shape.displayName),
                        action: { onSelectGradient(shape) }
                    ) {
                        PlaylistGradientView(spec: .neutral(shape: shape))
                    }
                }
            }
            .padding(.vertical, LoBitSpacing.xs)
        }
    }
    #endif

    private func platformImage(_ image: PlatformImage) -> Image {
        #if canImport(UIKit)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }
}

/// A single 60pt cover-picker swatch — rounded tile + caption, ringed when selected.
struct PlaylistCoverSwatch<Content: View>: View {
    let isSelected: Bool
    let label: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    init(isSelected: Bool, label: LocalizedStringKey, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.isSelected = isSelected
        self.label = label
        self.action = action
        self.content = content
    }

    var body: some View {
        #if os(iOS)
        pixelBody
        #else
        legacyBody
        #endif
    }

    #if os(iOS)
    /// Pixel-art swatch: square clipped panel with an accent ring when selected and a pixel caption.
    private var pixelBody: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let dim = Color(pixelHex: palette.dim)

        return Button(action: action) {
            VStack(spacing: LoBitSpacing.xs) {
                PixelPanel(padding: 0) {
                    content()
                        .frame(width: 60, height: 60)
                }
                .overlay {
                    if isSelected {
                        PixelClippedRectangle()
                            .stroke(accent, lineWidth: 3)
                            .padding(1.5)
                            .allowsHitTesting(false)
                    }
                }
                Text(label)
                    .pixelFont(.caption)
                    .foregroundStyle(isSelected ? accent : dim)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }
    #else
    /// macOS keeps the original rounded swatch tile.
    private var legacyBody: some View {
        Button(action: action) {
            VStack(spacing: LoBitSpacing.xs) {
                content()
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: LoBitCornerRadius.standard))
                    .overlay(
                        RoundedRectangle(cornerRadius: LoBitCornerRadius.standard)
                            .strokeBorder(Color.loBitAccent, lineWidth: isSelected ? 3 : 0)
                    )
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(isSelected ? Color.loBitAccent : Color.secondary)
            }
        }
        .buttonStyle(.plain)
    }
    #endif
}
