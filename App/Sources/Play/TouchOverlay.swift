import SwiftUI
import UIKit

/// The touch controls: a UIKit view tracks every finger (SwiftUI gestures can't follow several
/// independent touches), and a SwiftUI layer draws the controls from the same `OverlayLayout`.
struct TouchOverlay: View {
    let layout: OverlayLayout
    let pressed: InputMask
    let turbo: InputMask
    let fastForward: Bool
    let rewinding: Bool
    /// Fig: the pad is in analog mode, so the Analog key stays lit.
    var analogLit = false
    /// Kumquat: where the nub is (left X, left Y, -32767...32767), for drawing its knob.
    var stick: (x: Int16, y: Int16) = (0, 0)
    var opacity: Double = 1
    var haptics = true
    let onInput: (InputMask) -> Void
    let onAction: (OverlayControl, _ began: Bool) -> Void
    /// Kumquat: the nub moved (left X, left Y; the centre when let go).
    var onStick: ((Int16, Int16) -> Void)?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.items) { item in
                OverlayControlView(item: item, active: isActive(item), stick: stick)
                    .frame(width: item.frame.width, height: item.frame.height)
                    .position(x: item.frame.midX, y: item.frame.midY)
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
        // The drawing is decoration; the capture view below exposes the controls.
        .accessibilityHidden(true)
        .overlay {
            TouchCaptureView(layout: layout, haptics: haptics, onInput: onInput, onAction: onAction, onStick: onStick)
        }
    }

    private func isActive(_ item: OverlayItem) -> Bool {
        switch item.control {
        case .dpad: !pressed.isDisjoint(with: [.up, .down, .left, .right])
        case .button(let bit): pressed.contains(bit) || (bit == .analog && analogLit)
        case .turbo(let bit): turbo.contains(bit)
        case .fastForward: fastForward
        case .rewind: rewinding
        case .pause: false
        case .stick: stick.x != 0 || stick.y != 0
        }
    }
}

/// Draws one control: a square (or shoulder) key, a round face button, or the d-pad cross, in
/// shelf ink on the dark Play ground.
private struct OverlayControlView: View {
    let item: OverlayItem
    let active: Bool
    var stick: (x: Int16, y: Int16) = (0, 0)

    var body: some View {
        let fill = active ? Ink.shelfInk.opacity(0.45) : Ink.shelfInk.opacity(0.10)
        switch item.shape {
        case .circle:
            Circle().fill(fill)
                .overlay(Circle().strokeBorder(Ink.shelfInk, lineWidth: Border.strong))
                .overlay(label(TypeScale.nameM))
        case .rect:
            Rectangle().fill(fill)
                .overlay(Rectangle().strokeBorder(Ink.shelfInk, lineWidth: Border.control))
                .overlay(label(item.label == "Turbo" ? TypeScale.turbo : TypeScale.buttonS))
        case .shoulderLeft, .shoulderRight:
            let shape = ShoulderShape(leftSide: item.shape == .shoulderLeft)
            shape.fill(fill)
                .overlay(shape.stroke(Ink.shelfInk, lineWidth: Border.strong))
                .overlay(label(TypeScale.nameS))
        case .cross:
            CrossShape().fill(fill)
                .overlay(CrossShape().stroke(Ink.shelfInk, lineWidth: Border.strong))
        case .stick:
            // The base, and a knob (40% of it) that follows the finger to the rim.
            let knob = item.frame.width * 0.4
            let travel = (item.frame.width - knob) / 2
            Circle().fill(Ink.shelfInk.opacity(0.10))
                .overlay(Circle().strokeBorder(Ink.shelfInk, lineWidth: Border.strong))
                .overlay(
                    Circle().fill(fill)
                        .overlay(Circle().strokeBorder(Ink.shelfInk, lineWidth: Border.strong))
                        .frame(width: knob, height: knob)
                        .offset(x: CGFloat(stick.x) / 32767 * travel, y: CGFloat(stick.y) / 32767 * travel)
                )
        }
    }

    private func label(_ token: TypeToken) -> some View {
        Group {
            if let symbol = Self.arrowSymbols[item.label] {
                // The N64's C keys. As text, U+25C0 and U+25B6 fall back to blue colour emoji
                // on iOS (the 0.10.0 tour, 98b/98d); a symbol is always shelf ink.
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: item.frame.width * 0.34, height: item.frame.width * 0.34)
                    .foregroundStyle(Ink.shelfInk)
            } else {
                Text(item.label).typeStyle(token).foregroundStyle(Ink.shelfInk)
            }
        }
    }

    /// Arrow labels drawn as SF Symbols, never as text.
    private static let arrowSymbols = [
        "▲": "arrowtriangle.up.fill",
        "▼": "arrowtriangle.down.fill",
        "◀": "arrowtriangle.left.fill",
        "▶": "arrowtriangle.right.fill",
    ]
}

/// D-pad cross; arms are 31% of the size (48 of 156 in the mockup).
struct CrossShape: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = rect.width * 48 / 156
        let x0 = rect.midX - arm / 2
        let y0 = rect.midY - arm / 2
        var p = Path()
        p.addRect(CGRect(x: x0, y: rect.minY, width: arm, height: rect.height))
        p.addRect(CGRect(x: rect.minX, y: y0, width: rect.width, height: arm))
        return p.normalized()
    }
}

/// L/R shoulder: radius 4 on the inner corners, 18 on the outer top corner (UI-SPEC 1.1).
struct ShoulderShape: Shape {
    let leftSide: Bool

    func path(in rect: CGRect) -> Path {
        let outer: CGFloat = 18
        let inner: CGFloat = 4
        return Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(
            topLeading: leftSide ? outer : inner,
            bottomLeading: inner,
            bottomTrailing: inner,
            topTrailing: leftSide ? inner : outer
        ))
    }
}

// MARK: - Multi-touch capture

private struct TouchCaptureView: UIViewRepresentable {
    let layout: OverlayLayout
    let haptics: Bool
    let onInput: (InputMask) -> Void
    let onAction: (OverlayControl, Bool) -> Void
    let onStick: ((Int16, Int16) -> Void)?

    func makeUIView(context: Context) -> TouchCaptureUIView {
        let view = TouchCaptureUIView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: TouchCaptureUIView, context: Context) {
        view.layout = layout
        view.hapticsEnabled = haptics
        view.onInput = onInput
        view.onAction = onAction
        view.onStick = onStick
    }
}

/// Tracks each finger. Buttons and the d-pad feed the input mask on every change; pause, FF and
/// turbo fire on touch-down; rewind is active while held. The view's coordinates must be the
/// full-screen space the layout uses (the overlay ignores the safe area).
final class TouchCaptureUIView: UIView {
    var layout: OverlayLayout? {
        didSet { rebuildAccessibility() }
    }
    var hapticsEnabled = true
    var onInput: ((InputMask) -> Void)?
    var onAction: ((OverlayControl, Bool) -> Void)?
    /// The nub's left X and Y on every change; (0, 0) when the finger lifts.
    var onStick: ((Int16, Int16) -> Void)?

    private struct Tracked {
        var startedOnDpad: Bool
        var startedOnStick = false
        var action: OverlayControl?
    }

    private var tracked: [ObjectIdentifier: Tracked] = [:]
    private var lastMask: InputMask = []
    private var lastStick: (x: Int16, y: Int16) = (0, 0)
    private let haptics = UIImpactFeedbackGenerator(style: .light)

    /// One accessibility element per control, with stable identifiers ("overlay.pause",
    /// "overlay.a", "overlay.turbo.a", ...) for VoiceOver and the UI-test screenshot tour.
    /// Activating an element taps its centre, which goes through the normal touch handling.
    private func rebuildAccessibility() {
        isAccessibilityElement = false
        accessibilityElements = layout?.items.map { item in
            let element = UIAccessibilityElement(accessibilityContainer: self)
            element.accessibilityIdentifier = "overlay.\(item.control.identifier)"
            // A key's printed name when it has one (the N64's A is mask bit B, its Z bit L2);
            // symbols and blank labels fall back to the control's name.
            var printed = !item.label.isEmpty && item.label.allSatisfy { $0.isLetter || $0.isNumber || $0 == " " }
            if case .button = item.control {} else { printed = false } // "Turbo" alone says less than "Turbo A"
            element.accessibilityLabel = printed ? item.label : item.control.accessibilityName
            element.accessibilityTraits = .button
            element.accessibilityFrameInContainerSpace = item.frame
            return element
        }
    }

    /// Only touches that land on a control are ours; the rest (e.g. tapping the picture) fall
    /// through to the views behind.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        layout?.control(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let layout else { return }
        for touch in touches {
            let control = layout.control(at: touch.location(in: self))
            var entry = Tracked(startedOnDpad: control == .dpad, startedOnStick: control == .stick, action: nil)
            switch control {
            case .pause?, .fastForward?, .rewind?, .turbo?:
                entry.action = control
                onAction?(control!, true)
                if hapticsEnabled { haptics.impactOccurred() }
            default:
                break
            }
            tracked[ObjectIdentifier(touch)] = entry
        }
        publish(event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        publish(event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, event)
    }

    private func finish(_ touches: Set<UITouch>, _ event: UIEvent?) {
        for touch in touches {
            if let action = tracked[ObjectIdentifier(touch)]?.action {
                onAction?(action, false)
            }
            tracked[ObjectIdentifier(touch)] = nil
        }
        publish(event, ending: touches)
    }

    /// Recomputes the mask from every finger still down.
    private func publish(_ event: UIEvent?, ending: Set<UITouch> = []) {
        guard let layout else { return }
        let live = (event?.allTouches ?? []).subtracting(ending).compactMap { touch -> OverlayTouch? in
            guard let entry = tracked[ObjectIdentifier(touch)], entry.action == nil else { return nil }
            return OverlayTouch(point: touch.location(in: self), startedOnDpad: entry.startedOnDpad,
                                startedOnStick: entry.startedOnStick)
        }
        let stick = layout.stickAxes(for: live) ?? (0, 0)
        if stick != lastStick {
            lastStick = stick
            onStick?(stick.x, stick.y)
        }
        let mask = layout.mask(for: live)
        if mask != lastMask {
            if hapticsEnabled, !mask.subtracting(lastMask).isEmpty { haptics.impactOccurred() }
            lastMask = mask
            onInput?(mask)
        }
    }
}
