import SwiftUI
import UIKit

/// The stylus (Pear's touch screen): a clear view over the game picture that claims only the
/// touches landing on the touch screen, wherever the renderer placed it (`ScreenMap`), and sends
/// them as touch-screen pixels. Touches elsewhere fall through to the views behind; the touch
/// controls sit above it and keep only their own hit areas, so a touch no control claims reaches
/// this view.
///
/// One finger is the stylus: the first that lands on the screen. While it stays down it follows
/// the finger, clamped to the screen's edge if it slides off, and lifting it lifts the pen.
/// CORE-ABI v1.2 wants a call per change, so only a new pixel is sent.
struct TouchScreenView: UIViewRepresentable {
    let map: ScreenMap
    let onTouch: ((x: Int, y: Int)?) -> Void

    func makeUIView(context: Context) -> TouchScreenUIView {
        let view = TouchScreenUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Touch screen"
        view.accessibilityTraits = .allowsDirectInteraction
        view.accessibilityIdentifier = "play.touchScreen"
        return view
    }

    func updateUIView(_ view: TouchScreenUIView, context: Context) {
        view.map = map
        view.onTouch = onTouch
    }
}

final class TouchScreenUIView: UIView {
    var map: ScreenMap?
    var onTouch: (((x: Int, y: Int)?) -> Void)?

    private var stylus: UITouch?
    private var last: (x: Int, y: Int)?

    /// Only points on the touch screen are ours.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        map?.touchPixel(at: point, in: bounds.size) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard stylus == nil, let map else { return }
        for touch in touches {
            if let pixel = map.touchPixel(at: touch.location(in: self), in: bounds.size) {
                stylus = touch
                send(pixel)
                return
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let stylus, touches.contains(stylus), let map else { return }
        if let pixel = map.touchPixel(at: stylus.location(in: self), in: bounds.size, clamp: true) {
            send(pixel)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        guard let stylus, touches.contains(stylus) else { return }
        self.stylus = nil
        last = nil
        onTouch?(nil)
    }

    private func send(_ pixel: (x: Int, y: Int)) {
        if let last, last.x == pixel.x, last.y == pixel.y { return }
        last = pixel
        onTouch?(pixel)
    }

    /// The touch screen itself, not the whole picture, so VoiceOver and the UI tour find (and
    /// tap) the part that takes the stylus.
    override var accessibilityFrame: CGRect {
        get {
            guard let map, let p = map.layout.touchPlacement, map.drawable.width > 0, map.drawable.height > 0 else {
                return super.accessibilityFrame
            }
            let sx = bounds.width / map.drawable.width
            let sy = bounds.height / map.drawable.height
            let local = CGRect(x: p.rect.minX * sx, y: p.rect.minY * sy, width: p.rect.width * sx, height: p.rect.height * sy)
            return UIAccessibility.convertToScreenCoordinates(local, in: self)
        }
        set { super.accessibilityFrame = newValue }
    }

    /// VoiceOver's direct interaction or an XCUITest tap: touch the screen's centre briefly.
    override func accessibilityActivate() -> Bool {
        guard let p = map?.layout.touchPlacement else { return false }
        let center = (x: p.screen.width / 2, y: p.screen.height / 2)
        onTouch?(center)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.onTouch?(nil) }
        return true
    }
}
