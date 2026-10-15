import GameController
import Observation

/// A plain snapshot of an extended gamepad, so the mapping can be tested without hardware.
struct PadSnapshot: Equatable, Sendable {
    var dpadX: Float = 0
    var dpadY: Float = 0
    var stickX: Float = 0
    var stickY: Float = 0
    /// Face buttons by position: south = `buttonA` on Xbox/PlayStation-layout pads, east = `buttonB`.
    var south = false
    var east = false
    /// North = `buttonY` and west = `buttonX` on Xbox-layout pads.
    var north = false
    var west = false
    var leftShoulder = false
    var rightShoulder = false
    var options = false
    var leftStickClick = false
    /// PS1 only: the right stick, the triggers (L2/R2) and the right-stick click (R3).
    var rightStickX: Float = 0
    var rightStickY: Float = 0
    var leftTrigger = false
    var rightTrigger = false
    var rightStickClick = false
    /// PS1 only: Menu (≡) as a button, and whether the pad has a Home button to pause with.
    var menu = false
    var hasHome = false

    init() {}

    init(_ pad: GCExtendedGamepad) {
        dpadX = pad.dpad.xAxis.value
        dpadY = pad.dpad.yAxis.value
        stickX = pad.leftThumbstick.xAxis.value
        stickY = pad.leftThumbstick.yAxis.value
        south = pad.buttonA.isPressed
        east = pad.buttonB.isPressed
        north = pad.buttonY.isPressed
        west = pad.buttonX.isPressed
        leftShoulder = pad.leftShoulder.isPressed
        rightShoulder = pad.rightShoulder.isPressed
        options = pad.buttonOptions?.isPressed ?? false
        leftStickClick = pad.leftThumbstickButton?.isPressed ?? false
        rightStickX = pad.rightThumbstick.xAxis.value
        rightStickY = pad.rightThumbstick.yAxis.value
        leftTrigger = pad.leftTrigger.isPressed
        rightTrigger = pad.rightTrigger.isPressed
        rightStickClick = pad.rightThumbstickButton?.isPressed ?? false
        menu = pad.buttonMenu.isPressed
        hasHome = pad.buttonHome != nil
    }
}

/// UI-SPEC 4.6 default mapping, Nintendo layout by position:
/// d-pad and left stick → d-pad; east → A, south → B, north → X, west → Y (X/Y reach SNES
/// only; the v1.0 cores ignore those bits); shoulders → L/R; Options → Start; left-stick click
/// (L3) → Select. Menu is Pause and is handled separately.
///
/// PS1 (`ps1`, UI-SPEC §14): the sticks are sticks (`axes`), not a d-pad; the triggers are
/// L2/R2 and the stick clicks L3/R3. On a pad with a Home button, Options (Share/View/−) is
/// Select, Menu is Start and Home is Pause; without one, Options stays Start, Menu stays Pause
/// and Select is on screen only.
///
/// PSP (`psp`, UI-SPEC §20): the left stick is the nub (`axes`), not the d-pad; the shoulders and
/// the triggers are L/R; the stick clicks do nothing; Select and Start follow the PS1 Home rule.
///
/// N64 (`n64`, UI-SPEC §21): the left stick is the stick and the right stick the C buttons
/// (`axes`, the core reads RX/RY past half deflection); south = A (bit B), west = B (bit Y),
/// north = C-Left, east = C-Down; the shoulders L/R and both triggers Z (bit L2). Start follows
/// the Home rule without Select: Menu with Home, else Options.
enum ControllerMapping {
    static let stickThreshold: Float = 0.5

    static func mask(_ p: PadSnapshot, ps1: Bool = false, psp: Bool = false, n64: Bool = false) -> InputMask {
        var m: InputMask = []
        let sticks = ps1 || psp || n64
        let stickX = sticks ? 0 : p.stickX
        let stickY = sticks ? 0 : p.stickY
        if p.dpadX > 0.5 || stickX > stickThreshold { m.insert(.right) }
        if p.dpadX < -0.5 || stickX < -stickThreshold { m.insert(.left) }
        if p.dpadY > 0.5 || stickY > stickThreshold { m.insert(.up) }
        if p.dpadY < -0.5 || stickY < -stickThreshold { m.insert(.down) }
        if p.east { m.insert(n64 ? .cDown : .a) }
        if p.south { m.insert(.b) }
        if p.north { m.insert(n64 ? .cLeft : .x) }
        if p.west { m.insert(.y) }
        if p.leftShoulder { m.insert(.l) }
        if p.rightShoulder { m.insert(.r) }
        if sticks, p.hasHome {
            if p.options, !n64 { m.insert(.select) }
            if p.menu { m.insert(.start) }
        } else if p.options {
            m.insert(.start)
        }
        if n64 {
            if p.leftTrigger || p.rightTrigger { m.insert(.l2) }
        } else if psp {
            if p.leftTrigger { m.insert(.l) }
            if p.rightTrigger { m.insert(.r) }
        } else if ps1 {
            if p.leftTrigger { m.insert(.l2) }
            if p.rightTrigger { m.insert(.r2) }
            if p.leftStickClick { m.insert(.l3) }
            if p.rightStickClick { m.insert(.r3) }
        } else if p.leftStickClick {
            m.insert(.select)
        }
        return m
    }

    /// PS1 sticks for `set_axes`: left X, left Y, right X, right Y in -32768...32767, Y positive
    /// down (GameController's Y is positive up).
    static func axes(_ p: PadSnapshot) -> [Int16] {
        func axis(_ v: Float) -> Int16 { Int16((max(-1, min(1, v)) * 32767).rounded()) }
        return [axis(p.stickX), axis(-p.stickY), axis(p.rightStickX), axis(-p.rightStickY)]
    }
}

/// What counts as "a controller is connected" (UI-SPEC 4.6: a connected *controller* hides the
/// touch controls). Only a real gamepad with the extended profile counts. Keyboards and mice
/// never do: the Simulator passes the Mac keyboard through as a GCController, and an iPad's
/// Magic Keyboard or a Bluetooth keyboard must not hide the overlay either.
enum ConnectionPolicy {
    static func counts(hasExtendedGamepad: Bool, productCategory: String, vendorName: String?) -> Bool {
        guard hasExtendedGamepad else { return false }
        let category = productCategory.lowercased()
        let name = (vendorName ?? "").lowercased()
        let excluded = ["keyboard", "mouse", "keyboard & mouse"]
        if excluded.contains(where: { category.contains($0) }) { return false }
        if name.contains("keyboard") || name.contains("mouse") { return false }
        return true
    }

    static func counts(_ controller: GCController) -> Bool {
        counts(hasExtendedGamepad: controller.extendedGamepad != nil,
               productCategory: controller.productCategory,
               vendorName: controller.vendorName)
    }
}

/// Watches for game controllers (UI-SPEC 4.6). The first extended gamepad drives port 1;
/// its Menu button asks for Pause.
@Observable
final class ControllerInput {
    private(set) var connectedName: String?
    /// Bumped on every input from the controller (so the overlay can hide again after a tap).
    private(set) var activity = 0

    @ObservationIgnored var onMask: ((InputMask) -> Void)?
    @ObservationIgnored var onMenu: (() -> Void)?
    /// PS1: map for a DualShock and report the sticks through `onAxes`.
    @ObservationIgnored var ps1 = false
    /// PSP: the left stick is the nub (`onAxes`), the triggers are L/R (UI-SPEC §20).
    @ObservationIgnored var psp = false
    /// N64: the left stick is the stick, the right stick the C buttons (`onAxes`); the triggers
    /// are Z (UI-SPEC §21).
    @ObservationIgnored var n64 = false
    @ObservationIgnored var onAxes: (([Int16]) -> Void)?
    /// Report the sticks through `onAxes` without the PS1 mapping (Coconut's paddles: the left
    /// stick stays the d-pad too).
    @ObservationIgnored var reportsAxes = false
    @ObservationIgnored private var lastAxes: [Int16] = [0, 0, 0, 0]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private weak var active: GCController?
    @ObservationIgnored private var lastMask: InputMask = []

    func start() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in self?.pickController() },
            center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in self?.pickController() },
        ]
        pickController()
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        detach()
    }

    private func pickController() {
        let pad = GCController.controllers().first(where: ConnectionPolicy.counts)
        guard pad !== active else { return }
        detach()
        active = pad
        connectedName = pad?.vendorName ?? (pad == nil ? nil : "Controller")
        guard let gamepad = pad?.extendedGamepad else {
            publish([])
            if ps1 || psp || n64 || reportsAxes { publishAxes([0, 0, 0, 0]) }
            return
        }
        // PS1 pauses with Home, so Menu can be Start; ask iOS to hand Home to the app.
        if ps1 || psp || n64, let home = gamepad.buttonHome { home.preferredSystemGestureState = .disabled }
        gamepad.valueChangedHandler = { [weak self] pad, element in
            guard let self else { return }
            let homePauses = (self.ps1 || self.psp || self.n64) && pad.buttonHome != nil
            if homePauses, let home = pad.buttonHome, element == home {
                if home.isPressed { self.onMenu?() }
                return
            }
            if !homePauses, element == pad.buttonMenu {
                if pad.buttonMenu.isPressed { self.onMenu?() }
                return
            }
            self.activity &+= 1
            let snapshot = PadSnapshot(pad)
            self.publish(ControllerMapping.mask(snapshot, ps1: self.ps1, psp: self.psp, n64: self.n64))
            if self.ps1 || self.psp || self.n64 || self.reportsAxes { self.publishAxes(ControllerMapping.axes(snapshot)) }
        }
    }

    private func detach() {
        active?.extendedGamepad?.valueChangedHandler = nil
        active = nil
    }

    private func publishAxes(_ axes: [Int16]) {
        guard axes != lastAxes else { return }
        lastAxes = axes
        onAxes?(axes)
    }

    private func publish(_ mask: InputMask) {
        guard mask != lastMask else { return }
        lastMask = mask
        onMask?(mask)
    }
}
