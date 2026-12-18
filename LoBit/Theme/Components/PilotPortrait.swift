// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import CoreGraphics
import Foundation
import SwiftUI

/// Everything needed to draw one pilot portrait: pixel grid, palette, animation overlays,
/// headset glow box and sparkle positions. Pure data, no app dependencies.
nonisolated struct PilotSprite: Sendable, Equatable {
    let width: Int
    let height: Int
    let alphabet: String
    let palette: [UInt32]
    let rows: [String]
    let blinkPatch: [PilotPixel]
    let singPatch: [PilotPixel]
    let glowMinX: Int
    let glowMaxX: Int
    let glowMinY: Int
    let glowMaxY: Int
    let glowColors: [Int: UInt32]
    let sparkles: [PilotPixel]

    static let anna = PilotSprite(
        width: AnnaPilotData.width,
        height: AnnaPilotData.height,
        alphabet: AnnaPilotData.alphabet,
        palette: AnnaPilotData.palette,
        rows: AnnaPilotData.rows,
        blinkPatch: AnnaPilotData.blinkPatch,
        singPatch: AnnaPilotData.singPatch,
        glowMinX: AnnaPilotData.glowMinX,
        glowMaxX: AnnaPilotData.glowMaxX,
        glowMinY: AnnaPilotData.glowMinY,
        glowMaxY: AnnaPilotData.glowMaxY,
        glowColors: AnnaPilotData.glowColors,
        sparkles: AnnaPilotData.sparkles
    )

    static let susie = PilotSprite(
        width: SusiePilotData.width,
        height: SusiePilotData.height,
        alphabet: SusiePilotData.alphabet,
        palette: SusiePilotData.palette,
        rows: SusiePilotData.rows,
        blinkPatch: SusiePilotData.blinkPatch,
        singPatch: SusiePilotData.singPatch,
        glowMinX: SusiePilotData.glowMinX,
        glowMaxX: SusiePilotData.glowMaxX,
        glowMinY: SusiePilotData.glowMinY,
        glowMaxY: SusiePilotData.glowMaxY,
        glowColors: SusiePilotData.glowColors,
        sparkles: SusiePilotData.sparkles
    )

    /// Decodes `rows` into palette indices (row-major, `width * height`). Characters outside
    /// `alphabet` fall back to index 0 and short rows keep index 0 padding, matching the
    /// renderer. Returns nil when the grid dimensions are unusable.
    var pixelIndices: [Int]? {
        guard width > 0, height > 0, rows.count >= height else { return nil }
        var lookup: [Character: Int] = [:]
        lookup.reserveCapacity(alphabet.count)
        for (index, character) in alphabet.enumerated() {
            lookup[character] = index
        }
        var indices = [Int](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = Array(rows[y])
            let count = min(width, row.count)
            for x in 0..<count {
                indices[y * width + x] = lookup[row[x]] ?? 0
            }
        }
        return indices
    }
}

/// Decoded frames of a theme-pack pilot, shown as-is with nearest-neighbour scaling.
nonisolated struct PilotPackFrames: @unchecked Sendable {
    let base: CGImage
    let blink: CGImage?
    let sing: CGImage?
    let glow: CGImage?
}

/// One pilot loaded from an installed theme pack (before it joins the catalog).
nonisolated struct InstalledPackPilot: Sendable {
    let themeID: String
    let themeName: String
    let pilotID: String
    let displayName: String
    let frames: PilotPackFrames
    let sparkles: [PilotPixel]
    /// Square face crop in sprite pixels (mini player, queue); nil = `Pilot.defaultPackFace`.
    var face: CGRect? = nil
}

/// One pilot: stable id, display name and either a built-in pixel sprite or the frames of a
/// theme-pack pilot.
nonisolated struct Pilot: Sendable, Identifiable, Equatable {
    static let packIDPrefix = "pack:"

    let id: String
    let displayName: String
    let sprite: PilotSprite?
    let frames: PilotPackFrames?
    let sparkles: [PilotPixel]
    let themeID: String?
    let themeName: String?
    /// Square crop of the face in sprite pixels, used where the pilot appears as a small avatar
    /// (mini player, queue).
    let face: CGRect

    /// Face crop for pack pilots that do not declare one: a large square in the upper middle,
    /// which frames the head of a head-and-shoulders portrait.
    static let defaultPackFace = CGRect(x: 12, y: 24, width: 56, height: 56)

    init(id: String, displayName: String, sprite: PilotSprite, face: CGRect) {
        self.id = id
        self.displayName = displayName
        self.sprite = sprite
        self.frames = nil
        self.sparkles = sprite.sparkles
        self.themeID = nil
        self.themeName = nil
        self.face = face
    }

    init(pack: InstalledPackPilot) {
        self.id = Self.packID(themeID: pack.themeID, pilotID: pack.pilotID)
        self.displayName = pack.displayName
        self.sprite = nil
        self.frames = pack.frames
        self.sparkles = pack.sparkles
        self.themeID = pack.themeID
        self.themeName = pack.themeName
        self.face = pack.face ?? Self.defaultPackFace
    }

    static func packID(themeID: String, pilotID: String) -> String {
        "\(packIDPrefix)\(themeID):\(pilotID)"
    }

    var isBuiltIn: Bool { sprite != nil }
    var width: Int { sprite?.width ?? ThemeManifest.PilotEntry.frameWidth }
    var height: Int { sprite?.height ?? ThemeManifest.PilotEntry.frameHeight }

    static func == (lhs: Pilot, rhs: Pilot) -> Bool {
        lhs.id == rhs.id
            && lhs.displayName == rhs.displayName
            && lhs.sprite == rhs.sprite
            && lhs.sparkles == rhs.sparkles
            && lhs.themeID == rhs.themeID
            && lhs.themeName == rhs.themeName
            && lhs.face == rhs.face
            && (lhs.frames != nil) == (rhs.frames != nil)
    }
}

/// Pilot catalog: the built-in pilots plus the pilots of installed theme packs. Unknown ids
/// fall back to Anna.
@MainActor
enum PilotCatalog {
    static let annaID = "anna"
    static let susieID = "susie"
    static let defaultID = annaID

    static let anna = Pilot(
        id: annaID, displayName: "Anna", sprite: .anna,
        face: CGRect(x: 22, y: 38, width: 40, height: 40)
    )
    static let susie = Pilot(
        id: susieID, displayName: "Susie", sprite: .susie,
        face: CGRect(x: 14, y: 30, width: 50, height: 50)
    )

    static let builtIns: [Pilot] = [anna, susie]
    private(set) static var packPilots: [Pilot] = []

    static var all: [Pilot] { builtIns + packPilots }

    static func setPackPilots(_ pilots: [Pilot]) {
        packPilots = pilots
        PilotSpriteCache.removeAll()
    }

    static func setInstalledPackPilots(_ installed: [InstalledPackPilot]) {
        setPackPilots(installed.map { Pilot(pack: $0) })
    }

    static func existingPilot(id: String) -> Pilot? {
        all.first(where: { $0.id == id })
    }

    static func pilot(id: String) -> Pilot {
        existingPilot(id: id) ?? anna
    }

    static func displayName(for id: String) -> String {
        pilot(id: id).displayName
    }

    static func packPilotName(forThemeID themeID: String) -> String? {
        packPilots.first(where: { $0.themeID == themeID })?.displayName
    }
}

/// Builds the pilot sprite frames from the generated pixel data. No app dependencies.
nonisolated enum PilotSpriteRenderer {
    /// Renders Anna; kept for callers that do not pick a pilot.
    static func image(blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        image(sprite: .anna, blink: blink, sing: sing, glow: glow)
    }

    static func image(sprite: PilotSprite, blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        let width = sprite.width
        let height = sprite.height
        guard let baseIndices = sprite.pixelIndices else { return nil }
        var indices = baseIndices

        if blink {
            apply(sprite.blinkPatch, to: &indices, width: width, height: height)
        }
        if sing {
            apply(sprite.singPatch, to: &indices, width: width, height: height)
        }

        let glowPalette = sprite.glowColors
        let palette = sprite.palette
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let index = indices[y * width + x]
                let hex: UInt32
                if glow,
                   x >= sprite.glowMinX,
                   x <= sprite.glowMaxX,
                   y >= sprite.glowMinY,
                   y <= sprite.glowMaxY,
                   let glowHex = glowPalette[index] {
                    hex = glowHex
                } else if index >= 0, index < palette.count {
                    hex = palette[index]
                } else {
                    hex = 0x000000
                }
                let offset = (y * width + x) * 4
                bytes[offset] = UInt8((hex >> 16) & 0xFF)
                bytes[offset + 1] = UInt8((hex >> 8) & 0xFF)
                bytes[offset + 2] = UInt8(hex & 0xFF)
                bytes[offset + 3] = 255
            }
        }

        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(
            rawValue: CGBitmapInfo.byteOrder32Big.rawValue
                | CGImageAlphaInfo.premultipliedLast.rawValue
        )
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    private static func apply(
        _ patch: [PilotPixel],
        to indices: inout [Int],
        width: Int,
        height: Int
    ) {
        for pixel in patch where pixel.x >= 0 && pixel.x < width && pixel.y >= 0 && pixel.y < height {
            indices[pixel.y * width + pixel.x] = pixel.index
        }
    }
}

/// Picks the frame of a theme-pack pilot for the requested animation state. Missing optional
/// frames fall back to the base frame; the sing frame takes priority over glow on ticks where
/// both are due (the built-in sing ticks are a subset of the glow ticks), so both frames show
/// while music plays.
nonisolated enum PilotFrameSelector {
    static func image(frames: PilotPackFrames, blink: Bool, sing: Bool, glow: Bool) -> CGImage {
        if sing, let singFrame = frames.sing {
            return singFrame
        }
        if glow, let glowFrame = frames.glow {
            return glowFrame
        }
        if blink, let blinkFrame = frames.blink {
            return blinkFrame
        }
        return frames.base
    }
}

/// Caches rendered pilot frames keyed by (pilot id, blink, sing, glow) on the main actor.
@MainActor
enum PilotSpriteCache {
    private nonisolated struct Key: Hashable {
        let pilotId: String
        let blink: Bool
        let sing: Bool
        let glow: Bool
    }

    private static var images: [Key: CGImage] = [:]

    static func removeAll() {
        images.removeAll()
    }

    static func image(pilotId: String, blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        let pilot = PilotCatalog.pilot(id: pilotId)
        let key = Key(pilotId: pilot.id, blink: blink, sing: sing, glow: glow)
        if let cached = images[key] {
            return cached
        }
        let rendered: CGImage?
        if let frames = pilot.frames {
            rendered = PilotFrameSelector.image(frames: frames, blink: blink, sing: sing, glow: glow)
        } else if let sprite = pilot.sprite {
            rendered = PilotSpriteRenderer.image(
                sprite: sprite,
                blink: blink,
                sing: sing,
                glow: glow
            )
        } else {
            rendered = nil
        }
        guard let rendered else { return nil }
        images[key] = rendered
        return rendered
    }

    /// Image for the currently selected pilot; existing call sites use this form.
    static func image(blink: Bool, sing: Bool, glow: Bool) -> CGImage? {
        image(pilotId: ThemeStore.shared.pilotId, blink: blink, sing: sing, glow: glow)
    }

    /// The selected pilot's face (still frame), cropped for small avatars.
    static func faceImage() -> CGImage? {
        let pilot = PilotCatalog.pilot(id: ThemeStore.shared.pilotId)
        return image(pilotId: pilot.id, blink: false, sing: false, glow: false)?.cropping(to: pilot.face)
    }
}

/// Animated pixel-art portrait of the selected pilot, with sparkles when motion is allowed.
struct PilotPortrait: View {
    private let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    init(isActive: Bool) {
        self.isActive = isActive
    }

    var body: some View {
        let store = ThemeStore.shared
        let pilot = PilotCatalog.pilot(id: store.pilotId)
        let motionAllowed = !store.reduceMotion && !systemReduceMotion && store.pilotAnimates
        let live = isActive && motionAllowed
        let sings = store.pilotSings
        let blinks = store.pilotBlinks
        let sparkleColor = Color(pixelHex: "#e6fbff")
        let sparkleAccent = Color(pixelHex: "#ff5ac0")

        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
            let blink = motionAllowed && blinks && (isActive ? tick % 14 == 0 : tick % 16 == 0)
            let sing = live && sings && tick % 4 == 1
            let glow = live && tick % 2 == 1

            portraitImage(pilotId: pilot.id, blink: blink, sing: sing, glow: glow)
                .overlay {
                    if motionAllowed {
                        Canvas { context, size in
                            let cell = size.width / CGFloat(pilot.width)
                            for (index, sparkle) in pilot.sparkles.enumerated() {
                                let p = (tick + index * 2) % 6
                                let phase = p < 2 ? 2 : (p < 4 ? 1 : 0)
                                guard phase >= 1 else { continue }
                                let center = CGRect(
                                    x: CGFloat(sparkle.x) * cell,
                                    y: CGFloat(sparkle.y) * cell,
                                    width: cell,
                                    height: cell
                                )
                                context.fill(Path(center), with: .color(sparkleColor))
                                if phase == 2 {
                                    let neighbours: [(Int, Int)] = [(-1, 0), (1, 0), (0, -1), (0, 1)]
                                    for (dx, dy) in neighbours {
                                        let rect = CGRect(
                                            x: CGFloat(sparkle.x + dx) * cell,
                                            y: CGFloat(sparkle.y + dy) * cell,
                                            width: cell,
                                            height: cell
                                        )
                                        context.fill(Path(rect), with: .color(sparkleAccent))
                                    }
                                }
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func portraitImage(pilotId: String, blink: Bool, sing: Bool, glow: Bool) -> some View {
        let pilot = PilotCatalog.pilot(id: pilotId)
        let aspect = CGFloat(pilot.width) / CGFloat(pilot.height)
        if let image = PilotSpriteCache.image(pilotId: pilotId, blink: blink, sing: sing, glow: glow) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .aspectRatio(aspect, contentMode: .fit)
        } else {
            Color.clear
                .aspectRatio(aspect, contentMode: .fit)
        }
    }
}
