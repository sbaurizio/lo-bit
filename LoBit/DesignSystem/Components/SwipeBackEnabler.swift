// Cassette — Music client for Subsonic/OpenSubsonic servers
// Copyright (C) 2026 Mathieu Dubart
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

#if os(iOS)
import Foundation
import SwiftUI
import UIKit

/// One shared delegate for every navigation controller's interactive pop gestures.
///
/// `navigationBarBackButtonHidden(true)` also disables `interactivePopGestureRecognizer`,
/// because UIKit's own delegate refuses to begin without a back button to drive, and on iOS 26
/// it disables `interactiveContentPopGestureRecognizer` (the swipe-back from anywhere in the
/// content) for the same reason. Clearing the delegate outright would let the gesture begin on
/// a single-view-controller stack or while a push or pop is still in flight, leaving UIKit to
/// pop a controller that is already leaving.
///
/// A single shared delegate replaces the old per-screen coordinator: per-screen delegate
/// swapping broke with stacked screens, tab switches and sheets (late installation, or the old
/// delegate restored onto a dead coordinator). This one answers the question itself: begin only
/// when there is something to pop back to and no transition is running.
@MainActor
private final class SwipeBackGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackGestureDelegate()

    private final class WeakController {
        weak var controller: UIViewController?

        init(_ controller: UIViewController) {
            self.controller = controller
        }
    }

    private final class Link {
        weak var recognizer: UIGestureRecognizer?
        weak var navigationController: UINavigationController?
        var isContentPop: Bool

        init(recognizer: UIGestureRecognizer, navigationController: UINavigationController, isContentPop: Bool) {
            self.recognizer = recognizer
            self.navigationController = navigationController
            self.isContentPop = isContentPop
        }
    }

    /// Recognizers this delegate drives and the navigation controller they belong to. Weak on
    /// both ends, so a closed sheet or dismissed controller is never kept alive.
    private var links: [Link] = []
    /// Screens whose custom back flow must keep the interactive pop gesture off.
    private var blockedControllers: [WeakController] = []

    func register(
        _ recognizer: UIGestureRecognizer,
        on navigationController: UINavigationController,
        isContentPop: Bool
    ) {
        links.removeAll { $0.recognizer == nil || $0.navigationController == nil }
        if let existing = links.first(where: { $0.recognizer === recognizer }) {
            existing.navigationController = navigationController
            existing.isContentPop = isContentPop
        } else {
            links.append(Link(recognizer: recognizer, navigationController: navigationController, isContentPop: isContentPop))
        }
    }

    private func link(for recognizer: UIGestureRecognizer) -> Link? {
        links.removeAll { $0.recognizer == nil || $0.navigationController == nil }
        return links.first { $0.recognizer === recognizer }
    }

    func setBlocked(_ blocked: Bool, for controller: UIViewController) {
        blockedControllers.removeAll { $0.controller == nil }
        if blocked {
            if !blockedControllers.contains(where: { $0.controller === controller }) {
                blockedControllers.append(WeakController(controller))
            }
        } else {
            blockedControllers.removeAll { $0.controller === controller }
        }
    }

    private func isBlocked(_ controller: UIViewController?) -> Bool {
        guard let controller else { return false }
        blockedControllers.removeAll { $0.controller == nil }
        return blockedControllers.contains { $0.controller === controller }
    }

    nonisolated func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        MainActor.assumeIsolated {
            guard let link = self.link(for: gestureRecognizer),
                  let navigationController = link.navigationController else { return false }
            // Nothing to go back to — popping the root is what corrupts the stack.
            guard navigationController.viewControllers.count > 1 else { return false }
            // A push or pop is still running; starting a second one on top of it is the other
            // way the stack ends up inconsistent.
            guard navigationController.transitionCoordinator == nil else { return false }
            // A screen with an unsaved-changes back flow opts out (EditServerView).
            guard !self.isBlocked(navigationController.topViewController) else { return false }
            // iOS 26 lets people swipe back from anywhere in the content. That recognizer is a
            // pan over the whole screen, so only let it begin for a rightward, mostly-horizontal
            // pan: vertical scrolling and horizontal carousels keep working.
            if link.isContentPop {
                guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
                let velocity = pan.velocity(in: pan.view)
                guard velocity.x > 0, velocity.x > abs(velocity.y) else { return false }
            }
            return true
        }
    }

    /// Lo-Bit: other gestures under the finger (horizontal carousels, row swipe actions, scroll
    /// views) used to win over the edge swipe, so going back failed on some parts of the screen.
    /// They now wait for the edge pan to fail first; it fails at once for touches that do not
    /// start at the left edge, so ordinary scrolling is unaffected. Only the edge recognizer
    /// gets this priority: the iOS 26 content pop must not make scrolling or carousels wait.
    nonisolated func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        MainActor.assumeIsolated {
            guard let link = self.link(for: gestureRecognizer) else { return false }
            return !link.isContentPop
        }
    }
}

/// Installs the shared swipe-back delegate on a navigation controller's pop gestures.
@MainActor
enum SwipeBackEnabler {
    /// Idempotent: safe to call from every appearance and update.
    static func install(on navigationController: UINavigationController) {
        let delegate = SwipeBackGestureDelegate.shared
        if let recognizer = navigationController.interactivePopGestureRecognizer {
            delegate.register(recognizer, on: navigationController, isContentPop: false)
            if recognizer.delegate !== delegate {
                recognizer.delegate = delegate
            }
            if !recognizer.isEnabled {
                recognizer.isEnabled = true
            }
        }
        if #available(iOS 26.0, *),
           let contentRecognizer = interactiveContentPopRecognizer(of: navigationController) {
            delegate.register(contentRecognizer, on: navigationController, isContentPop: true)
            if contentRecognizer.delegate !== delegate {
                contentRecognizer.delegate = delegate
            }
            if !contentRecognizer.isEnabled {
                contentRecognizer.isEnabled = true
            }
        }
    }

    /// Blocks or restores the interactive pop gesture for one screen (used by screens whose
    /// custom back button asks before discarding unsaved changes).
    static func setBlocked(_ blocked: Bool, for controller: UIViewController) {
        SwipeBackGestureDelegate.shared.setBlocked(blocked, for: controller)
    }

    /// iOS 26's full-content back swipe, read through the runtime so a build with an older SDK
    /// (or a renamed property) simply skips it instead of failing to compile or crashing.
    @available(iOS 26.0, *)
    private static func interactiveContentPopRecognizer(of navigationController: UINavigationController) -> UIGestureRecognizer? {
        let key = "interactiveContentPopGestureRecognizer"
        guard navigationController.responds(to: NSSelectorFromString(key)) else { return nil }
        return navigationController.value(forKey: key) as? UIGestureRecognizer
    }
}

/// Installs the shared delegate while the enclosing `NavigationStack` exists. Re-checked on
/// every update and lifecycle callback, because SwiftUI can run the first update before the
/// controller is attached to the `UINavigationController`.
private struct SwipeBackInstallerRepresentable: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> SwipeBackInstallerController {
        SwipeBackInstallerController()
    }

    func updateUIViewController(_ uiViewController: SwipeBackInstallerController, context: Context) {
        uiViewController.installIfAttached()
    }
}

private final class SwipeBackInstallerController: UIViewController {
    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        self.view = view
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        installIfAttached()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        installIfAttached()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        installIfAttached()
    }

    func installIfAttached() {
        if let navigationController {
            SwipeBackEnabler.install(on: navigationController)
        } else {
            // One-shot retry on the next main-actor turn. No recursion: if this controller is
            // never attached to a navigation controller, the retry simply stops.
            Task { @MainActor [weak self] in
                guard let self, let navigationController = self.navigationController else { return }
                SwipeBackEnabler.install(on: navigationController)
            }
        }
    }
}

/// Marks the enclosing pushed screen as one where the interactive pop gesture must stay off.
private struct SwipeBackBlockerRepresentable: UIViewControllerRepresentable {
    final class Coordinator {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> SwipeBackBlockerController {
        SwipeBackBlockerController()
    }

    func updateUIViewController(_ uiViewController: SwipeBackBlockerController, context: Context) {
        uiViewController.mark()
    }

    static func dismantleUIViewController(_ uiViewController: SwipeBackBlockerController, coordinator: Coordinator) {
        MainActor.assumeIsolated {
            uiViewController.clear()
        }
    }
}

private final class SwipeBackBlockerController: UIViewController {
    private weak var markedController: UIViewController?

    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        self.view = view
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        mark()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        mark()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        mark()
    }

    func mark() {
        if let screen = owningScreenController {
            if markedController !== screen {
                clear()
                markedController = screen
            }
            SwipeBackEnabler.setBlocked(true, for: screen)
        } else {
            Task { @MainActor [weak self] in
                guard let self, let screen = self.owningScreenController else { return }
                if self.markedController !== screen {
                    self.clear()
                    self.markedController = screen
                }
                SwipeBackEnabler.setBlocked(true, for: screen)
            }
        }
    }

    func clear() {
        if let markedController {
            SwipeBackEnabler.setBlocked(false, for: markedController)
        }
        markedController = nil
    }

    /// The pushed screen's hosting controller: its direct child in the navigation controller.
    private var owningScreenController: UIViewController? {
        var current: UIViewController? = self
        while let controller = current {
            guard let parent = controller.parent else { return nil }
            if parent is UINavigationController { return controller }
            current = parent
        }
        return nil
    }
}

extension View {
    /// Installs the shared swipe-back delegate for the enclosing navigation stack. Idempotent;
    /// place it once on each `NavigationStack` root (it is also safe on pushed pixel screens).
    func enableSwipeBack() -> some View {
        background(SwipeBackInstallerRepresentable())
    }

    /// Keeps the interactive pop gesture off for the enclosing pushed screen (for custom back
    /// flows that ask before discarding, like unsaved server changes).
    func disablesSwipeBack() -> some View {
        background(SwipeBackBlockerRepresentable())
    }
}
#else
import SwiftUI

extension View {
    /// Swipe-back is iOS-only; macOS keeps the system back button and its own gesture.
    func enableSwipeBack() -> some View {
        self
    }

    /// Swipe-back is iOS-only; no-op on macOS.
    func disablesSwipeBack() -> some View {
        self
    }
}
#endif
