// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import SwiftUI
import UIKit

/// The shared pixel back button for pushed screens (same look and behaviour as Settings):
/// hidden system back button, pixel chevron in the navigation toolbar slot, a dismiss latch,
/// and the interactive swipe-back gesture. The button only appears when the hosting navigation
/// stack has a screen to pop back to, so the same screen shown as a tab root or as the root of
/// a sheet gets no back arrow.
private struct PixelBackButtonModifier: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    /// Latches on the first back tap. The toolbar button stays hit-testable while the push
    /// animation is still running, so without this a second tap can ask for a second pop
    /// while the first is in flight.
    @State private var isDismissing = false
    /// True when the enclosing navigation stack has a previous screen to go back to.
    @State private var canGoBack = false

    func body(content: Content) -> some View {
        content
            .background {
                PixelNavigationDepthReader { canGoBack = $0 }
            }
            .navigationBarBackButtonHidden(true)
            .enableSwipeBack()
            .toolbar {
                if canGoBack {
                    ToolbarItem(placement: .navigation) {
                        Button {
                            guard !isDismissing else { return }
                            isDismissing = true
                            dismiss()
                        } label: {
                            PixelIcon(.chevronLeft, size: 24, color: Color(pixelHex: ThemeStore.shared.palette.text))
                                .frame(width: 40, height: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")
                    }
                    .loBitSharedBackgroundVisibility(.hidden)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

/// Reports whether the enclosing `UINavigationController` has more than one screen on its stack,
/// the same condition `enableSwipeBack()` uses before allowing the interactive pop gesture.
private struct PixelNavigationDepthReader: UIViewControllerRepresentable {
    let onChange: (Bool) -> Void

    func makeUIViewController(context: Context) -> PixelNavigationDepthProbe {
        let probe = PixelNavigationDepthProbe()
        probe.onChange = onChange
        probe.report()
        return probe
    }

    func updateUIViewController(_ uiViewController: PixelNavigationDepthProbe, context: Context) {
        uiViewController.onChange = onChange
        uiViewController.report()
    }
}

private final class PixelNavigationDepthProbe: UIViewController {
    var onChange: ((Bool) -> Void)?
    private var lastReported: Bool?

    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        self.view = view
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        report()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        report()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        report()
    }

    /// Reads the stack on the next main-actor turn so SwiftUI has finished attaching this probe
    /// to the hosting navigation controller.
    func report() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let canGoBack = (self.navigationController?.viewControllers.count ?? 1) > 1
            guard self.lastReported != canGoBack else { return }
            self.lastReported = canGoBack
            self.onChange?(canGoBack)
        }
    }
}

extension View {
    /// Applies the shared pixel back button. No-op when there is nothing to go back to.
    func pixelBackButton() -> some View {
        modifier(PixelBackButtonModifier())
    }
}
#else
import SwiftUI

extension View {
    /// macOS keeps the system back button; the pixel one is iOS-only.
    func pixelBackButton() -> some View {
        self
    }
}
#endif
