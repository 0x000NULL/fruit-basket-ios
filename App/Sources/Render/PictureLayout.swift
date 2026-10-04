import CoreGraphics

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
    /// snapped to whole device pixels. Pixels are square (no 8:7 PAR).
    static func fit(native: (width: Int, height: Int), in drawable: CGSize, mode: ScaleMode) -> PictureLayout {
        let nw = Double(max(native.width, 1))
        let nh = Double(max(native.height, 1))
        let aw = Double(drawable.width.rounded(.down))
        let ah = Double(drawable.height.rounded(.down))
        let w: Double
        let h: Double
        let scale: Int
        switch mode {
        case .integer:
            scale = max(1, Int(min(aw / nw, ah / nh).rounded(.down)))
            w = nw * Double(scale)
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
