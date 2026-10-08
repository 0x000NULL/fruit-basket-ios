import MetalKit
import SwiftUI

/// The game picture: an MTKView that draws the newest `FrameStore` frame at integer scale
/// (or Fill), measured in device pixels. The rectangle comes from the display's base size, so
/// SNES hi-res (512 wide) and interlaced (448 lines) frames fill the same rectangle as 256x224.
/// A multi-screen frame (Pear's two DS screens) draws each screen in its own rectangle, laid
/// out by `ScreenLayout`, and publishes the layout to `screenMap` for touch mapping.
struct GameMetalView: UIViewRepresentable {
    let frames: FrameStore
    var display: CoreDisplay?
    var mode: ScaleMode = .integer
    /// Horizontal pixel aspect (Mulberry's 4:3 TV option); 1 is square.
    var par: Double = 1
    /// CORE-ABI v1.2 screens; empty for one-picture fruits.
    var screens: [CoreScreen] = []
    var arrangement: ScreenArrangement = .stacked
    /// Receives the screen layout each frame (multi-screen fruits only).
    var screenMap: ScreenMap?
    /// Reports the factor actually in use, for "Integer · N×" in Pause.
    var onScale: ((Int) -> Void)?

    func makeCoordinator() -> GameRenderer {
        GameRenderer(frames: frames)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.isOpaque = true
        view.backgroundColor = .black
        view.autoResizeDrawable = true
        view.preferredFramesPerSecond = 120
        view.delegate = context.coordinator
        context.coordinator.attach(view)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.mode = mode
        context.coordinator.display = display
        context.coordinator.par = par
        context.coordinator.screens = screens
        context.coordinator.arrangement = arrangement
        context.coordinator.screenMap = screenMap
        context.coordinator.onScale = onScale
        context.coordinator.attach(view)
    }

    static func dismantleUIView(_ view: MTKView, coordinator: GameRenderer) {
        view.delegate = nil
        view.isPaused = true
    }
}

final class GameRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let frames: FrameStore
    private var textures: [MTLTexture] = []
    private var textureIndex = 0
    private var shownGeneration: UInt64 = 0
    private var current: MTLTexture?
    /// Three textures in flight: never overwrite one the GPU may still be reading.
    private let inFlight = DispatchSemaphore(value: 3)
    private var lastScale = -1

    var mode: ScaleMode = .integer
    var display: CoreDisplay?
    var par: Double = 1
    var screens: [CoreScreen] = []
    var arrangement: ScreenArrangement = .stacked
    var screenMap: ScreenMap?
    var onScale: ((Int) -> Void)?

    init(frames: FrameStore) {
        self.frames = frames
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            fatalError("Metal is unavailable")
        }
        self.device = device
        self.queue = queue
        let library = device.makeDefaultLibrary()!
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "blit"
        desc.vertexFunction = library.makeFunction(name: "blit_vertex")
        desc.fragmentFunction = library.makeFunction(name: "blit_fragment")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try! device.makeRenderPipelineState(descriptor: desc)
        super.init()
    }

    /// Integer scale counts device pixels: render at the screen's native scale, not points.
    func attach(_ view: MTKView) {
        let scale = view.window?.windowScene?.screen.nativeScale ?? view.traitCollection.displayScale
        if view.contentScaleFactor != scale { view.contentScaleFactor = scale }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        attach(view)
        inFlight.wait()
        var signalled = false
        defer { if !signalled { inFlight.signal() } }

        // Upload the newest picture, if there is one, into the next texture in the ring.
        shownGeneration = frames.read(since: shownGeneration) { pixels, width, height in
            let tex = texture(width: width, height: height)
            tex.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: pixels,
                bytesPerRow: width * 4
            )
            current = tex
        }

        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        else { return }

        if let current {
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(current, index: 0)
            let scale: Int
            if screens.count > 1 {
                // One draw per screen, each from its own part of the stacked frame.
                let layout = ScreenLayout.fit(screens: screens, arrangement: arrangement, in: view.drawableSize, mode: mode)
                screenMap?.update(layout, drawable: view.drawableSize)
                for placement in layout.placements {
                    let s = placement.screen
                    let tw = Float(current.width)
                    let th = Float(current.height)
                    draw(encoder, into: placement.rect,
                         source: SIMD4(Float(s.x) / tw, Float(s.y) / th, Float(s.width) / tw, Float(s.height) / th))
                }
                scale = layout.scale
            } else {
                // A 4:3 display (PS1) lays out from its base size, whatever the frame's own size.
                let picture = display?.picture(frameWidth: current.width, frameHeight: current.height, par: par)
                    ?? (native: (width: current.width, height: current.height), par: par)
                let layout = PictureLayout.fit(
                    native: picture.native,
                    par: picture.par,
                    in: view.drawableSize,
                    mode: mode
                )
                draw(encoder, into: layout.rect, source: SIMD4(0, 0, 1, 1))
                scale = layout.scale
            }
            if scale != lastScale {
                lastScale = scale
                DispatchQueue.main.async { [onScale] in onScale?(scale) }
            }
        }
        encoder.endEncoding()
        let semaphore = inFlight
        commands.addCompletedHandler { _ in semaphore.signal() }
        signalled = true
        commands.present(drawable)
        commands.commit()
    }

    /// Draws `source` (normalised texture coordinates: x, y, width, height) into `rect`.
    private func draw(_ encoder: MTLRenderCommandEncoder, into rect: CGRect, source: SIMD4<Float>) {
        guard rect.width > 0, rect.height > 0 else { return }
        encoder.setViewport(MTLViewport(
            originX: rect.minX, originY: rect.minY,
            width: rect.width, height: rect.height,
            znear: 0, zfar: 1
        ))
        var source = source
        encoder.setVertexBytes(&source, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private func texture(width: Int, height: Int) -> MTLTexture {
        if textures.first.map({ $0.width != width || $0.height != height }) ?? true {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false
            )
            desc.usage = .shaderRead
            desc.storageMode = .shared
            textures = (0..<3).map { _ in device.makeTexture(descriptor: desc)! }
        }
        textureIndex = (textureIndex + 1) % textures.count
        return textures[textureIndex]
    }
}

/// The latest screen layout of a multi-screen frame, from the renderer to the touch-screen view
/// (both on the main thread). Rects are kept in drawable pixels with the drawable size, so the
/// view maps its own points through the same proportions whatever the display scale.
final class ScreenMap {
    private(set) var layout = ScreenLayout(scale: 0, placements: [])
    private(set) var drawable: CGSize = .zero

    func update(_ layout: ScreenLayout, drawable: CGSize) {
        if layout != self.layout { self.layout = layout }
        self.drawable = drawable
    }

    /// The touch screen's pixel under a point of a view of `size` that shows the drawable.
    func touchPixel(at point: CGPoint, in size: CGSize, clamp: Bool = false) -> (x: Int, y: Int)? {
        guard size.width > 0, size.height > 0, drawable.width > 0 else { return nil }
        let px = CGPoint(x: point.x / size.width * drawable.width, y: point.y / size.height * drawable.height)
        return layout.touchPixel(at: px, clamp: clamp)
    }
}
