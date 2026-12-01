import AppKit
import QuartzCore

/// A soft snowfall around the cursor: flakes materialize in the air above and around it, drift down
/// with a gentle sway and fade out, in three depth layers (crystal flakes, small flakes, faint distant
/// specks). One `CAEmitterLayer` in a small window; the render server does all the work.
enum FlurryEffect {

    /// Window around the cursor: snow appears in a cloud above/around it and falls past it.
    static let reach = (side: CGFloat(290), up: CGFloat(250), down: CGFloat(440))
    /// Region (relative to the cursor) where flakes appear
    static let cloud = CGRect(x: -200, y: -40, width: 400, height: 270)
    /// Seconds of snowfall simulated before the first frame, so it starts already falling
    static let prewarm: CFTimeInterval = 3

    static func makeEmitter(at cursor: CGPoint, in bounds: CGRect, scale: CGFloat) -> CAEmitterLayer {
        let e = CAEmitterLayer()
        e.frame = bounds
        e.emitterShape = .rectangle
        e.emitterMode = .surface
        e.emitterPosition = CGPoint(x: cursor.x + cloud.midX, y: cursor.y + cloud.midY)
        e.emitterSize = cloud.size
        e.renderMode = .oldestFirst
        e.seed = arc4random()

        let images = FlakeImages(scale: scale)
        // (image, size pt, birth/s, fall pt/s, life s, alpha, sway Hz, spin)
        let layers: [(CGImage, CGFloat, Float, CGFloat, Float, Float, Float, CGFloat)] = [
            (images.crystal, 15, 2.6, 52, 6.5, 1.0, 0.32, 0.7),
            (images.dot, 6, 9, 40, 7.5, 0.92, 0.42, 0),
            (images.dot, 3.2, 8, 24, 8.5, 0.5, 0.55, 0),
        ]
        var cells: [CAEmitterCell] = []
        for (i, l) in layers.enumerated() {
            let c = CAEmitterCell()
            c.name = "flake\(i)"
            c.contents = l.0
            c.contentsScale = scale
            // Images are drawn at a fixed point size; scale them to this layer's flake size
            c.scale = l.1 / (CGFloat(l.0.width) / scale)
            c.scaleRange = c.scale * 0.3
            c.birthRate = l.2
            c.lifetime = l.4
            c.lifetimeRange = l.4 * 0.2
            c.velocity = l.3
            c.velocityRange = l.3 * 0.25
            c.emissionLongitude = -.pi / 2          // down
            c.emissionRange = 0.25
            c.yAcceleration = -l.3 * 0.8            // with drag 0.8 → steady fall at ≈ velocity
            c.spin = 0
            c.spinRange = l.7
            c.setValue(CGFloat.pi, forKey: "rotationRange")
            var own: [NSObject] = []
            if let wave = EmitterBurst.sway(frequency: l.6, amplitude: i == 0 ? 10 : 7, drag: 0.8) { own.append(wave) }
            // Fade in where they appear, out before they fall away (no hard edges), peaking at this
            // layer's alpha so distant specks stay faint
            if let fade = EmitterBurst.behavior("valueOverLife") {
                fade.setValue("color.alpha", forKey: "keyPath")
                fade.setValue([0, l.5, l.5, 0], forKey: "values")
                fade.setValue([0, 0.14, 0.72, 1], forKey: "locations")
                own.append(fade)
            }
            c.setValue(own, forKey: "emitterBehaviors")
            cells.append(c)
        }
        e.emitterCells = cells

        var behaviors: [NSObject] = []
        if let drag = EmitterBurst.behavior("drag") {
            drag.setValue(0.8, forKey: "drag")
            behaviors.append(drag)
        }
        e.setValue(behaviors, forKey: "emitterBehaviors")
        return e
    }
}

/// Flake sprites drawn once at the display's pixel scale. Each has a faint cool-grey edge so white
/// snow still reads on white windows.
struct FlakeImages {
    let crystal: CGImage
    let dot: CGImage

    init(scale: CGFloat) {
        crystal = Self.draw(points: 15, scale: scale) { ctx, s in
            let c = CGPoint(x: s / 2, y: s / 2)
            let arm = s * 0.44
            func strokeArms(width: CGFloat) {
                ctx.setLineWidth(width)
                ctx.setLineCap(.round)
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3 + .pi / 2
                    let tip = CGPoint(x: c.x + cos(a) * arm, y: c.y + sin(a) * arm)
                    ctx.move(to: c); ctx.addLine(to: tip)
                    for side in [-1.0, 1.0] as [CGFloat] {
                        let b = CGPoint(x: c.x + cos(a) * arm * 0.55, y: c.y + sin(a) * arm * 0.55)
                        let ba = a + side * .pi / 4
                        ctx.move(to: b)
                        ctx.addLine(to: CGPoint(x: b.x + cos(ba) * arm * 0.32, y: b.y + sin(ba) * arm * 0.32))
                    }
                }
                ctx.strokePath()
            }
            ctx.setStrokeColor(CGColor(srgbRed: 0.25, green: 0.34, blue: 0.5, alpha: 0.42))
            strokeArms(width: s * 0.1 + 2.5)   // pixels: a ~1 pt halo
            ctx.setStrokeColor(CGColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: 1))
            strokeArms(width: s * 0.1)
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: c.x - s * 0.07, y: c.y - s * 0.07, width: s * 0.14, height: s * 0.14))
        }
        dot = Self.draw(points: 8, scale: scale) { ctx, s in
            let r = CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.76, height: s * 0.76)
            ctx.setFillColor(CGColor(srgbRed: 0.25, green: 0.34, blue: 0.5, alpha: 0.4))
            ctx.fillEllipse(in: r.insetBy(dx: -s * 0.08, dy: -s * 0.08))
            ctx.setFillColor(CGColor(srgbRed: 0.94, green: 0.97, blue: 1, alpha: 1))
            ctx.fillEllipse(in: r)
        }
    }

    private static func draw(points: CGFloat, scale: CGFloat, _ body: (CGContext, CGFloat) -> Void) -> CGImage {
        let px = max(1, Int((points * scale).rounded(.up)))
        guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return ConfettiEmitter.fallbackImage
        }
        body(ctx, CGFloat(px))
        return ctx.makeImage() ?? ConfettiEmitter.fallbackImage
    }
}
