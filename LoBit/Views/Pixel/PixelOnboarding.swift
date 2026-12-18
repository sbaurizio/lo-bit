// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Typography

/// Theme-aware font helper for the few onboarding sizes that are not part of the four
/// `PixelTextRole` roles (98-pt wordmark, 26-pt tagline, 28-pt step titles, 84-pt cache number).
enum PixelOnboardingFont {
    static func font(size: CGFloat, readableSize: CGFloat) -> Font {
        let store = ThemeStore.shared
        if store.readableFont {
            return .system(size: readableSize)
        }
        return .custom(store.theme.fontPostScriptName ?? "VT323-Regular", fixedSize: size)
    }
}

extension View {
    func pixelOnboardingFont(size: CGFloat, readableSize: CGFloat) -> some View {
        font(PixelOnboardingFont.font(size: size, readableSize: readableSize))
    }
}

// MARK: - Extra glyphs (prototype 14)

/// Two 16x16 glyphs from prototype 14 that are not part of `PixelIcons` or `PixelFormGlyphs`:
/// the filled `plusCircle` (cache stepper, Add Provider) and the solid `circle` (complete disc).
nonisolated enum PixelOnboardingGlyphName: Sendable {
    case plusCircle
    case circle
}

nonisolated enum PixelOnboardingGlyphs {
    static func rows(for name: PixelOnboardingGlyphName) -> [String] {
        switch name {
        case .plusCircle:
            return [
                "................",
                ".....xxxxxx.....",
                "...xx......xx...",
                "..x..........x..",
                ".x............x.",
                ".x.....xx.....x.",
                "x......xx......x",
                "x...xxxxxxxx...x",
                "x...xxxxxxxx...x",
                "x......xx......x",
                ".x.....xx.....x.",
                ".x............x.",
                "..x..........x..",
                "...xx......xx...",
                ".....xxxxxx.....",
                "................",
            ]
        case .circle:
            return [
                "................",
                ".....xxxxxx.....",
                "...xxxxxxxxxx...",
                "..xxxxxxxxxxxx..",
                ".xxxxxxxxxxxxxx.",
                ".xxxxxxxxxxxxxx.",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                "xxxxxxxxxxxxxxxx",
                ".xxxxxxxxxxxxxx.",
                ".xxxxxxxxxxxxxx.",
                "..xxxxxxxxxxxx..",
                "...xxxxxxxxxx...",
                ".....xxxxxx.....",
                "................",
            ]
        }
    }
}

/// Draws a prototype-14 glyph from its 16x16 grid, like `PixelIcon`.
struct PixelOnboardingGlyph: View {
    private let name: PixelOnboardingGlyphName
    private let size: CGFloat
    private let color: Color?

    init(_ name: PixelOnboardingGlyphName, size: CGFloat = 32, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        let fill = color ?? Color(pixelHex: ThemeStore.shared.palette.text)
        let rows = PixelOnboardingGlyphs.rows(for: name)
        Canvas { context, canvasSize in
            let cell = canvasSize.width / 16
            for (rowIndex, row) in rows.enumerated() {
                let cells = Array(row)
                var column = 0
                while column < cells.count {
                    guard cells[column] == "x" else {
                        column += 1
                        continue
                    }
                    let start = column
                    while column < cells.count && cells[column] == "x" {
                        column += 1
                    }
                    let rect = CGRect(
                        x: CGFloat(start) * cell,
                        y: CGFloat(rowIndex) * cell,
                        width: CGFloat(column - start) * cell,
                        height: cell
                    )
                    context.fill(Path(rect), with: .color(fill))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Wordmark

/// Pixel "LO-BIT" wordmark (prototype `.wordmark`): VT323 98 pt with the accent2 and line
/// drop shadows offset 4 and 8 points.
struct PixelOnboardingWordmark: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let line = Color(pixelHex: palette.line)
        let accent2 = Color(pixelHex: palette.accent2)
        let text = Color(pixelHex: palette.text)

        ZStack {
            wordmarkText(color: line)
                .offset(x: 8, y: 8)
            wordmarkText(color: accent2)
                .offset(x: 4, y: 4)
            wordmarkText(color: text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "LO-BIT"))
        .accessibilityAddTraits(.isHeader)
    }

    private func wordmarkText(color: Color) -> some View {
        Text(verbatim: "LO-BIT")
            .pixelOnboardingFont(size: 98, readableSize: 98)
            .foregroundStyle(color)
            .tracking(98 * 0.03)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Step indicator

/// Pixel step indicator (prototype `.steps`): "STEP n/5", an optional `OPTIONAL` badge and a
/// 5-segment bar (completed segments in accent, current head in accent2, future in bg2).
struct PixelOnboardingStepIndicator: View {
    let step: Int
    let isOptional: Bool

    init(step: Int, isOptional: Bool = false) {
        self.step = step
        self.isOptional = isOptional
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let accent2 = Color(pixelHex: palette.accent2)

        HStack(spacing: 8) {
            Text(verbatim: "STEP \(step)/5")
                .pixelFont(.caption)
                .foregroundStyle(text)
                .tracking(16 * 0.08)
                .lineLimit(1)
                .fixedSize()

            if isOptional {
                Text(verbatim: "OPTIONAL")
                    .pixelFont(.caption)
                    .foregroundStyle(accent2)
                    .tracking(16 * 0.08)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .overlay {
                        Rectangle()
                            .strokeBorder(accent2, lineWidth: 2)
                            .allowsHitTesting(false)
                    }
            }

            // Mid-segment value keeps the head on `step` for steps 1...5 (PixelSegmentBar fills
            // `Int(value * segments)` segments and draws the next one as the accent2 head).
            PixelSegmentBar(
                value: (Double(step) - 0.5) / 5.0,
                segments: 5,
                height: 8,
                gap: 4
            )
            .accessibilityHidden(true)
        }
        .frame(minHeight: 22)
        .padding(.bottom, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step) of 5"))
    }
}

// MARK: - Welcome Anna hero

/// Anna in the welcome hero (prototype `.hero-anna`): 95x127 sprite at 2x with the soft accent
/// radial glow behind her, idle blink and sparkles through `PilotPortrait`.
struct PixelOnboardingAnnaHero: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: accent.opacity(0.15), location: 0),
                            .init(color: accent.opacity(0.05), location: 0.42),
                            .init(color: accent.opacity(0), location: 0.68),
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: 140
                    )
                )
                .frame(width: 280, height: 280)

            PilotPortrait(isActive: false)
                .frame(width: 190, height: 254)
        }
        .frame(width: 190, height: 254)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Anna, Lo-Bit's pilot"))
    }
}

// MARK: - Step hero

/// Header block shared by the three optional steps (prototype `.step-hero`): pixel art on top,
/// centered title with accent2 drop shadow and centered dim description.
struct PixelOnboardingStepHero<Art: View>: View {
    private let title: LocalizedStringKey
    private let subtitle: LocalizedStringKey
    private let art: Art

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder art: () -> Art
    ) {
        self.title = title
        self.subtitle = subtitle
        self.art = art()
    }

    var body: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent2 = Color(pixelHex: palette.accent2)

        VStack(spacing: 0) {
            art

            Text(title)
                .pixelOnboardingFont(size: 28, readableSize: 18)
                .foregroundStyle(text)
                .shadow(color: accent2, radius: 0, x: 2, y: 2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            Text(subtitle)
                .pixelFont(.caption)
                .foregroundStyle(dim)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .padding(.top, 2)
        .padding(.horizontal, 8)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Cache waveform hero

/// Seven-bar pixel waveform of the cache step (prototype `.wave`): same heights, opacities,
/// durations and delays as the prototype, breathing from 28% to 100% scale; frozen at full
/// height when reduce motion is on.
struct PixelOnboardingWaveformHero: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var animate = false

    private nonisolated static let heights: [CGFloat] = [28, 52, 38, 72, 44, 56, 30]
    private nonisolated static let opacities: [Double] = [0.35, 0.53, 0.71, 0.35, 0.53, 0.71, 0.35]
    private nonisolated static let delays: [Double] = [0.0, 0.12, 0.22, 0.06, 0.17, 0.09, 0.20]
    private nonisolated static let durations: [Double] = [0.72, 0.65, 0.78, 0.60, 0.70, 0.68, 0.75]

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let accent = Color(pixelHex: store.palette.accent)

        HStack(alignment: .center, spacing: 7) {
            ForEach(0..<7, id: \.self) { index in
                let barAnimation: Animation? = motionAllowed
                    ? Animation.easeInOut(duration: Self.durations[index])
                        .repeatForever(autoreverses: true)
                        .delay(Self.delays[index])
                    : nil
                Rectangle()
                    .fill(accent.opacity(Self.opacities[index]))
                    .frame(width: 9, height: Self.heights[index])
                    .scaleEffect(x: 1, y: motionAllowed ? (animate ? 1 : 0.28) : 1, anchor: .center)
                    .animation(barAnimation, value: animate)
            }
        }
        .frame(height: 90)
        .accessibilityHidden(true)
        .onAppear {
            if motionAllowed { animate = true }
        }
        .onChange(of: motionAllowed) { _, allowed in
            animate = allowed
        }
    }
}

// MARK: - ListenBrainz hero

/// Two pixel discs orbiting a shared centre and swapping places (prototype `drawLBHero()`):
/// 55x25 logical pixels scaled 4x to 220x100, stepped at ~12 fps with `TimelineView`.
/// The front disc is larger and drawn on top, the back one smaller and dithered.
/// Reduce motion freezes them side by side.
struct PixelOnboardingListenBrainzHero: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let palette = store.palette

        Group {
            if motionAllowed {
                TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { timeline in
                    PixelOnboardingLBHeroCanvas(
                        palette: palette,
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        still: false
                    )
                }
            } else {
                PixelOnboardingLBHeroCanvas(palette: palette, time: 0, still: true)
            }
        }
        .frame(width: 220, height: 100)
        .accessibilityHidden(true)
    }
}

private struct PixelOnboardingLBHeroCanvas: View {
    let palette: PixelPalette
    let time: TimeInterval
    let still: Bool

    var body: some View {
        let pinkFill = Color(pixelHex: palette.accent2)
        let pinkRim = Self.rimColor(from: palette.accent2)
        let cyanFill = Color(pixelHex: palette.accent)
        let cyanRim = Self.rimColor(from: palette.accent)
        let time = self.time
        let still = self.still

        Canvas { context, size in
            let cell = min(size.width / 55.0, size.height / 25.0)
            guard cell > 0 else { return }
            let originX = (size.width - cell * 55.0) / 2
            let originY = (size.height - cell * 25.0) / 2

            let cx = 27.5
            let cy = 12.5
            let baseR = 8.6
            let orbit = 9.0
            let theta = still ? Double.pi : time * 1.7
            let depthA = sin(theta)
            let cosTheta = cos(theta)

            let pink: (x: Double, y: Double, r: Double, fill: Color, rim: Color) = (
                x: cx + cosTheta * orbit,
                y: cy - depthA * 1.5,
                r: baseR + depthA * 1.4,
                fill: pinkFill,
                rim: pinkRim
            )
            let cyan: (x: Double, y: Double, r: Double, fill: Color, rim: Color) = (
                x: cx - cosTheta * orbit,
                y: cy + depthA * 1.5,
                r: baseR - depthA * 1.4,
                fill: cyanFill,
                rim: cyanRim
            )
            // Ascending depth (pink depth = depthA, cyan = -depthA): back first, front last.
            // Ties keep the prototype's stable order (pink then cyan).
            let discs: [(x: Double, y: Double, r: Double, fill: Color, rim: Color)] =
                depthA > 0 ? [cyan, pink] : [pink, cyan]

            for y in 0..<25 {
                for x in 0..<55 {
                    let px = Double(x) + 0.5
                    let py = Double(y) + 0.5
                    var color: Color? = nil

                    for (index, disc) in discs.enumerated() {
                        let dx = px - disc.x
                        let dy = py - disc.y
                        let dist = (dx * dx + dy * dy).squareRoot()
                        if dist > disc.r { continue }
                        let isBack = index != 1
                        if dist > disc.r - 2.2 {
                            color = (x + y) % 2 == 1 ? disc.rim : disc.fill
                        } else {
                            color = isBack && (x + y) % 2 == 0 ? disc.rim : disc.fill
                        }
                    }

                    if let color {
                        let rect = CGRect(
                            x: originX + CGFloat(x) * cell,
                            y: originY + CGFloat(y) * cell,
                            width: cell,
                            height: cell
                        )
                        context.fill(Path(rect), with: .color(color))
                    }
                }
            }

        }
    }

    private static func rimColor(from hex: String) -> Color {
        guard let rgb = PixelRGB(hex: hex) else { return Color(pixelHex: hex) }
        let factor = 0.78
        return Color(
            .sRGB,
            red: Double(rgb.r) / 255.0 * factor,
            green: Double(rgb.g) / 255.0 * factor,
            blue: Double(rgb.b) / 255.0 * factor,
            opacity: 1.0
        )
    }
}

// MARK: - External providers hero

/// Bobbing octagon with the pixel external-link glyph (prototype `.prov-hero` / `.bob-wrap`),
/// frozen at rest when reduce motion is on.
struct PixelOnboardingProvidersHero: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var bobbing = false

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion
        let accent = Color(pixelHex: store.palette.accent)
        let scale: CGFloat = motionAllowed ? (bobbing ? 1.08 : 0.94) : 1
        let offsetY: CGFloat = motionAllowed ? (bobbing ? -5 : 5) : 0
        let bobAnimation: Animation? = motionAllowed
            ? Animation.easeInOut(duration: 1.1).repeatForever(autoreverses: true)
            : nil

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: accent.opacity(0.078), location: 0),
                            .init(color: accent.opacity(0), location: 0.68),
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: 110
                    )
                )
                .frame(width: 220, height: 220)

            PixelOnboardingOctagon()
                .fill(accent.opacity(0.11))
                .frame(width: 96, height: 96)
                .overlay {
                    PixelFormGlyph(.external, size: 48, color: accent)
                }
                .scaleEffect(scale)
                .offset(y: offsetY)
                .animation(bobAnimation, value: bobbing)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
        .accessibilityHidden(true)
        .onAppear {
            if motionAllowed { bobbing = true }
        }
        .onChange(of: motionAllowed) { _, allowed in
            bobbing = allowed
        }
    }
}

private struct PixelOnboardingOctagon: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let x0 = rect.minX
        let y0 = rect.minY
        var path = Path()
        path.move(to: CGPoint(x: x0 + w * 0.30, y: y0))
        path.addLine(to: CGPoint(x: x0 + w * 0.70, y: y0))
        path.addLine(to: CGPoint(x: x0 + w, y: y0 + h * 0.30))
        path.addLine(to: CGPoint(x: x0 + w, y: y0 + h * 0.70))
        path.addLine(to: CGPoint(x: x0 + w * 0.70, y: y0 + h))
        path.addLine(to: CGPoint(x: x0 + w * 0.30, y: y0 + h))
        path.addLine(to: CGPoint(x: x0, y: y0 + h * 0.70))
        path.addLine(to: CGPoint(x: x0, y: y0 + h * 0.30))
        path.closeSubpath()
        return path
    }
}

// MARK: - Complete check disc

/// Pixel check disc of the complete screen (prototype `.done-mark`): 72-pt filled circle glyph
/// in accent with the 30-pt check glyph centered in `bg`.
struct PixelOnboardingCheckDisc: View {
    var body: some View {
        let palette = ThemeStore.shared.palette
        let accent = Color(pixelHex: palette.accent)
        let bg = Color(pixelHex: palette.bg)

        ZStack {
            PixelOnboardingGlyph(.circle, size: 72, color: accent)
            PixelIcon(.check, size: 30, color: bg)
        }
        .frame(width: 72, height: 72)
        .accessibilityHidden(true)
    }
}

// MARK: - Spinner

/// Pixel loading spinner (prototype `.spinner`): 18-pt disc made of two opposite quarter wedges
/// rotating in four steps per second; static when reduce motion is on.
struct PixelOnboardingSpinner: View {
    let color: Color
    var size: CGFloat = 18

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    init(color: Color, size: CGFloat = 18) {
        self.color = color
        self.size = size
    }

    var body: some View {
        let store = ThemeStore.shared
        let motionAllowed = !store.reduceMotion && !systemReduceMotion

        Group {
            if motionAllowed {
                TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                    let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.25)
                    spinner(rotationSteps: tick % 4)
                }
            } else {
                spinner(rotationSteps: 0)
            }
        }
        .frame(width: size, height: size)
    }

    private func spinner(rotationSteps: Int) -> some View {
        let fill = color
        let rotation = Double(rotationSteps) * Double.pi / 2
        return Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let radius = min(canvasSize.width, canvasSize.height) / 2
            guard radius > 0 else { return }
            for baseDegrees in [-90.0, 90.0] {
                let start = baseDegrees * Double.pi / 180 + rotation
                let end = start + Double.pi / 2
                var path = Path()
                path.move(to: center)
                let steps = 6
                for step in 0...steps {
                    let angle = start + (end - start) * Double(step) / Double(steps)
                    let point = CGPoint(
                        x: center.x + CGFloat(cos(angle)) * radius,
                        y: center.y + CGFloat(sin(angle)) * radius
                    )
                    path.addLine(to: point)
                }
                path.closeSubpath()
                context.fill(path, with: .color(fill))
            }
        }
    }
}

// MARK: - Buttons

/// Primary pixel button (prototype `.primary-btn`): 52 pt high, body pixel font, optional
/// spinner before the label while working. Disabled opacity comes from `PixelButtonStyle`.
struct PixelOnboardingPrimaryButton: View {
    let title: LocalizedStringKey
    let isWorking: Bool
    let action: () -> Void

    init(title: LocalizedStringKey, isWorking: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isWorking = isWorking
        self.action = action
    }

    var body: some View {
        let bg = Color(pixelHex: ThemeStore.shared.palette.bg)
        Button(action: action) {
            HStack(spacing: 10) {
                if isWorking {
                    PixelOnboardingSpinner(color: bg)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .pixelFont(.body)
            }
            .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.pixel)
    }
}

/// Centered text Skip button (prototype `.skip-btn`): dim label font, accent while pressed.
private struct PixelOnboardingSkipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let palette = ThemeStore.shared.palette
        return configuration.label
            .pixelFont(.label)
            .foregroundStyle(Color(pixelHex: configuration.isPressed ? palette.accent : palette.dim))
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
    }
}

/// Fixed bottom bar of the optional steps (prototype `.bottom-bar`): full-width primary button
/// and centered Skip button below it.
struct PixelOnboardingBottomBar: View {
    let primaryTitle: LocalizedStringKey
    let onPrimary: () -> Void
    let onSkip: (() -> Void)?
    let skipTitle: LocalizedStringKey

    init(
        primaryTitle: LocalizedStringKey,
        onPrimary: @escaping () -> Void,
        onSkip: (() -> Void)? = nil,
        skipTitle: LocalizedStringKey = "Skip"
    ) {
        self.primaryTitle = primaryTitle
        self.onPrimary = onPrimary
        self.onSkip = onSkip
        self.skipTitle = skipTitle
    }

    var body: some View {
        VStack(spacing: 8) {
            PixelOnboardingPrimaryButton(title: primaryTitle, isWorking: false, action: onPrimary)
            if let onSkip {
                Button(action: onSkip) {
                    Text(skipTitle)
                }
                .buttonStyle(PixelOnboardingSkipButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }
}

#endif
