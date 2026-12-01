import AppKit
import QuartzCore

/// How a `.pop` burst looks. All styles fire from the cursor's tip (its hotspot).
public enum PopStyle: String, CaseIterable {
    /// Flash, cartoon pop lines, a wisp of smoke and a few sparkles
    case party
    /// Soft bloom, a hairline ring easing out and twinkling glitter
    case glint
    /// Tapered speed lines blasting out of the tip around a bright core
    case streak
}

/// The effect set drawn around the cursor tip
enum PopFX {
    case classic, glint, streak
}

/// Burst shape and the short-lived effects layers around it. Effects are a handful of
/// Core Animation layers animated once (≤ 0.5 s) in the render server: no per-frame app work.
struct PopLook {
    var aimDegrees: Float           // from +x axis
    var coneDegrees: Float          // full cone width
    var speedMin: Float
    var speedMax: Float
    var flash: CGFloat              // flash diameter, 0 = none
    var lines: Int                  // cartoon pop lines
    var lineSpread: Float           // degrees the lines fan over, centered on aim
    var sparkles: Int
    var smoke: Bool
    var smokeAlpha: CGFloat = 0.55
    var fx: PopFX = .classic

    /// A shot in a random upward direction, cannon strength, no classic effects
    static func randomShot(fx: PopFX) -> PopLook {
        let aim = Float.random(in: 62...118)
        let cone = Float.random(in: 32...46)
        let k = Float.random(in: 0.92...1.08)
        return PopLook(aimDegrees: aim, coneDegrees: cone, speedMin: 1100 * k, speedMax: 1800 * k, flash: 0,
                       lines: 0, lineSpread: 0, sparkles: 0, smoke: false, fx: fx)
    }

    /// Every style fires in a random upward direction (62–118°) with cannon strength.
    static func of(_ style: PopStyle) -> PopLook {
        switch style {
        case .party:
            var l = randomShot(fx: .classic)
            l.flash = 42
            l.lines = 5
            l.lineSpread = l.coneDegrees + 24
            l.sparkles = 4
            l.smoke = true
            l.smokeAlpha = 0.35
            return l
        case .glint: return randomShot(fx: .glint)
        case .streak: return randomShot(fx: .streak)
        }
    }
}

enum PopEffects {

    /// Adds the effect layers for `look` at `tip` (layer coordinates) to `root`.
    static func add(_ look: PopLook, at tip: CGPoint, to root: CALayer, colors: [SIMD3<UInt8>], scale: CGFloat) {
        let now = root.convertTime(CACurrentMediaTime(), from: nil)   // root may run on its own clock
        func color(_ i: Int, alpha: CGFloat = 1) -> CGColor {
            let c = colors.isEmpty ? SIMD3<UInt8>(255, 255, 255) : colors[i % colors.count]
            return CGColor(srgbRed: CGFloat(c.x) / 255, green: CGFloat(c.y) / 255, blue: CGFloat(c.z) / 255, alpha: alpha)
        }
        switch look.fx {
        case .classic: break
        case .glint: FX.glint(look, tip, root, now, color, scale); return
        case .streak: FX.streak(look, tip, root, now, color, scale); return
        }

        if look.smoke {
            for i in 0..<3 {
                let d: CGFloat = 26
                let puff = radial(diameter: d, inner: CGColor(gray: 0.85, alpha: look.smokeAlpha), at: tip, scale: scale)
                let a = Float(look.aimDegrees + Float(i - 1) * 18) * .pi / 180
                let travel = CGFloat(18 + 8 * i)
                animate(puff, begin: now, duration: 0.55, keyframes: [
                    ("transform.scale", [0.4, 1.6, 2.2]),
                    ("opacity", [0.9, 0.5, 0]),
                    ("position", [NSValue(point: tip),
                                  NSValue(point: CGPoint(x: tip.x + CGFloat(cos(a)) * travel, y: tip.y + CGFloat(sin(a)) * travel)),
                                  NSValue(point: CGPoint(x: tip.x + CGFloat(cos(a)) * travel * 1.3, y: tip.y + CGFloat(sin(a)) * travel * 1.3 + 10))]),
                ], timing: .easeOut)
                root.addSublayer(puff)
            }
        }

        for i in 0..<look.lines {
            let n = Float(look.lines)
            let deg = look.lineSpread >= 360
                ? look.aimDegrees + 360 * Float(i) / n
                : look.aimDegrees - look.lineSpread / 2 + look.lineSpread * (Float(i) + 0.5) / n
            let a = CGFloat(deg * .pi / 180)
            let line = CAShapeLayer()
            line.contentsScale = scale
            let inner: CGFloat = 10, outer: CGFloat = i % 2 == 0 ? 44 : 34
            let p = CGMutablePath()
            p.move(to: CGPoint(x: cos(a) * inner, y: sin(a) * inner))
            p.addLine(to: CGPoint(x: cos(a) * outer, y: sin(a) * outer))
            line.path = p
            line.position = tip
            line.strokeColor = color(i)
            line.lineWidth = 3.5
            line.lineCap = .round
            line.shadowColor = CGColor(gray: 0, alpha: 1)
            line.shadowOpacity = 0.2
            line.shadowRadius = 1
            line.shadowOffset = .zero
            line.strokeEnd = 0
            animate(line, begin: now, duration: 0.32, keyframes: [
                ("strokeEnd", [0, 1, 1]),
                ("strokeStart", [0, 0.1, 1]),
                ("opacity", [1, 1, 0]),
            ], timing: .easeOut)
            root.addSublayer(line)
        }

        if look.flash > 0 {
            let flash = radial(diameter: look.flash, inner: CGColor(srgbRed: 1, green: 0.97, blue: 0.85, alpha: 1),
                               at: tip, scale: scale)
            animate(flash, begin: now, duration: 0.24, keyframes: [
                ("transform.scale", [0.3, 1.25, 1.5]),
                ("opacity", [1, 0.7, 0]),
            ], timing: .easeOut)
            root.addSublayer(flash)
        }

        for i in 0..<look.sparkles {
            let s = sparkle(size: CGFloat(10 + (i % 3) * 3), color: color(i + 2), scale: scale)
            let a = Float(look.aimDegrees + Float(i - look.sparkles / 2) * 9) * .pi / 180
            let dist = CGFloat(60 + (i * 37) % 120)
            s.position = CGPoint(x: tip.x + CGFloat(cos(a)) * dist * 0.5, y: tip.y + CGFloat(sin(a)) * dist)
            s.opacity = 0
            let start = now + 0.05 + Double(i) * 0.06
            animate(s, begin: start, duration: 0.5, keyframes: [
                ("transform.scale", [0.1, 1.2, 0.2]),
                ("transform.rotation.z", [0, 1.2, 2.0]),
                ("opacity", [0, 1, 0]),
            ], timing: .easeInEaseOut)
            root.addSublayer(s)
        }
    }

    private static func radial(diameter d: CGFloat, inner: CGColor, at p: CGPoint, scale: CGFloat) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.type = .radial
        g.colors = [inner, inner.copy(alpha: 0)!]
        g.startPoint = CGPoint(x: 0.5, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 1)
        g.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        g.position = p
        g.contentsScale = scale
        g.opacity = 0
        return g
    }

    private static func sparkle(size: CGFloat, color: CGColor, scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        let r = size / 2, k = r * 0.28
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: k, y: k))
        p.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: k, y: -k))
        p.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -k, y: -k))
        p.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -k, y: k))
        s.path = p
        s.fillColor = color
        s.contentsScale = scale
        s.shadowColor = CGColor(gray: 0, alpha: 1)
        s.shadowOpacity = 0.2
        s.shadowRadius = 1
        s.shadowOffset = .zero
        return s
    }

    /// One-shot keyframe animations ending in the final value (layer stays at its model value, which
    /// for these effects is invisible, so nothing is left on screen afterwards).
    private static func animate(_ layer: CALayer, begin: CFTimeInterval, duration: CFTimeInterval,
                                keyframes: [(String, [Any])], timing: CAMediaTimingFunctionName) {
        var anims: [CAAnimation] = []
        for (path, values) in keyframes {
            let a = CAKeyframeAnimation(keyPath: path)
            a.values = values
            a.keyTimes = values.count == 3 ? [0, 0.35, 1] : nil
            a.duration = duration
            a.timingFunction = CAMediaTimingFunction(name: timing)
            anims.append(a)
        }
        let g = CAAnimationGroup()
        g.animations = anims
        g.duration = duration
        g.beginTime = begin
        g.fillMode = .both
        g.isRemovedOnCompletion = false
        layer.add(g, forKey: "pop")
        if layer.opacity != 0, !(layer is CAShapeLayer && keyframes.contains { $0.0 == "strokeEnd" }) {
            layer.opacity = 0
        }
    }
}

// MARK: - Effect sets

private enum FX {
    typealias Palette = (Int, CGFloat) -> CGColor

    static func glint(_ look: PopLook, _ tip: CGPoint, _ root: CALayer, _ now: CFTimeInterval,
                      _ color: Palette, _ scale: CGFloat) {
        let aim = CGFloat(look.aimDegrees) * .pi / 180
        let gold = CGColor(srgbRed: 1, green: 0.96, blue: 0.86, alpha: 1)   // warm white
        let expo = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)

        // Soft warm bloom
        let bloom = glow(diameter: 64, color: CGColor(srgbRed: 1, green: 0.93, blue: 0.72, alpha: 1), at: tip, scale: scale)
        bloom.add(group([
            keys("transform.scale", [0.4, 1.0, 1.2], [0, 0.3, 1], 0.45),
            keys("opacity", [1, 0.85, 0], [0, 0.3, 1], 0.45),
        ], duration: 0.45, begin: now, function: expo), forKey: "b")
        root.addSublayer(bloom)

        // Hairline gold ring easing out
        let ring = circle(radius: 60, at: tip, scale: scale)
        ring.strokeColor = gold
        ring.lineWidth = 1.4
        ring.shadowColor = CGColor(gray: 0, alpha: 1)
        ring.shadowOpacity = 0.35
        ring.shadowRadius = 1
        ring.shadowOffset = .zero
        ring.add(group([
            keys("transform.scale", [0.1, 1.0], [0, 1], 0.7),
            keys("opacity", [1, 0.8, 0], [0, 0.5, 1], 0.7),
        ], duration: 0.7, begin: now, function: expo), forKey: "r")
        ring.opacity = 0
        root.addSublayer(ring)

        // Glitter: small four-point stars twinkling one after another along the shot
        for i in 0..<10 {
            let a = aim + CGFloat.random(in: -0.35...0.35)
            let d = CGFloat.random(in: 40...200)
            let star = sparkle(size: CGFloat.random(in: 11...18), color: i % 3 == 0 ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : gold,
                               scale: scale)
            star.position = CGPoint(x: tip.x + cos(a) * d, y: tip.y + sin(a) * d)
            star.shadowColor = CGColor(gray: 0, alpha: 1)
            star.shadowOpacity = 0.3
            let t = now + 0.05 + Double(i) * 0.05
            star.add(group([
                keys("transform.scale", [0, 1.1, 0], [0, 0.4, 1], 0.5),
                keys("transform.rotation.z", [0, 0.9], [0, 1], 0.5),
                keys("opacity", [0, 1, 0], [0, 0.3, 1], 0.5),
            ], duration: 0.5, begin: t, timing: .easeInEaseOut), forKey: "g")
            star.opacity = 0
            root.addSublayer(star)
        }
    }

    static func streak(_ look: PopLook, _ tip: CGPoint, _ root: CALayer, _ now: CFTimeInterval,
                       _ color: Palette, _ scale: CGFloat) {
        let aim = CGFloat(look.aimDegrees) * .pi / 180
        let cone = CGFloat(look.coneDegrees) * .pi / 180

        let core = glow(diameter: 36, color: CGColor(srgbRed: 1, green: 0.98, blue: 0.92, alpha: 1), at: tip, scale: scale)
        core.add(group([
            keys("transform.scale", [0.3, 1.2, 0.6], [0, 0.3, 1], 0.2),
            keys("opacity", [1, 0.9, 0], [0, 0.4, 1], 0.2),
        ], duration: 0.2, begin: now, timing: .easeOut), forKey: "c")
        root.addSublayer(core)

        // Tapered streaks: a thin wedge that shoots out along the shot and thins away
        for i in 0..<7 {
            let a = aim + cone * 0.6 * (CGFloat(i) / 6 - 0.5) + CGFloat.random(in: -0.06...0.06)
            let len = CGFloat.random(in: 70...110)
            let w = CGFloat.random(in: 4...6)
            let streak = CAShapeLayer()
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: -w / 2))
            p.addLine(to: CGPoint(x: len, y: 0))
            p.addLine(to: CGPoint(x: 0, y: w / 2))
            p.addArc(center: .zero, radius: w / 2, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: false)
            streak.path = p
            streak.fillColor = i % 2 == 0 ? CGColor(gray: 1, alpha: 1) : CGColor(srgbRed: 1, green: 0.95, blue: 0.8, alpha: 1)
            streak.contentsScale = scale
            streak.anchorPoint = .zero
            streak.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
            streak.position = tip
            streak.setAffineTransform(CGAffineTransform(rotationAngle: a))
            contrast(streak)
            let from = CGPoint(x: tip.x + cos(a) * 6, y: tip.y + sin(a) * 6)
            let to = CGPoint(x: tip.x + cos(a) * (len + 40), y: tip.y + sin(a) * (len + 40))
            let t = now + Double(i % 3) * 0.015
            streak.add(group([
                keys("position", [NSValue(point: from), NSValue(point: to)], [0, 1], 0.3),
                keys("transform.scale.x", [0.3, 1, 0.05], [0, 0.3, 1], 0.3),
                keys("opacity", [1, 1, 0], [0, 0.55, 1], 0.3),
            ], duration: 0.3, begin: t, timing: .easeOut), forKey: "s")
            streak.opacity = 0
            root.addSublayer(streak)
        }
    }

    // MARK: Helpers

    static func keys(_ path: String, _ values: [Any], _ times: [NSNumber], _ duration: CFTimeInterval,
                     begin: CFTimeInterval? = nil) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: path)
        a.values = values
        a.keyTimes = times
        a.duration = duration
        if let begin {
            a.beginTime = begin
            a.fillMode = .both
            a.isRemovedOnCompletion = false
        }
        return a
    }

    static func group(_ anims: [CAAnimation], duration: CFTimeInterval, begin: CFTimeInterval,
                      timing: CAMediaTimingFunctionName = .linear, function: CAMediaTimingFunction? = nil) -> CAAnimationGroup {
        let g = CAAnimationGroup()
        g.animations = anims
        g.duration = duration
        g.beginTime = begin
        g.timingFunction = function ?? CAMediaTimingFunction(name: timing)
        g.fillMode = .both
        g.isRemovedOnCompletion = false
        return g
    }

    static func glow(diameter d: CGFloat, color: CGColor, at p: CGPoint, scale: CGFloat) -> CAGradientLayer {
        let g = CAGradientLayer()
        g.type = .radial
        g.colors = [color, color.copy(alpha: color.alpha * 0.5)!, color.copy(alpha: 0)!]
        g.locations = [0, 0.35, 1]
        g.startPoint = CGPoint(x: 0.5, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 1)
        g.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        g.position = p
        g.contentsScale = scale
        g.opacity = 0
        return g
    }

    static func circle(radius r: CGFloat, at p: CGPoint, scale: CGFloat) -> CAShapeLayer {
        let c = CAShapeLayer()
        c.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        c.position = p
        c.fillColor = nil
        c.contentsScale = scale
        return c
    }

    /// A faint dark edge so light effects still read on white backgrounds
    static func contrast(_ l: CALayer) {
        l.shadowColor = CGColor(gray: 0, alpha: 1)
        l.shadowOpacity = 0.22
        l.shadowRadius = 1.2
        l.shadowOffset = .zero
    }

    static func sparkle(size: CGFloat, color: CGColor, scale: CGFloat) -> CAShapeLayer {
        let s = CAShapeLayer()
        let r = size / 2, k = r * 0.25
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: k, y: k))
        p.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: k, y: -k))
        p.addQuadCurve(to: CGPoint(x: -r, y: 0), control: CGPoint(x: -k, y: -k))
        p.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: -k, y: k))
        s.path = p
        s.fillColor = color
        s.contentsScale = scale
        s.shadowRadius = 1
        s.shadowOffset = .zero
        return s
    }
}
