// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import SwiftUI
#if os(iOS)
import UIKit

/// Closes the keyboard when the user taps anywhere outside a text field. One tap recognizer is
/// added to the window: it does not cancel or delay the tap, so buttons and rows under the
/// finger still work, and taps on a text field are ignored so editing keeps working.
private final class KeyboardDismissTapHandler: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismissTapHandler()
    private weak var installedWindow: UIWindow?

    func install(on window: UIWindow) {
        guard installedWindow !== window else { return }
        let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.delegate = self
        window.addGestureRecognizer(recognizer)
        installedWindow = window
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        recognizer.view?.endEditing(true)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let current = view {
            if current is UITextField || current is UITextView { return false }
            view = current.superview
        }
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

/// Invisible view that hands its window to `KeyboardDismissTapHandler` once it is on screen.
private struct KeyboardDismissInstaller: UIViewRepresentable {
    final class InstallerView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window {
                KeyboardDismissTapHandler.shared.install(on: window)
            }
        }
    }

    func makeUIView(context: Context) -> InstallerView {
        let view = InstallerView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: InstallerView, context: Context) {}
}
#endif

extension View {
    /// Tapping outside a text field closes the keyboard (iOS; no effect on macOS).
    func dismissesKeyboardOnTapOutside() -> some View {
        #if os(iOS)
        background(KeyboardDismissInstaller().allowsHitTesting(false))
        #else
        self
        #endif
    }
}
