import Observation
import SwiftUI
import UIKit

/// Which launcher tabs are showing a fruit library (the always-dark shelf). Tabs stay alive
/// under opacity, so `onAppear`/`onDisappear` alone can't say what's on screen; RootView
/// combines this with the selected tab and play.
@Observable
final class ShelfTracker {
    private(set) var tabs: Set<LauncherTab> = []

    func shelfAppeared(in tab: LauncherTab?) {
        if let tab { tabs.insert(tab) }
    }

    func shelfDisappeared(in tab: LauncherTab?) {
        if let tab { tabs.remove(tab) }
    }
}

extension EnvironmentValues {
    /// The launcher tab a view lives in (nil outside the tabs).
    @Entry var launcherTab: LauncherTab?
}

/// Light status-bar content over the dark shelf, without touching the app's colour scheme:
/// a transparent window above the app whose controller asks for `.lightContent`. It takes no
/// touches (they pass to the app's window) and is hidden whenever the shelf isn't on screen.
/// `.toolbarColorScheme` doesn't reach the status bar while the navigation bar is hidden, and
/// `.preferredColorScheme(.dark)` would turn the whole window, tab bar included, to Night.
@MainActor
enum ShelfStatusBar {
    private static var window: UIWindow?

    static func set(light: Bool) {
        if light {
            guard window == nil || window?.isHidden == true else { return }
            guard let scene = activeScene() else { return }
            let w = window ?? makeWindow(scene)
            window = w
            w.isHidden = false
        } else {
            window?.isHidden = true
        }
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    private static func makeWindow(_ scene: UIWindowScene) -> UIWindow {
        let w = PassThroughWindow(windowScene: scene)
        w.windowLevel = .normal + 1
        w.backgroundColor = .clear
        w.isUserInteractionEnabled = false
        w.accessibilityElementsHidden = true
        w.rootViewController = LightStatusBarController()
        return w
    }
}

/// Never the target of a touch, so everything reaches the app's own window below.
private final class PassThroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

private final class LightStatusBarController: UIViewController {
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func loadView() {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        view = v
    }
}
