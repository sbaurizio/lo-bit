// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Foundation
import SwiftUI

/// Presentation style of the pixel confirmation dialog (prototype 11).
nonisolated enum PixelDialogStyle: Sendable {
    /// Centered alert card with the warning glyph, Cancel / confirm buttons in a row.
    case alert
    /// Bottom action-style card with stacked confirm and Cancel buttons.
    case actionSheet
}

/// Pixel-art confirmation dialog replacing system alerts / confirmation dialogs on iOS:
/// dimmed backdrop, bracketed checkered panel, glyph and centered title, optional message,
/// accent Cancel and (destructive) accent2 confirm action. A simple fade/scale transition is
/// used unless reduce motion is enabled (`ThemeStore.shared.reduceMotion` or the system setting).
///
/// On macOS it presents the standard system alert with the same title, message, buttons and
/// destructive role, so macOS keeps its native UI.
///
/// Usage:
/// ```swift
/// someView.pixelConfirmationDialog(
///     "Discard Changes?",
///     isPresented: $showDiscard,
///     message: "Your unsaved changes will be lost.",
///     confirmTitle: "Discard",
///     isDestructive: true,
///     onConfirm: { dismiss() },
///     cancelTitle: "Keep Editing"
/// )
/// ```
private struct PixelConfirmationDialogModifier: ViewModifier {
    let title: LocalizedStringKey
    @Binding var isPresented: Bool
    let message: LocalizedStringKey?
    let confirmTitle: LocalizedStringKey
    let isDestructive: Bool
    let cancelTitle: LocalizedStringKey?
    let style: PixelDialogStyle
    let onConfirm: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        let reduceMotion = ThemeStore.shared.reduceMotion || systemReduceMotion
        let transition: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.94))
        let animation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.16)
        content
            .overlay {
                if isPresented {
                    PixelDialogOverlay(
                        title: title,
                        message: message,
                        confirmTitle: confirmTitle,
                        isDestructive: isDestructive,
                        cancelTitle: cancelTitle,
                        style: style,
                        onCancel: { isPresented = false },
                        onConfirm: {
                            onConfirm()
                            isPresented = false
                        }
                    )
                    .transition(transition)
                }
            }
            .animation(animation, value: isPresented)
            .tracksPixelOverlay(isPresented: isPresented)
        #else
        let confirmRole: ButtonRole? = isDestructive ? .destructive : nil
        switch style {
        case .actionSheet:
            content
                .confirmationDialog(title, isPresented: $isPresented, titleVisibility: .visible) {
                    Button(confirmTitle, role: confirmRole) {
                        onConfirm()
                    }
                    if let cancelTitle {
                        Button(cancelTitle, role: .cancel) {}
                    }
                } message: {
                    if let message {
                        Text(message)
                    }
                }
        case .alert:
            content
                .alert(title, isPresented: $isPresented) {
                    Button(confirmTitle, role: confirmRole) {
                        onConfirm()
                    }
                    if let cancelTitle {
                        Button(cancelTitle, role: .cancel) {}
                    }
                } message: {
                    if let message {
                        Text(message)
                    }
                }
        }
        #endif
    }

    #if os(iOS)
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    #endif
}

extension View {
    /// Presents a pixel confirmation dialog over this view (prototype 11 `.dialog-layer`).
    ///
    /// - Parameters:
    ///   - title: Dialog title.
    ///   - isPresented: Binding controlling presentation; the dialog resets it when a button is tapped.
    ///   - message: Optional explanatory message below the title.
    ///   - confirmTitle: Label of the confirming (destructive) button.
    ///   - isDestructive: Draws the confirm button in `accent2` (on the fallback macOS alert,
    ///     marks it with the destructive role).
    ///   - onConfirm: Runs after the dialog closes when confirm is tapped.
    ///   - cancelTitle: Label of the cancel button (defaults to `Cancel`; the Edit Server discard
    ///     dialog uses `Keep Editing`).
    ///   - style: `.alert` (centered) or `.actionSheet` (bottom action card).
    func pixelConfirmationDialog(
        _ title: LocalizedStringKey,
        isPresented: Binding<Bool>,
        message: LocalizedStringKey?,
        confirmTitle: LocalizedStringKey,
        isDestructive: Bool,
        onConfirm: @escaping () -> Void,
        cancelTitle: LocalizedStringKey? = "Cancel",
        style: PixelDialogStyle = .alert
    ) -> some View {
        modifier(PixelConfirmationDialogModifier(
            title: title,
            isPresented: isPresented,
            message: message,
            confirmTitle: confirmTitle,
            isDestructive: isDestructive,
            cancelTitle: cancelTitle,
            style: style,
            onConfirm: onConfirm
        ))
    }
}

#if os(iOS)
/// The iOS overlay: dimmed backdrop plus the bracketed checkered card.
private struct PixelDialogOverlay: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey?
    let confirmTitle: LocalizedStringKey
    let isDestructive: Bool
    let cancelTitle: LocalizedStringKey?
    let style: PixelDialogStyle
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        let palette = ThemeStore.shared.palette

        ZStack {
            Color(pixelHex: palette.bg)
                .opacity(0.85)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}

            switch style {
            case .alert:
                alertCard
                    .frame(maxWidth: 322)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 24)
            case .actionSheet:
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    actionSheetCard
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
    }

    // MARK: - Alert style

    private var alertCard: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)
        let grid = Color(pixelHex: palette.grid)

        return PixelPanel(padding: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    PixelFormGlyph(.warning, size: 32, color: accent2)
                        .padding(.bottom, 8)

                    Text(title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let message {
                        Text(message)
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)

                PixelDivider()

                HStack(spacing: 0) {
                    if let cancelTitle {
                        dialogButton(cancelTitle, color: accent, action: onCancel)
                        Rectangle()
                            .fill(grid)
                            .frame(width: 2, height: 46)
                    }
                    dialogButton(confirmTitle, color: isDestructive ? accent2 : accent, action: onConfirm)
                }
            }
        }
        .pixelBrackets()
    }

    private func dialogButton(_ label: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .pixelFont(.body)
                .foregroundStyle(color)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Action sheet style

    private var actionSheetCard: some View {
        let palette = ThemeStore.shared.palette
        let text = Color(pixelHex: palette.text)
        let dim = Color(pixelHex: palette.dim)
        let accent = Color(pixelHex: palette.accent)
        let accent2 = Color(pixelHex: palette.accent2)

        return PixelPanel(padding: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text(title)
                        .pixelFont(.body)
                        .foregroundStyle(text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let message {
                        Text(message)
                            .pixelFont(.caption)
                            .foregroundStyle(dim)
                            .multilineTextAlignment(.center)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)

                PixelDivider()
                actionButton(confirmTitle, color: isDestructive ? accent2 : accent, action: onConfirm)
                if let cancelTitle {
                    PixelDivider()
                    actionButton(cancelTitle, color: accent, action: onCancel)
                }
            }
        }
        .pixelBrackets()
    }

    private func actionButton(_ label: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .pixelFont(.body)
                .foregroundStyle(color)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
