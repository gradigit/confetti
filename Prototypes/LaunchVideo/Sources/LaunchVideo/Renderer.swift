import AppKit
import Metal
import QuartzCore

/// Renders a layer tree offscreen at fixed times. The root runs at speed 0 and its `timeOffset` is the
/// clock, so every animation and emitter (they time themselves with `layer.convertTime`) sees exactly
/// the frame's time: no capture, no dropped frames, any resolution.
final class Renderer {
    let size: CGSize            // pixels
    let root = CALayer()
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let texture: MTLTexture
    private let renderer: CARenderer
    private(set) var time: CFTimeInterval = 0
    /// Frame clock handed to CARenderer: the film's clock (default) or the wall clock (RENDER_CLOCK=wall)
    private let base = CACurrentMediaTime()
    private let wall = ProcessInfo.processInfo.environment["RENDER_CLOCK"] == "wall"
    private var frameTime: CFTimeInterval { wall ? CACurrentMediaTime() : base + time }

    init(pixels: CGSize) {
        size = pixels
        device = MTLCreateSystemDefaultDevice()!
        queue = device.makeCommandQueue()!
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(pixels.width),
                                                         height: Int(pixels.height), mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        texture = device.makeTexture(descriptor: d)!
        renderer = CARenderer(mtlTexture: texture, options: [
            kCARendererMetalCommandQueue as String: queue,
            kCARendererColorSpace as String: CGColorSpace(name: CGColorSpace.sRGB)!,
        ])
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.anchorPoint = .zero
        root.bounds = CGRect(origin: .zero, size: pixels)
        root.position = .zero
        root.speed = 0
        root.timeOffset = 0
        root.backgroundColor = CGColor(gray: 0, alpha: 1)
        CATransaction.commit()
        renderer.layer = root
        renderer.bounds = root.bounds
    }

    /// Moves the clock (for adding effects at an exact time) without drawing.
    func seek(_ t: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.timeOffset = t
        time = t
        CATransaction.commit()
    }

    /// Draws the tree at time `t` and returns BGRA bytes (top row first) in `buffer`.
    func render(at t: CFTimeInterval, into buffer: UnsafeMutableRawPointer, bytesPerRow: Int) {
        seek(t)
        CATransaction.flush()
        renderer.beginFrame(atTime: frameTime, timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let cb = queue.makeCommandBuffer()!
        cb.commit()
        cb.waitUntilCompleted()
        texture.getBytes(buffer, bytesPerRow: bytesPerRow,
                         from: MTLRegionMake2D(0, 0, Int(size.width), Int(size.height)), mipmapLevel: 0)
    }

    /// Draws the frame (keeps emitters stepping) without reading it back.
    func renderOnly(at t: CFTimeInterval) {
        seek(t)
        CATransaction.flush()
        renderer.beginFrame(atTime: frameTime, timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
    }

    func image(at t: CFTimeInterval) -> CGImage {
        let bpr = Int(size.width) * 4
        let data = NSMutableData(length: bpr * Int(size.height))!
        render(at: t, into: data.mutableBytes, bytesPerRow: bpr)
        let provider = CGDataProvider(data: data)!
        return CGImage(width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: bpr, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
                                                | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

extension CGImage {
    /// The texture comes back bottom row first.
    func flippedVertically() -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }
}

func writePNG(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}
