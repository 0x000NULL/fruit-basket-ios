import CoreGraphics
import Foundation

/// What a touch-overlay control does.
enum OverlayControl: Hashable, Sendable {
    case dpad
    case button(InputMask)
    /// NES Turbo toggle under a face button (tap to flip).
    case turbo(InputMask)
    case pause
    /// GBA / SNES fast-forward toggle (landscape overlay; portrait has it in the top bar).
    case fastForward
    /// NES rewind, active while held.
    case rewind
    /// PSP: the nub, a virtual analog stick (`OverlayLayout.stickAxes`, UI-SPEC §20).
    case stick
}

extension OverlayControl {
    /// Stable id fragment for accessibility identifiers ("pause", "a", "turbo.b", "dpad").
    var identifier: String {
        switch self {
        case .dpad: "dpad"
        case .button(let bit): bit.identifier
        case .turbo(let bit): "turbo.\(bit.identifier)"
        case .pause: "pause"
        case .fastForward: "fastForward"
        case .rewind: "rewind"
        case .stick: "stick"
        }
    }

    var accessibilityName: String {
        switch self {
        case .dpad: "D-pad"
        case .button(.cUp): "C-Up"
        case .button(.cDown): "C-Down"
        case .button(.cLeft): "C-Left"
        case .button(.cRight): "C-Right"
        case .button(let bit): bit.identifier.capitalized
        case .turbo(let bit): "Turbo \(bit.identifier.uppercased())"
        case .pause: "Pause"
        case .fastForward: "Fast forward"
        case .rewind: "Rewind"
        case .stick: "Analog stick"
        }
    }
}

extension InputMask {
    /// Name of a single button bit.
    var identifier: String {
        switch self {
        case .a: "a"
        case .b: "b"
        case .select: "select"
        case .start: "start"
        case .right: "right"
        case .left: "left"
        case .up: "up"
        case .down: "down"
        case .r: "r"
        case .l: "l"
        case .x: "x"
        case .y: "y"
        case .l2: "l2"
        case .r2: "r2"
        case .l3: "l3"
        case .r3: "r3"
        case .analog: "analog"
        case .cUp: "cup"
        case .cDown: "cdown"
        case .cLeft: "cleft"
        case .cRight: "cright"
        default: "mask\(rawValue)"
        }
    }
}

enum OverlayShape: Sendable {
    case circle
    case rect
    case shoulderLeft
    case shoulderRight
    case cross
    /// A round stick base; its knob follows the finger.
    case stick
}

struct OverlayItem: Identifiable, Sendable {
    let control: OverlayControl
    /// Full-screen coordinates, points.
    let frame: CGRect
    let shape: OverlayShape
    let label: String

    var id: String { "\(control)-\(label)" }
}

/// One finger on the overlay. A touch that starts on the d-pad stays bound to it while it slides
/// (UI-SPEC 4.1: slide between directions without lifting), even past the d-pad's edge; one that
/// starts on the PSP nub stays bound to the nub the same way (UI-SPEC §20).
struct OverlayTouch: Sendable {
    var point: CGPoint
    var startedOnDpad: Bool
    var startedOnStick = false
}

/// Touch-control positions for a fruit and orientation (UI-SPEC 4.1/4.2), in full-screen points,
/// anchored to the safe area: portrait offsets are measured up from the safe-area bottom, and
/// landscape controls sit inside the symmetric inset (UI-SPEC 1.3). Pure, so tests can cover
/// placement and hit-testing.
struct OverlayLayout: Sendable {
    let items: [OverlayItem]
    /// Portrait: height above the safe-area bottom that the controls occupy; the game region
    /// ends there. Landscape: 0 (the controls overlay the margins).
    let reservedBottom: CGFloat

    /// Extra slop around buttons, so a thumb slightly off the drawing still counts.
    static let buttonSlop: CGFloat = 8
    /// Fraction of the d-pad radius with no direction.
    static let dpadDeadZone: CGFloat = 0.18

    var dpad: OverlayItem? { items.first { $0.control == .dpad } }
    /// The PSP nub, if this layout has one.
    var stick: OverlayItem? { items.first { $0.control == .stick } }

    /// Fraction of the nub's radius with no deflection (UI-SPEC §20: 10%).
    static let stickDeadZone: CGFloat = 0.10

    /// Landscape: the widest region centred on the screen that no control covers, inside
    /// `safeRect` (UI-SPEC 4.2: in Integer mode the controls never cover the picture). The half
    /// width is limited by the innermost control on each side.
    func clearRegion(in safeRect: CGRect, screenWidth: CGFloat) -> CGRect {
        let mid = screenWidth / 2
        let leftLimit = items.filter { $0.frame.midX < mid }.map(\.frame.maxX).max() ?? safeRect.minX
        let rightLimit = items.filter { $0.frame.midX >= mid }.map(\.frame.minX).min() ?? safeRect.maxX
        let half = max(0, min(mid - max(leftLimit, safeRect.minX), min(rightLimit, safeRect.maxX) - mid))
        return CGRect(x: mid - half, y: safeRect.minY, width: 2 * half, height: safeRect.height)
    }

    /// `sixButton`: Kiwi with the Avenue Pad 6 (III-VI shown), or Plum with a 6-button pad.
    /// `gameGear`: Cherry running a Game Gear (Start, not Pause). `neoAES`: Durian as an AES
    /// (Select, not Coin). Each is ignored for other fruits.
    static func make(fruit: Fruit, size: CGSize, safe: (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat),
                     sixButton: Bool = false, gameGear: Bool = false, neoAES: Bool = false) -> OverlayLayout {
        let landscape = size.width > size.height
        switch (fruit, landscape) {
        case (.strawberry, false): return gbaPortrait(size, safe)
        case (.strawberry, true): return gbaLandscape(size, safe)
        case (.olive, false): return gbPortrait(size, safe)
        case (.olive, true): return gbLandscape(size, safe)
        case (.crabapple, false): return nesPortrait(size, safe)
        case (.crabapple, true): return nesLandscape(size, safe)
        case (.mulberry, false): return snesPortrait(size, safe)
        case (.mulberry, true): return snesLandscape(size, safe)
        case (.pear, false): return pearPortrait(size, safe)
        case (.pear, true): return pearLandscape(size, safe)
        case (.fig, false): return figPortrait(size, safe)
        case (.fig, true): return figLandscape(size, safe)
        case (.coconut, false): return coconutPortrait(size, safe)
        case (.coconut, true): return coconutLandscape(size, safe)
        case (.kiwi, false): return kiwiPortrait(size, safe, sixButton: sixButton)
        case (.kiwi, true): return kiwiLandscape(size, safe, sixButton: sixButton)
        case (.cherry, false): return cherryPortrait(size, safe, gameGear: gameGear)
        case (.cherry, true): return cherryLandscape(size, safe, gameGear: gameGear)
        case (.durian, false): return durianPortrait(size, safe, aes: neoAES)
        case (.durian, true): return durianLandscape(size, safe, aes: neoAES)
        case (.plum, false): return plumPortrait(size, safe, sixButton: sixButton)
        case (.plum, true): return plumLandscape(size, safe, sixButton: sixButton)
        case (.kumquat, false): return pspPortrait(size, safe)
        case (.kumquat, true): return pspLandscape(size, safe)
        case (.starfruit, false): return n64Portrait(size, safe)
        case (.starfruit, true): return n64Landscape(size, safe)
        }
    }

    // MARK: Hit-testing

    /// The input bits for all current touches (d-pad and buttons; toggles and actions excluded).
    func mask(for touches: [OverlayTouch]) -> InputMask {
        var mask: InputMask = []
        for touch in touches where !touch.startedOnStick {
            if touch.startedOnDpad, let dpad {
                mask.formUnion(Self.directions(from: dpad.frame, to: touch.point))
            } else if case .button(let bit)? = control(at: touch.point) {
                mask.formUnion(bit)
            }
        }
        return mask
    }

    /// The nub's position for the touch bound to it (the first one), as `set_axes`' left X and Y;
    /// nil when no finger is on it (the app then sends the centre).
    func stickAxes(for touches: [OverlayTouch]) -> (x: Int16, y: Int16)? {
        guard let stick, let touch = touches.first(where: \.startedOnStick) else { return nil }
        return Self.stickAxes(from: stick.frame, to: touch.point)
    }

    /// A virtual stick: the finger's offset from the centre, clamped to the circle, as
    /// -32767...32767 per axis (Y positive down, as the screen's); the inner 10% is (0, 0).
    static func stickAxes(from frame: CGRect, to point: CGPoint) -> (x: Int16, y: Int16) {
        let radius = max(frame.width / 2, 1)
        var dx = (point.x - frame.midX) / radius
        var dy = (point.y - frame.midY) / radius
        let r = (dx * dx + dy * dy).squareRoot()
        guard r > stickDeadZone else { return (0, 0) }
        if r > 1 {
            dx /= r
            dy /= r
        }
        return (Int16((dx * 32767).rounded()), Int16((dy * 32767).rounded()))
    }

    /// The control under a point: buttons and toggles by their slop-grown frames (nearest centre
    /// wins on overlap), the d-pad and the nub by their frames.
    func control(at point: CGPoint) -> OverlayControl? {
        let hits = items.filter { item in
            let grow = item.control == .dpad || item.control == .stick ? Self.buttonSlop / 2 : Self.buttonSlop
            return item.frame.insetBy(dx: -grow, dy: -grow).contains(point)
        }
        return hits.min { distance($0.frame.center, point) < distance($1.frame.center, point) }?.control
    }

    /// Eight-way d-pad. Each cardinal covers 135 degrees, so the 45-degree wedges between two
    /// cardinals give the diagonal; a small centre dead zone gives nothing.
    static func directions(from dpad: CGRect, to point: CGPoint) -> InputMask {
        let dx = point.x - dpad.midX
        let dy = dpad.midY - point.y // y up
        let r = (dx * dx + dy * dy).squareRoot()
        guard r > dpad.width / 2 * dpadDeadZone else { return [] }
        let angle = atan2(dy, dx) * 180 / .pi // -180...180, 0 = right
        var mask: InputMask = []
        if abs(angle) < 67.5 { mask.insert(.right) }
        if abs(angle) > 112.5 { mask.insert(.left) }
        if angle > 22.5, angle < 157.5 { mask.insert(.up) }
        if angle < -22.5, angle > -157.5 { mask.insert(.down) }
        return mask
    }

    // MARK: Layouts (sizes from UI-SPEC 4.1/4.2; mockup offsets re-anchored to the safe area)

    private typealias Safe = (top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat)

    private static func gbaPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom // safe-area bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let face = CGRect(x: r - 170, y: sb - 170 - 170, width: 170, height: 170)
        let ssY = sb - 114 - 18
        return OverlayLayout(items: [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: sb - 380 - 44, width: 112, height: 44), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 112, y: sb - 380 - 44, width: 112, height: 44), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: sb - 178 - 156, width: 156, height: 156), shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: face.maxX - 76, y: face.minY, width: 76, height: 76), shape: .circle, label: "A"),
            OverlayItem(control: .button(.b), frame: CGRect(x: face.minX, y: face.maxY - 76, width: 76, height: 76), shape: .circle, label: "B"),
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 380 + 44 + 8)
    }

    /// Olive-Play: d-pad 156 at left 20, A/B 76 in a 170 box at right 20 (A upper-right),
    /// Select/Start below. No shoulders. Offsets re-anchored to the safe-area bottom.
    private static func gbPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let face = CGRect(x: r - 170, y: sb - 146 - 170, width: 170, height: 170)
        let ssY = sb - 114 - 18
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: sb - 154 - 156, width: 156, height: 156), shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: face.maxX - 76, y: face.minY, width: 76, height: 76), shape: .circle, label: "A"),
            OverlayItem(control: .button(.b), frame: CGRect(x: face.minX, y: face.maxY - 76, width: 76, height: 76), shape: .circle, label: "B"),
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 146 + 170 + 8)
    }

    /// Olive-Play-Land: d-pad 150, A/B 72 in a 168x160 box, inside the symmetric inset (the
    /// mock's 30 pt right edge ignored the cutout). Bottom row as on GBA: Pause + Select on the
    /// left, Start + FF on the right.
    private static func gbLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let face = CGRect(x: r - 168, y: 112, width: 168, height: 160)
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 112, width: 150, height: 150), shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: face.maxX - 72, y: face.minY, width: 72, height: 72), shape: .circle, label: "A"),
            OverlayItem(control: .button(.b), frame: CGRect(x: face.minX, y: face.maxY - 72, width: 72, height: 72), shape: .circle, label: "B"),
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 0)
    }

    private static func nesPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 22
        let r = s.width - safe.trailing - 22
        let dpad = CGRect(x: l, y: sb - 190 - 150, width: 150, height: 150)
        let faceY = dpad.midY - 36 - 14
        let a = CGRect(x: r - 72, y: faceY, width: 72, height: 72)
        let b = CGRect(x: a.minX - 16 - 72, y: faceY, width: 72, height: 72)
        let ssY = sb - 134 - 18
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .button(.b), frame: b, shape: .circle, label: "B"),
            OverlayItem(control: .button(.a), frame: a, shape: .circle, label: "A"),
            OverlayItem(control: .turbo(.b), frame: CGRect(x: b.minX, y: b.maxY + 8, width: 72, height: 28), shape: .rect, label: "Turbo"),
            OverlayItem(control: .turbo(.a), frame: CGRect(x: a.minX, y: a.maxY + 8, width: 72, height: 28), shape: .rect, label: "Turbo"),
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 190 + 150 + 12)
    }

    private static func gbaLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let face = CGRect(x: r - 124, y: 112, width: 124, height: 136)
        return OverlayLayout(items: [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 14, width: 104, height: 40), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 104, y: 14, width: 104, height: 40), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 120, width: 120, height: 120), shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: face.maxX - 62, y: face.minY, width: 62, height: 62), shape: .circle, label: "A"),
            OverlayItem(control: .button(.b), frame: CGRect(x: face.minX, y: face.maxY - 62, width: 62, height: 62), shape: .circle, label: "B"),
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 0)
    }

    /// Mulberry-Play: L/R 112x44 above the pads, d-pad 156 at left 20, the four faces (60 pt)
    /// in a 184 diamond at right 16 (X north, A east, B south, Y west), Select/Start centred
    /// below. Offsets measured up from the mock's safe-area bottom (810 of 844).
    private static func snesPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 16
        let r = s.width - safe.trailing - 16
        let face = CGRect(x: r - 184, y: sb - 302, width: 184, height: 184)
        let ssY = sb - 86
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: sb - 378, width: 112, height: 44), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 112, y: sb - 378, width: 112, height: 44), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: safe.leading + 20, y: sb - 288, width: 156, height: 156), shape: .cross, label: ""),
        ]
        items += diamond(face, button: 60)
        items += [
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 80, y: ssY, width: 80, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 80, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 378 + 8)
    }

    /// Mulberry-Play-Land: Pause + FF top left, L/R 136x44 below them, d-pad 140, the faces
    /// (52 pt) in a 168 diamond, Select/Start in the bottom corners. Inside the symmetric inset
    /// (the mock's 52 / 30-44 pt edges ignored the cutout).
    private static func snesLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let face = CGRect(x: r - 168, y: 130, width: 168, height: 168)
        var items: [OverlayItem] = [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 16, width: 44, height: 44), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: l + 44 + 8, y: 16, width: 44, height: 44), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 72, width: 136, height: 44), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 136, y: 72, width: 136, height: 44), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 140, width: 140, height: 140), shape: .cross, label: ""),
        ]
        items += diamond(face, button: 52)
        items += [
            OverlayItem(control: .button(.select), frame: CGRect(x: l, y: bottomRow, width: 76, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 76, y: bottomRow, width: 76, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Pear (DS) portrait: the two stacked screens need the height (4x is 512 pt on a 6.1"
    /// phone), so the controls fit in 200 pt above the safe-area bottom. Top row: L, Select,
    /// Start, R; below it the d-pad (132) at left 16 and the four faces (48 pt, DS order: X
    /// north, A east, B south, Y west) in a 148 diamond at right 12. Nothing covers the bottom
    /// screen, which takes the stylus. (A diamond needs its box at least 3x the button, so 48.)
    private static func pearPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 16
        let r = s.width - safe.trailing - 16
        let rowY = sb - 196
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: rowY, width: 88, height: 40), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 88, y: rowY, width: 88, height: 40), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 6 - 72, y: rowY + 2, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 6, y: rowY + 2, width: 72, height: 36), shape: .rect, label: "Start"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: sb - 148, width: 132, height: 132), shape: .cross, label: ""),
        ]
        items += diamond(CGRect(x: s.width - safe.trailing - 12 - 148, y: sb - 156, width: 148, height: 148), button: 48)
        return OverlayLayout(items: items, reservedBottom: 196 + 4)
    }

    /// Pear (DS) landscape: L/R on top, the d-pad (132) and the face diamond (148, 48 pt faces)
    /// at the sides, Pause + Select bottom left, Start bottom right, all inside the symmetric
    /// inset and at most 148 pt in from it, so the screens get the middle (Top large 3x on an
    /// iPhone 15). No fast-forward: a DS frame takes too long to run two per tick.
    private static func pearLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 14, width: 120, height: 40), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 120, y: 14, width: 120, height: 40), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 120, width: 132, height: 132), shape: .cross, label: ""),
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ]
        items += diamond(CGRect(x: r - 148, y: 108, width: 148, height: 148), button: 48)
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Fig (PS1) portrait (UI-SPEC §14): L2 over L1 and R2 over R1 above the pads, the d-pad
    /// (156) at left 20, the four faces (60 pt) in a 184 diamond at right 16 (Triangle north,
    /// Circle east, Cross south, Square west: the bits by position, CORE-ABI v1.3), and Select,
    /// Analog, Start centred below. Analog lights while the pad is in analog mode.
    private static func figPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 16
        let r = s.width - safe.trailing - 16
        let face = CGRect(x: r - 184, y: sb - 302, width: 184, height: 184)
        let ssY = sb - 86
        let mid = s.width / 2
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l2), frame: CGRect(x: l, y: sb - 426, width: 112, height: 40), shape: .shoulderLeft, label: "L2"),
            OverlayItem(control: .button(.r2), frame: CGRect(x: r - 112, y: sb - 426, width: 112, height: 40), shape: .shoulderRight, label: "R2"),
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: sb - 378, width: 112, height: 44), shape: .shoulderLeft, label: "L1"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 112, y: sb - 378, width: 112, height: 44), shape: .shoulderRight, label: "R1"),
            OverlayItem(control: .dpad, frame: CGRect(x: safe.leading + 20, y: sb - 288, width: 156, height: 156), shape: .cross, label: ""),
        ]
        items += diamond(face, button: 60, labels: psLabels)
        items += [
            OverlayItem(control: .button(.select), frame: CGRect(x: mid - 36 - 8 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.analog), frame: CGRect(x: mid - 36, y: ssY, width: 72, height: 36), shape: .rect, label: "Analog"),
            OverlayItem(control: .button(.start), frame: CGRect(x: mid + 36 + 8, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 426 + 8)
    }

    /// Fig (PS1) landscape: Pause + FF top left, L2 over L1 and R2 over R1 below the top, the
    /// d-pad (132) and the face diamond (148, 48 pt faces) at the sides, Select bottom left,
    /// Analog + Start bottom right, all at most 148 pt in from the symmetric inset so the 4:3
    /// picture gets the middle.
    private static func figLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        var items: [OverlayItem] = [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 14, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: l + 44 + 8, y: 14, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.l2), frame: CGRect(x: l, y: 58, width: 120, height: 40), shape: .shoulderLeft, label: "L2"),
            OverlayItem(control: .button(.r2), frame: CGRect(x: r - 120, y: 58, width: 120, height: 40), shape: .shoulderRight, label: "R2"),
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 104, width: 120, height: 40), shape: .shoulderLeft, label: "L1"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 120, y: 104, width: 120, height: 40), shape: .shoulderRight, label: "R1"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 156, width: 132, height: 132), shape: .cross, label: ""),
            OverlayItem(control: .button(.select), frame: CGRect(x: l, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.analog), frame: CGRect(x: r - 64 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Analog"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ]
        items += diamond(CGRect(x: r - 148, y: 152, width: 148, height: 148), button: 48, labels: psLabels)
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Coconut (2600) portrait (UI-SPEC §15): the CX40 joystick is a d-pad (156) at left 20 and
    /// one Fire button (96, bit A) level with it at right 20; the console's Select and Reset
    /// (bits Select and Start, GAME SELECT and GAME RESET) centred below. The difficulty and TV
    /// TYPE switches live in Pause. Offsets as Olive's.
    private static func coconutPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let dpad = CGRect(x: l, y: sb - 154 - 156, width: 156, height: 156)
        let ssY = sb - 114 - 18
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: r - 96, y: dpad.midY - 48, width: 96, height: 96), shape: .circle, label: "Fire"),
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Reset"),
        ], reservedBottom: 146 + 170 + 8)
    }

    /// Coconut (2600) landscape: the d-pad (150) and Fire (88) at the sides, Pause + Select
    /// bottom left, Reset + FF bottom right, inside the symmetric inset (Olive's pattern).
    private static func coconutLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let dpad = CGRect(x: l, y: 112, width: 150, height: 150)
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .button(.a), frame: CGRect(x: r - 88 - 31, y: dpad.midY - 44, width: 88, height: 88), shape: .circle, label: "Fire"),
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Reset"),
        ], reservedBottom: 0)
    }

    /// Kiwi (PC Engine) portrait (UI-SPEC §16): the d-pad (156) at left 20, II (bit B) and I
    /// (bit A) side by side at right 20 as on the 2-button pad, Select and Run (bit Start)
    /// centred below. With the Avenue Pad 6, III II I is the bottom row and IV V VI the top
    /// (III = X, IV = Y, V = L, VI = R), 56 pt each so the rows clear the d-pad.
    private static func kiwiPortrait(_ s: CGSize, _ safe: Safe, sixButton: Bool) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let dpad = CGRect(x: l, y: sb - 154 - 156, width: 156, height: 156)
        let ssY = sb - 114 - 18
        var items: [OverlayItem] = [OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: "")]
        if sixButton {
            items += avenueRows(right: r, bottomY: dpad.maxY - 56, button: 56, gap: 6)
        } else {
            let i = CGRect(x: r - 76, y: dpad.midY - 38, width: 76, height: 76)
            items += [
                OverlayItem(control: .button(.b), frame: CGRect(x: i.minX - 14 - 76, y: i.minY + 16, width: 76, height: 76), shape: .circle, label: "II"),
                OverlayItem(control: .button(.a), frame: i, shape: .circle, label: "I"),
            ]
        }
        items += [
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Run"),
        ]
        return OverlayLayout(items: items, reservedBottom: 146 + 170 + 8)
    }

    /// Kiwi (PC Engine) landscape: the d-pad (150) and the buttons at the sides (II and I 68 pt,
    /// or the Avenue Pad 6's two rows of 52 pt), Pause + Select bottom left, Run + FF bottom
    /// right, inside the symmetric inset.
    private static func kiwiLandscape(_ s: CGSize, _ safe: Safe, sixButton: Bool) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let dpad = CGRect(x: l, y: 112, width: 150, height: 150)
        var items: [OverlayItem] = [OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: "")]
        if sixButton {
            items += avenueRows(right: r, bottomY: dpad.maxY - 52, button: 52, gap: 6)
        } else {
            let one = CGRect(x: r - 68, y: dpad.midY - 44, width: 68, height: 68)
            items += [
                OverlayItem(control: .button(.b), frame: CGRect(x: one.minX - 12 - 68, y: one.minY + 20, width: 68, height: 68), shape: .circle, label: "II"),
                OverlayItem(control: .button(.a), frame: one, shape: .circle, label: "I"),
            ]
        }
        items += [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Run"),
        ]
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Cherry (Master System / Game Gear) portrait (UI-SPEC §17): the d-pad (156) at left 20, 1
    /// (bit B) and 2 (bit A) side by side at right 20 as on Kiwi's 2-button pad, and one key
    /// centred below on bit Start: the Master System's Pause button, or the Game Gear's Start.
    /// There's no Select.
    private static func cherryPortrait(_ s: CGSize, _ safe: Safe, gameGear: Bool) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let dpad = CGRect(x: l, y: sb - 154 - 156, width: 156, height: 156)
        let two = CGRect(x: r - 76, y: dpad.midY - 38, width: 76, height: 76)
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .button(.b), frame: CGRect(x: two.minX - 14 - 76, y: two.minY + 16, width: 76, height: 76), shape: .circle, label: "1"),
            OverlayItem(control: .button(.a), frame: two, shape: .circle, label: "2"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 - 36, y: sb - 114 - 18, width: 72, height: 36), shape: .rect,
                        label: gameGear ? "Start" : "Pause"),
        ], reservedBottom: 146 + 170 + 8)
    }

    /// Cherry landscape: the d-pad (150) and 1 and 2 (68 pt) at the sides; Pause (the app's)
    /// bottom left, the console key + FF bottom right, inside the symmetric inset.
    private static func cherryLandscape(_ s: CGSize, _ safe: Safe, gameGear: Bool) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let dpad = CGRect(x: l, y: 112, width: 150, height: 150)
        let two = CGRect(x: r - 68, y: dpad.midY - 44, width: 68, height: 68)
        return OverlayLayout(items: [
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .button(.b), frame: CGRect(x: two.minX - 12 - 68, y: two.minY + 20, width: 68, height: 68), shape: .circle, label: "1"),
            OverlayItem(control: .button(.a), frame: two, shape: .circle, label: "2"),
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect,
                        label: gameGear ? "Start" : "Pause"),
        ], reservedBottom: 0)
    }

    /// The Avenue Pad 6's buttons ending at `right`: III II I on the bottom row (top at
    /// `bottomY`), IV V VI above it.
    private static func avenueRows(right r: CGFloat, bottomY: CGFloat, button d: CGFloat, gap g: CGFloat) -> [OverlayItem] {
        func x(_ column: Int) -> CGFloat { r - CGFloat(3 - column) * d - CGFloat(2 - column) * g }
        let topY = bottomY - d - g
        return [
            OverlayItem(control: .button(.x), frame: CGRect(x: x(0), y: bottomY, width: d, height: d), shape: .circle, label: "III"),
            OverlayItem(control: .button(.b), frame: CGRect(x: x(1), y: bottomY, width: d, height: d), shape: .circle, label: "II"),
            OverlayItem(control: .button(.a), frame: CGRect(x: x(2), y: bottomY, width: d, height: d), shape: .circle, label: "I"),
            OverlayItem(control: .button(.y), frame: CGRect(x: x(0), y: topY, width: d, height: d), shape: .circle, label: "IV"),
            OverlayItem(control: .button(.l), frame: CGRect(x: x(1), y: topY, width: d, height: d), shape: .circle, label: "V"),
            OverlayItem(control: .button(.r), frame: CGRect(x: x(2), y: topY, width: d, height: d), shape: .circle, label: "VI"),
        ]
    }

    /// Durian (Neo Geo) portrait (UI-SPEC §18): Mulberry's d-pad and face diamond (184, 60 pt),
    /// labelled as the Neo Geo pad's arc by position (D north = bit X, B east = A, A south = B,
    /// C west = Y), and below, Coin (bit L) on an MVS or Select on an AES, then Start.
    private static func durianPortrait(_ s: CGSize, _ safe: Safe, aes: Bool) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let r = s.width - safe.trailing - 16
        let face = CGRect(x: r - 184, y: sb - 302, width: 184, height: 184)
        let ssY = sb - 86
        var items: [OverlayItem] = [
            OverlayItem(control: .dpad, frame: CGRect(x: safe.leading + 20, y: sb - 288, width: 156, height: 156), shape: .cross, label: ""),
        ]
        items += diamond(face, button: 60, labels: neoLabels)
        items += [
            aes ? OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 80, y: ssY, width: 80, height: 36), shape: .rect, label: "Select")
                : OverlayItem(control: .button(.l), frame: CGRect(x: s.width / 2 - 12 - 80, y: ssY, width: 80, height: 36), shape: .rect, label: "Coin"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 80, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 302 + 8)
    }

    /// Durian landscape: Pause + FF top left, the d-pad (140) and the diamond (148, 48 pt) at the
    /// sides, Coin or Select bottom left, Start bottom right, inside the symmetric inset.
    private static func durianLandscape(_ s: CGSize, _ safe: Safe, aes: Bool) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        var items: [OverlayItem] = [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 16, width: 44, height: 44), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: l + 44 + 8, y: 16, width: 44, height: 44), shape: .rect, label: "FF"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 120, width: 140, height: 140), shape: .cross, label: ""),
        ]
        items += diamond(CGRect(x: r - 148, y: 112, width: 148, height: 148), button: 48, labels: neoLabels)
        items += [
            aes ? OverlayItem(control: .button(.select), frame: CGRect(x: l, y: bottomRow, width: 76, height: 36), shape: .rect, label: "Select")
                : OverlayItem(control: .button(.l), frame: CGRect(x: l, y: bottomRow, width: 76, height: 36), shape: .rect, label: "Coin"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 76, y: bottomRow, width: 76, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Plum (Genesis) portrait (UI-SPEC §19): the d-pad (156) at left 20; the pad's bottom row A
    /// B C (bits Y, B, A: west, south, east) at right 20, 56 pt with 6 pt gaps, and with a
    /// 6-button pad X Y Z above it (bits L, X, R). Start centred below, and Mode (bit Select)
    /// beside it on a 6-button pad. Offsets as Olive's.
    private static func plumPortrait(_ s: CGSize, _ safe: Safe, sixButton: Bool) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 20
        let r = s.width - safe.trailing - 20
        let dpad = CGRect(x: l, y: sb - 154 - 156, width: 156, height: 156)
        let ssY = sb - 114 - 18
        var items: [OverlayItem] = [OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: "")]
        items += genesisRows(right: r, bottomY: sixButton ? dpad.maxY - 56 : dpad.midY - 28, button: 56, gap: 6, sixButton: sixButton)
        if sixButton {
            items += [
                OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Mode"),
                OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
            ]
        } else {
            items.append(OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 - 36, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"))
        }
        return OverlayLayout(items: items, reservedBottom: 146 + 170 + 8)
    }

    /// Plum landscape: the d-pad (150) and the rows (52 pt) at the sides, Pause (+ Mode) bottom
    /// left, Start + FF bottom right, inside the symmetric inset.
    private static func plumLandscape(_ s: CGSize, _ safe: Safe, sixButton: Bool) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let dpad = CGRect(x: l, y: 112, width: 150, height: 150)
        var items: [OverlayItem] = [OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: "")]
        items += genesisRows(right: r, bottomY: sixButton ? dpad.maxY - 52 : dpad.midY - 26, button: 52, gap: 6, sixButton: sixButton)
        items += [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: bottomRow, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: r - 44, y: bottomRow, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 44 - 8 - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ]
        if sixButton {
            items.append(OverlayItem(control: .button(.select), frame: CGRect(x: l + 44 + 8, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Mode"))
        }
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Kumquat (PSP) portrait (UI-SPEC §20): L and R at the top corners, the d-pad (140) at left
    /// 20 with the nub (104) centred under it, the four faces (56 pt) in a 168 diamond at right 16
    /// level with the d-pad (Triangle north = bit X, Circle east = A, Cross south = B, Square west
    /// = Y), and Select and Start centred along the bottom.
    private static func pspPortrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 16
        let r = s.width - safe.trailing - 16
        let dpad = CGRect(x: safe.leading + 20, y: sb - 380, width: 140, height: 140)
        let ssY = sb - 52
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: sb - 440, width: 112, height: 44), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 112, y: sb - 440, width: 112, height: 44), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .stick, frame: CGRect(x: dpad.midX - 52, y: sb - 224, width: 104, height: 104), shape: .stick, label: ""),
        ]
        items += diamond(CGRect(x: r - 168, y: sb - 380, width: 168, height: 168), button: 56, labels: psLabels)
        items += [
            OverlayItem(control: .button(.select), frame: CGRect(x: s.width / 2 - 12 - 72, y: ssY, width: 72, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 + 12, y: ssY, width: 72, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 440 + 8)
    }

    /// Kumquat (PSP) landscape: Pause + FF top left, L and R below the top edge, the d-pad (120)
    /// with the nub (88) under it, the diamond (120, 40 pt faces), Select + Start bottom right.
    /// Everything is at most 120 pt in from the symmetric inset, so the 3x picture (480 pt wide)
    /// fits between the controls on an iPhone 15.
    private static func pspLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let dpad = CGRect(x: l, y: 104, width: 120, height: 120)
        var items: [OverlayItem] = [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 14, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: l + 44 + 8, y: 14, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 58, width: 120, height: 40), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 120, y: 58, width: 120, height: 40), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .stick, frame: CGRect(x: dpad.midX - 44, y: dpad.maxY + 12, width: 88, height: 88), shape: .stick, label: ""),
            OverlayItem(control: .button(.select), frame: CGRect(x: r - 56 - 8 - 56, y: bottomRow, width: 56, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 56, y: bottomRow, width: 56, height: 36), shape: .rect, label: "Start"),
        ]
        items += diamond(CGRect(x: r - 120, y: 104, width: 120, height: 120), button: 40, labels: psLabels)
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// Starfruit (N64) portrait (UI-SPEC §21), from the top 440 pt above the safe-area bottom:
    /// L and R (88x44) at the top corners with Z (88x44, a shoulder like L) under L; the d-pad (120) at left 20 with
    /// the stick (128) centred under it; the C buttons as a 132 diamond (44 pt keys) at right 16
    /// level with the d-pad, B (52) up and left of A (64) under it; Start centred along the bottom.
    /// A = bit B, B = bit Y, Z = bit L2, the C buttons bits 17-20 (CORE-ABI v1.5).
    private static func n64Portrait(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let sb = s.height - safe.bottom
        let l = safe.leading + 16
        let r = s.width - safe.trailing - 16
        let dpad = CGRect(x: safe.leading + 20, y: sb - 336, width: 120, height: 120)
        let a = CGRect(x: r - 64, y: sb - 176, width: 64, height: 64)
        var items: [OverlayItem] = [
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: sb - 440, width: 88, height: 44), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 88, y: sb - 440, width: 88, height: 44), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .button(.l2), frame: CGRect(x: l, y: sb - 390, width: 88, height: 44), shape: .shoulderLeft, label: "Z"),
            OverlayItem(control: .dpad, frame: dpad, shape: .cross, label: ""),
            OverlayItem(control: .stick, frame: CGRect(x: dpad.midX - 64, y: dpad.maxY + 12, width: 128, height: 128), shape: .stick, label: ""),
        ]
        items += cDiamond(CGRect(x: r - 132, y: sb - 336, width: 132, height: 132), button: 44)
        items += [
            OverlayItem(control: .button(.y), frame: CGRect(x: a.minX - 12 - 52, y: a.minY - 14, width: 52, height: 52), shape: .circle, label: "B"),
            OverlayItem(control: .button(.b), frame: a, shape: .circle, label: "A"),
            OverlayItem(control: .button(.start), frame: CGRect(x: s.width / 2 - 36, y: sb - 52, width: 72, height: 36), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 440 + 8)
    }

    /// Starfruit (N64) landscape: Pause + FF top left, L and Z (72x36) side by side below the
    /// top edge, R on the right; the d-pad (100) with the stick (108) under it; the C diamond
    /// (112, 36 pt keys) with B (44) and A (56) under it; Start bottom right. Everything is at
    /// most 150 pt in from the symmetric inset, so the 4:3 picture gets the middle.
    private static func n64Landscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let stick = CGRect(x: l, y: 216, width: 108, height: 108)
        let a = CGRect(x: r - 56, y: 232, width: 56, height: 56)
        var items: [OverlayItem] = [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 14, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .fastForward, frame: CGRect(x: l + 44 + 8, y: 14, width: 44, height: 36), shape: .rect, label: "FF"),
            OverlayItem(control: .button(.l), frame: CGRect(x: l, y: 58, width: 72, height: 36), shape: .shoulderLeft, label: "L"),
            OverlayItem(control: .button(.l2), frame: CGRect(x: l + 72 + 6, y: 58, width: 72, height: 36), shape: .shoulderLeft, label: "Z"),
            OverlayItem(control: .button(.r), frame: CGRect(x: r - 72, y: 58, width: 72, height: 36), shape: .shoulderRight, label: "R"),
            OverlayItem(control: .dpad, frame: CGRect(x: stick.midX - 50, y: 104, width: 100, height: 100), shape: .cross, label: ""),
            OverlayItem(control: .stick, frame: stick, shape: .stick, label: ""),
        ]
        items += cDiamond(CGRect(x: r - 112, y: 104, width: 112, height: 112), button: 36)
        items += [
            OverlayItem(control: .button(.y), frame: CGRect(x: a.minX - 12 - 44, y: a.minY - 10, width: 44, height: 44), shape: .circle, label: "B"),
            OverlayItem(control: .button(.b), frame: a, shape: .circle, label: "A"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 64, y: bottomRow + 4, width: 64, height: 32), shape: .rect, label: "Start"),
        ]
        return OverlayLayout(items: items, reservedBottom: 0)
    }

    /// The N64's four C buttons in a diamond filling `box`, each marked with its arrow.
    private static func cDiamond(_ box: CGRect, button d: CGFloat) -> [OverlayItem] {
        let midX = box.midX - d / 2
        let midY = box.midY - d / 2
        return [
            OverlayItem(control: .button(.cUp), frame: CGRect(x: midX, y: box.minY, width: d, height: d), shape: .circle, label: "▲"),
            OverlayItem(control: .button(.cRight), frame: CGRect(x: box.maxX - d, y: midY, width: d, height: d), shape: .circle, label: "▶"),
            OverlayItem(control: .button(.cDown), frame: CGRect(x: midX, y: box.maxY - d, width: d, height: d), shape: .circle, label: "▼"),
            OverlayItem(control: .button(.cLeft), frame: CGRect(x: box.minX, y: midY, width: d, height: d), shape: .circle, label: "◀"),
        ]
    }

    /// The Genesis pad's buttons ending at `right`: A B C on the bottom row (top at `bottomY`),
    /// and with a 6-button pad X Y Z above it.
    private static func genesisRows(right r: CGFloat, bottomY: CGFloat, button d: CGFloat, gap g: CGFloat, sixButton: Bool) -> [OverlayItem] {
        func x(_ column: Int) -> CGFloat { r - CGFloat(3 - column) * d - CGFloat(2 - column) * g }
        var items = [
            OverlayItem(control: .button(.y), frame: CGRect(x: x(0), y: bottomY, width: d, height: d), shape: .circle, label: "A"),
            OverlayItem(control: .button(.b), frame: CGRect(x: x(1), y: bottomY, width: d, height: d), shape: .circle, label: "B"),
            OverlayItem(control: .button(.a), frame: CGRect(x: x(2), y: bottomY, width: d, height: d), shape: .circle, label: "C"),
        ]
        if sixButton {
            let topY = bottomY - d - g
            items += [
                OverlayItem(control: .button(.l), frame: CGRect(x: x(0), y: topY, width: d, height: d), shape: .circle, label: "X"),
                OverlayItem(control: .button(.x), frame: CGRect(x: x(1), y: topY, width: d, height: d), shape: .circle, label: "Y"),
                OverlayItem(control: .button(.r), frame: CGRect(x: x(2), y: topY, width: d, height: d), shape: .circle, label: "Z"),
            ]
        }
        return items
    }

    /// Neo Geo face labels in diamond order (north, east, south, west): the pad's arc by position.
    private static let neoLabels = (north: "D", east: "B", south: "A", west: "C")

    /// PS1 face symbols in diamond order (north, east, south, west).
    private static let psLabels = (north: "\u{25B3}", east: "\u{25CB}", south: "\u{2715}", west: "\u{25A1}")

    /// SNES (and DS) face buttons in a diamond filling `box`: X north, A east, B south, Y west.
    /// PS1 shows its symbols on the same bits.
    private static func diamond(_ box: CGRect, button d: CGFloat,
                                labels: (north: String, east: String, south: String, west: String) = ("X", "A", "B", "Y")) -> [OverlayItem] {
        let midX = box.midX - d / 2
        let midY = box.midY - d / 2
        return [
            OverlayItem(control: .button(.x), frame: CGRect(x: midX, y: box.minY, width: d, height: d), shape: .circle, label: labels.north),
            OverlayItem(control: .button(.a), frame: CGRect(x: box.maxX - d, y: midY, width: d, height: d), shape: .circle, label: labels.east),
            OverlayItem(control: .button(.b), frame: CGRect(x: midX, y: box.maxY - d, width: d, height: d), shape: .circle, label: labels.south),
            OverlayItem(control: .button(.y), frame: CGRect(x: box.minX, y: midY, width: d, height: d), shape: .circle, label: labels.west),
        ]
    }

    private static func nesLandscape(_ s: CGSize, _ safe: Safe) -> OverlayLayout {
        let i = SymmetricInsets.horizontal(leading: safe.leading, trailing: safe.trailing, minimum: 12)
        let l = i
        let r = s.width - i
        let bottomRow = s.height - max(safe.bottom, 8) - 36 - 6
        let a = CGRect(x: r - 72, y: 140, width: 72, height: 72)
        let b = CGRect(x: a.minX - 12 - 72, y: 160, width: 72, height: 72)
        return OverlayLayout(items: [
            OverlayItem(control: .pause, frame: CGRect(x: l, y: 14, width: 44, height: 36), shape: .rect, label: "Pause"),
            OverlayItem(control: .rewind, frame: CGRect(x: l + 44 + 8, y: 14, width: 72, height: 36), shape: .rect, label: "Rewind"),
            OverlayItem(control: .dpad, frame: CGRect(x: l, y: 112, width: 150, height: 150), shape: .cross, label: ""),
            OverlayItem(control: .button(.b), frame: b, shape: .circle, label: "B"),
            OverlayItem(control: .button(.a), frame: a, shape: .circle, label: "A"),
            OverlayItem(control: .turbo(.b), frame: CGRect(x: b.minX, y: b.maxY + 6, width: 72, height: 28), shape: .rect, label: "Turbo"),
            OverlayItem(control: .turbo(.a), frame: CGRect(x: a.minX, y: a.maxY + 6, width: 72, height: 28), shape: .rect, label: "Turbo"),
            OverlayItem(control: .button(.select), frame: CGRect(x: l, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Select"),
            OverlayItem(control: .button(.start), frame: CGRect(x: r - 64, y: bottomRow, width: 64, height: 36), shape: .rect, label: "Start"),
        ], reservedBottom: 0)
    }
}

private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
    ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
