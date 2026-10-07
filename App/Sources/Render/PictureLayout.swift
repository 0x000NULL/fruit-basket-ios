import CoreGraphics
import Foundation

/// Screen setting from Pause (UI-SPEC §1.4).
enum ScaleMode: String, CaseIterable, Sendable {
    case integer
    case fill
}

/// Where the game picture goes inside the game region, in **device pixels**.
struct PictureLayout: Equatable, Sendable {
    /// Whole-number factor in integer mode; 0 in fill mode.
    var scale: Int
    /// Picture rectangle in the drawable, device pixels, origin top-left, whole pixels.
    var rect: CGRect

    /// UI-SPEC §1.4: `scale = max(1, floor(min(availW / w, availH / h)))` over device pixels.
    /// Fill: the largest aspect-correct size that fits. Either way the picture is centred and
    /// snapped to whole device pixels.
    ///
    /// `native` is the picture in base pixels (for SNES the 256x224 base, whatever the frame's
    /// own size). `par` stretches it horizontally (Mulberry's 4:3 TV aspect, 8/7); the scale
    /// stays a whole number vertically and the width is rounded to whole device pixels. The
    /// default 1 keeps pixels square.
    static func fit(native: (width: Int, height: Int), par: Double = 1, in drawable: CGSize, mode: ScaleMode) -> PictureLayout {
        let nw = Double(max(native.width, 1)) * max(par, 0.01)
        let nh = Double(max(native.height, 1))
        let aw = Double(drawable.width.rounded(.down))
        let ah = Double(drawable.height.rounded(.down))
        let w: Double
        let h: Double
        let scale: Int
        switch mode {
        case .integer:
            scale = max(1, Int(min(aw / nw, ah / nh).rounded(.down)))
            w = (nw * Double(scale)).rounded()
            h = nh * Double(scale)
        case .fill:
            let f = min(aw / nw, ah / nh)
            scale = 0
            w = (nw * f).rounded(.down)
            h = (nh * f).rounded(.down)
        }
        let x = ((aw - w) / 2).rounded(.down)
        let y = ((ah - h) / 2).rounded(.down)
        return PictureLayout(scale: scale, rect: CGRect(x: x, y: y, width: w, height: h))
    }
}

/// Where a multi-screen fruit (Pear) puts its screens. Portrait always stacks them as the core
/// draws them; landscape offers side by side or the top screen large (Pause › Screens).
enum ScreenArrangement: String, CaseIterable, Identifiable, Sendable {
    /// Top over bottom, as in the frame.
    case stacked
    /// Left to right, in screen order (top, then bottom).
    case sideBySide
    /// The first (top) screen large, the others in a column to its right at half its scale,
    /// bottom-aligned, so the touch screen sits low under the right thumb.
    case topLarge

    var id: String { rawValue }

    /// Pause's segment titles (landscape choices only).
    var title: String {
        switch self {
        case .stacked: "Stacked"
        case .sideBySide: "Side by side"
        case .topLarge: "Top large"
        }
    }

    /// The landscape choices, in Pause order.
    static let landscapeChoices: [ScreenArrangement] = [.topLarge, .sideBySide]

    /// UserDefaults key for the landscape choice.
    static let landscapeKey = "pearLandscapeScreens"

    /// The landscape choice; Top large unless the player picked Side by side.
    static func landscape(defaults: UserDefaults = .standard) -> ScreenArrangement {
        let saved = ScreenArrangement(rawValue: defaults.string(forKey: landscapeKey) ?? "")
        return saved.flatMap { landscapeChoices.contains($0) ? $0 : nil } ?? .topLarge
    }
}

/// One screen's place: `screen` is the source rectangle in the frame (framebuffer pixels) and
/// `rect` its destination in the drawable (device pixels, origin top-left, whole pixels).
struct ScreenPlacement: Equatable, Sendable {
    var screen: CoreScreen
    var rect: CGRect
}

/// The screens of a multi-screen frame laid out in the drawable (CORE-ABI v1.2: the core draws
/// one stacked frame, the app places each `FbScreenRect`). The same rules as `PictureLayout`:
/// in Integer mode every screen gets a whole-number scale counted in device pixels, Fill takes
/// the largest size that fits, and the group is centred and snapped to whole pixels.
struct ScreenLayout: Equatable, Sendable {
    /// The largest screen's whole-number factor in Integer mode; 0 in Fill.
    var scale: Int
    var placements: [ScreenPlacement]

    static func fit(screens: [CoreScreen], arrangement: ScreenArrangement, in drawable: CGSize, mode: ScaleMode) -> ScreenLayout {
        guard !screens.isEmpty else { return ScreenLayout(scale: 0, placements: []) }
        let aw = Double(drawable.width.rounded(.down))
        let ah = Double(drawable.height.rounded(.down))
        let scale: Int
        var rects: [CGRect]
        switch mode {
        case .integer:
            // The largest factor whose group fits; 1 when nothing does.
            let fits = (1...64).reversed().first { k in
                let size = bounds(arrange(screens, arrangement, large: Double(k), small: Double(halfScale(k))))
                return Double(size.width) <= aw && Double(size.height) <= ah
            }
            scale = fits ?? 1
            rects = arrange(screens, arrangement, large: Double(scale), small: Double(halfScale(scale)))
        case .fill:
            let unit = bounds(arrange(screens, arrangement, large: 1, small: 0.5))
            let f = min(aw / max(Double(unit.width), 1), ah / max(Double(unit.height), 1))
            scale = 0
            rects = arrange(screens, arrangement, large: f, small: f / 2).map { r in
                CGRect(x: r.minX.rounded(.down), y: r.minY.rounded(.down),
                       width: r.width.rounded(.down), height: r.height.rounded(.down))
            }
        }
        let size = bounds(rects)
        let dx = ((aw - Double(size.width)) / 2).rounded(.down)
        let dy = ((ah - Double(size.height)) / 2).rounded(.down)
        rects = rects.map { $0.offsetBy(dx: dx, dy: dy) }
        return ScreenLayout(scale: scale, placements: zip(screens, rects).map { ScreenPlacement(screen: $0, rect: $1) })
    }

    /// The touch screen's placement, found by its touch flag (v1.2 rule f), not by index.
    var touchPlacement: ScreenPlacement? {
        placements.first { $0.screen.touch }
    }

    /// The touch screen's pixel under a drawable point, clamped to the screen when `clamp`
    /// (a stylus that started on the screen and slid past its edge stays on the edge); nil when
    /// the point is off the touch screen and not clamped, or there is no touch screen.
    func touchPixel(at point: CGPoint, clamp: Bool = false) -> (x: Int, y: Int)? {
        guard let p = touchPlacement, p.rect.width > 0, p.rect.height > 0 else { return nil }
        guard clamp || p.rect.contains(point) else { return nil }
        let x = Int(((point.x - p.rect.minX) / p.rect.width * CGFloat(p.screen.width)).rounded(.down))
        let y = Int(((point.y - p.rect.minY) / p.rect.height * CGFloat(p.screen.height)).rounded(.down))
        return (min(max(x, 0), p.screen.width - 1), min(max(y, 0), p.screen.height - 1))
    }

    /// Top large's small screens: half the large scale, rounded up, so a 3x top keeps a 2x
    /// (touchable) bottom rather than 1x.
    private static func halfScale(_ k: Int) -> Int { max(1, (k + 1) / 2) }

    /// Each screen's rectangle at the given scales, from the origin.
    private static func arrange(_ screens: [CoreScreen], _ arrangement: ScreenArrangement, large: Double, small: Double) -> [CGRect] {
        switch arrangement {
        case .stacked:
            // Where the frame has them, so the picture is the core's own.
            let minX = screens.map(\.x).min() ?? 0
            let minY = screens.map(\.y).min() ?? 0
            return screens.map { s in
                CGRect(x: Double(s.x - minX) * large, y: Double(s.y - minY) * large,
                       width: Double(s.width) * large, height: Double(s.height) * large)
            }
        case .sideBySide:
            var x = 0.0
            return screens.map { s in
                defer { x += Double(s.width) * large }
                return CGRect(x: x, y: 0, width: Double(s.width) * large, height: Double(s.height) * large)
            }
        case .topLarge:
            let first = screens[0]
            let big = CGRect(x: 0, y: 0, width: Double(first.width) * large, height: Double(first.height) * large)
            let rest = screens.dropFirst()
            let column = rest.reduce(0.0) { $0 + Double($1.height) * small }
            var y = max(Double(big.height) - column, 0)
            return [big] + rest.map { s in
                defer { y += Double(s.height) * small }
                return CGRect(x: Double(big.width), y: y, width: Double(s.width) * small, height: Double(s.height) * small)
            }
        }
    }

    private static func bounds(_ rects: [CGRect]) -> CGSize {
        CGSize(width: rects.map(\.maxX).max() ?? 0, height: rects.map(\.maxY).max() ?? 0)
    }
}
