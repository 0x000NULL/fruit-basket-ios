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
    }
}

/// UI-SPEC 4.6 default mapping, Nintendo layout by position:
/// d-pad and left stick → d-pad; east → A, south → B, north → X, west → Y (X/Y reach SNES
/// only; the v1.0 cores ignore those bits); shoulders → L/R; Options → Start; left-stick click
/// (L3) → Select. Menu is Pause and is handled separately.
enum ControllerMapping {
    static let stickThreshold: Float = 0.5

    static func mask(_ p: PadSnapshot) -> InputMask {
        var m: InputMask = []
        if p.dpadX > 0.5 || p.stickX > stickThreshold { m.insert(.right) }
        if p.dpadX < -0.5 || p.stickX < -stickThreshold { m.insert(.left) }
        if p.dpadY > 0.5 || p.stickY > stickThreshold { m.insert(.up) }
        if p.dpadY < -0.5 || p.stickY < -stickThreshold { m.insert(.down) }
        if p.east { m.insert(.a) }
        if p.south { m.insert(.b) }
        if p.north { m.insert(.x) }
        if p.west { m.insert(.y) }
        if p.leftShoulder { m.insert(.l) }
        if p.rightShoulder { m.insert(.r) }
        if p.options { m.insert(.start) }
        if p.leftStickClick { m.insert(.select) }
        return m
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
            return
        }
        gamepad.valueChangedHandler = { [weak self] pad, element in
            guard let self else { return }
            if element == pad.buttonMenu {
                if pad.buttonMenu.isPressed { self.onMenu?() }
                return
            }
            self.activity &+= 1
            self.publish(ControllerMapping.mask(PadSnapshot(pad)))
        }
    }

    private func detach() {
        active?.extendedGamepad?.valueChangedHandler = nil
        active = nil
    }

    private func publish(_ mask: InputMask) {
        guard mask != lastMask else { return }
        lastMask = mask
        onMask?(mask)
    }
}
