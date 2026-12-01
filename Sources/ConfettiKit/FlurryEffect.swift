import AppKit
import QuartzCore

/// A small snow cannon at the cursor: one soft shot of ~22 snowflakes in a random upward direction
/// that float down slowly with a sway and fade, plus a faint frosty puff at the tip. The snow
/// counterpart to `pop`, for "waiting for you" moments. One `CAEmitterLayer`; the render server does
/// the work.
enum FlurryEffect {

    /// Window around the cursor
    static let reach = (side: CGFloat(260), up: CGFloat(280), down: CGFloat(300))
    static let lifeMax: Float = 3.8
    static let burstWindow: Float = 0.08

    /// Flakes per shot: crystal flakes and small round flakes
    static let crystals = 8, dots = 14

    static func makeCannon(at tip: CGPoint, in bounds: CGRect, scale: CGFloat) -> CAEmitterLayer {
        let e = CAEmitterLayer()
        e.frame = bounds
        e.emitterPosition = tip
        e.emitterShape = .point
        e.renderMode = .oldestFirst
        e.seed = arc4random()

        let aim = CGFloat.random(in: 65...115) * .pi / 180
        let images = FlakeImages(scale: scale)
        // (image, size pt, count, alpha, sway Hz, spin)
        let kinds: [(CGImage, CGFloat, Int, Float, Float, CGFloat)] = [
            (images.crystal, 11, crystals, 0.9, 0.45, 1.2),
            (images.dot, 4.5, dots, 0.8, 0.6, 0),
        ]
        var cells: [CAEmitterCell] = []
        for k in kinds {
            let c = CAEmitterCell()
            c.contents = k.0
            c.contentsScale = scale
            c.scale = k.1 / (CGFloat(k.0.width) / scale)
            c.scaleRange = c.scale * 0.3
            c.birthRate = Float(k.2) / burstWindow    // ≥ 1 per cell in the burst, or nothing is emitted
            c.lifetime = lifeMax - 0.3
            c.lifetimeRange = 0.3
            c.velocity = 620
            c.velocityRange = 200
            c.emissionLongitude = aim
            c.emissionRange = 70 * .pi / 180
            c.yAcceleration = -150                    // with drag 3.2: drifts down at ~47 pt/s
            c.spin = 0
            c.spinRange = k.5
            c.setValue(CGFloat.pi, forKey: "rotationRange")
            c.setValue(1.0, forKey: "mass")
            c.setValue(0.35, forKey: "massRange")
            var own: [NSObject] = []
            if let wave = EmitterBurst.sway(frequency: k.4, amplitude: 9, drag: 3.2) { own.append(wave) }
            if let fade = EmitterBurst.behavior("valueOverLife") {
                fade.setValue("color.alpha", forKey: "keyPath")
                fade.setValue([k.3, k.3, 0], forKey: "values")
                fade.setValue([0, 0.62, 1], forKey: "locations")
                own.append(fade)
            }
            c.setValue(own, forKey: "emitterBehaviors")
            cells.append(c)
        }
        e.emitterCells = cells
        if let drag = EmitterBurst.behavior("drag") {
            drag.setValue(3.2, forKey: "drag")
            e.setValue([drag], forKey: "emitterBehaviors")
        }
        return e
    }

    /// A faint frosty puff where the shot leaves the cursor
    static func addPuff(at tip: CGPoint, to root: CALayer, scale: CGFloat) {
        let now = root.convertTime(CACurrentMediaTime(), from: nil)
        let d: CGFloat = 30
        let puff = CAGradientLayer()
        puff.type = .radial
        let frost = CGColor(srgbRed: 0.92, green: 0.96, blue: 1, alpha: 0.8)
        puff.colors = [frost, frost.copy(alpha: 0.3)!, frost.copy(alpha: 0)!]
        puff.locations = [0, 0.4, 1]
        puff.startPoint = CGPoint(x: 0.5, y: 0.5)
        puff.endPoint = CGPoint(x: 1, y: 1)
        puff.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        puff.position = tip
        puff.contentsScale = scale
        puff.opacity = 0
        let g = CAAnimationGroup()
        let s = CAKeyframeAnimation(keyPath: "transform.scale")
        s.values = [0.3, 1.1, 1.5]
        s.keyTimes = [0, 0.35, 1]
        let o = CAKeyframeAnimation(keyPath: "opacity")
        o.values = [0.9, 0.6, 0]
        o.keyTimes = [0, 0.35, 1]
        g.animations = [s, o]
        g.duration = 0.4
        g.beginTime = now
        g.timingFunction = CAMediaTimingFunction(name: .easeOut)
        g.fillMode = .both
        g.isRemovedOnCompletion = false
        puff.add(g, forKey: "puff")
        root.addSublayer(puff)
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
