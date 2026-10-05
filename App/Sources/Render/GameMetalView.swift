import MetalKit
import SwiftUI

/// The game picture: an MTKView that draws the newest `FrameStore` frame at integer scale
/// (or Fill), measured in device pixels. The rectangle comes from the display's base size, so
/// SNES hi-res (512 wide) and interlaced (448 lines) frames fill the same rectangle as 256x224.
struct GameMetalView: UIViewRepresentable {
    let frames: FrameStore
    var display: CoreDisplay?
    var mode: ScaleMode = .integer
    /// Horizontal pixel aspect (Mulberry's 4:3 TV option); 1 is square.
    var par: Double = 1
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
            let native = display?.logicalSize(frameWidth: current.width, frameHeight: current.height)
                ?? (width: current.width, height: current.height)
            let layout = PictureLayout.fit(
                native: native,
                par: par,
                in: view.drawableSize,
                mode: mode
            )
            if layout.scale != lastScale {
                lastScale = layout.scale
                let scale = layout.scale
                DispatchQueue.main.async { [onScale] in onScale?(scale) }
            }
            encoder.setViewport(MTLViewport(
                originX: layout.rect.minX, originY: layout.rect.minY,
                width: layout.rect.width, height: layout.rect.height,
                znear: 0, zfar: 1
            ))
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(current, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
        let semaphore = inFlight
        commands.addCompletedHandler { _ in semaphore.signal() }
        signalled = true
        commands.present(drawable)
        commands.commit()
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
