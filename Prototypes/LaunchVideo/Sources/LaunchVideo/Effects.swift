import AppKit
import QuartzCore
@testable import ConfettiKit

/// The real ConfettiKit effects, added to a layer of the film instead of an overlay window. Same
/// parameters as `ConfettiController`; the burst windows are closed by timeline events.
struct Effects {
    let film: Film
    var map: TimeMap? = nil

    /// The app closes a burst window with a timer, and that change reaches the screen about a frame
    /// later; the offscreen renderer applies it exactly. Measured 2026-12-01 (`LaunchVideo compare`):
    /// a pop closed at 0.08 s shows ~20 pieces here but ~40 on screen; 0.10 s matches (41 vs 40).
    static let screenLag = 0.02

    /// Film time of a moment on the effect layer's own clock.
    private func filmTime(_ local: Double) -> Double { map?.film(local) ?? local }

    /// The overlay window the app opens for a pop / flurry: room around the tip, clamped to the screen
    /// (`ConfettiController.addPop` / `addFlurry`). Pieces that leave it are cut off, as in the app.
    static func window(around o: CGPoint, side: CGFloat, up: CGFloat, down: CGFloat, screen f: CGRect) -> CGRect {
        var rect = CGRect(x: o.x - side, y: o.y - down, width: 2 * side, height: up + down)
        rect.origin.x = min(max(rect.minX, f.minX), max(f.minX, f.maxX - rect.width))
        rect.origin.y = min(max(rect.minY, f.minY), max(f.minY, f.maxY - rect.height))
        return rect.intersection(f)
    }

    /// A clipping layer standing in for that window, added to `screen` (whose bounds are the display).
    private func overlayWindow(around tip: CGPoint, side: CGFloat, up: CGFloat, down: CGFloat,
                               on screen: CALayer) -> (CALayer, CGPoint) {
        let r = Effects.window(around: tip, side: side, up: up, down: down, screen: screen.bounds)
        let w = CALayer()
        w.frame = r
        w.masksToBounds = true
        screen.addSublayer(w)
        return (w, CGPoint(x: tip.x - r.minX, y: tip.y - r.minY))
    }

    /// `confetti -p pop`: burst + tip effects from the cursor hotspot, inside the app's pop window.
    /// `screen` = the layer standing for the display; `scale` = texture scale.
    func pop(_ style: PopStyle, aim: Float, at tip: CGPoint, in screen: CALayer, scale: CGFloat, seed: UInt32? = nil) {
        let r = ConfettiController.popReach
        let (layer, tip) = overlayWindow(around: tip, side: r.side, up: r.up, down: r.down, on: screen)
        var params = BurstParameters(config: .pop, angles: .default, intensity: 1, burstWindow: 0.08)
        var look = PopLook.of(style)
        look.aimDegrees = aim
        params.fixedSpeedScale = 1
        params.emissionRangeFactor = 1
        params.spreadDegrees = look.coneDegrees
        params.speedMin = look.speedMin
        params.speedMax = look.speedMax
        params.swayAmplitude = 7
        params.fadeTime = 0.6
        params.flipSpeeds = [1.7]
        let images = ParticleImageCache(maxSizeScale: CGFloat(params.sizeScale * (1 + params.sizeJitter)), screenScale: scale)
        let e = EmitterBurst.makeCannon(at: tip, aimDegrees: look.aimDegrees, in: layer.bounds,
                                        params: params, images: images, screenScale: scale)
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        e.beginTime = now
        if let seed { e.seed = seed }
        layer.addSublayer(e)
        PopEffects.add(look, at: tip, to: layer, colors: params.colors, scale: scale)
        film.at(filmTime(now + 0.08 + Effects.screenLag)) { e.birthRate = 0 }
        film.at(filmTime(now + 4.5)) { layer.removeFromSuperlayer() }
    }

    /// `confetti -p flurry`: the little snow cannon.
    func flurry(at tip: CGPoint, in screen: CALayer, scale: CGFloat) {
        let r = FlurryEffect.reach
        let (layer, tip) = overlayWindow(around: tip, side: r.side, up: r.up, down: r.down, on: screen)
        let e = FlurryEffect.makeCannon(at: tip, in: layer.bounds, scale: scale)
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        e.beginTime = now
        layer.addSublayer(e)
        FlurryEffect.addPuff(at: tip, to: layer, scale: scale)
        film.at(filmTime(now + 0.08 + Effects.screenLag)) { e.birthRate = 0 }
        film.at(filmTime(now + 6)) { layer.removeFromSuperlayer() }
    }

    /// The corner cannons of `config` (default, intense, fireworks, …) on one display-sized layer.
    func cannons(_ config: ConfettiConfig, in layer: CALayer, scale: CGFloat, burst: Double = 0.15) {
        let params = BurstParameters(config: config, angles: .default, intensity: 1, burstWindow: burst)
        let images = ParticleImageCache(maxSizeScale: CGFloat(params.sizeScale * (1 + params.sizeJitter)), screenScale: scale)
        let b = layer.bounds
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        for (x, aim) in [(CGFloat(0), params.leftAimDegrees), (b.width, params.rightAimDegrees)] {
            let e = EmitterBurst.makeCannon(at: CGPoint(x: x, y: -10), aimDegrees: aim, in: b,
                                            params: params, images: images, screenScale: scale)
            e.beginTime = now
            layer.addSublayer(e)
            film.at(filmTime(now + burst + Effects.screenLag)) { e.birthRate = 0 }
        }
    }

    /// The notch toast on a drawn screen of `screen` size (origin 0, y up). Returns the view so the
    /// film can dismiss it later.
    func toast(_ kind: IslandToast.Kind, title: String, subtitle: String, screen: CGSize, notch: CGFloat,
               top: CGFloat, in parent: CALayer, scale: CGFloat, wallpaper: (image: CGImage, scale: CGFloat)? = nil) -> IslandView {
        let g = IslandGeometry(frame: CGRect(origin: .zero, size: screen), topInset: top, notchWidth: notch,
                               menuBar: top, hasSubtitle: true)
        let v = IslandView(frame: CGRect(origin: .zero, size: g.windowFrame.size), kind: kind, title: title,
                           subtitle: subtitle, geometry: g, scale: scale)
        let l = v.layer!
        l.frame = g.windowFrame
        parent.addSublayer(l)
        // Stand-in for the glass (a window-server effect the offscreen renderer can't draw): the
        // wallpaper under the panel, blurred, inside the toast's own material view so its animated
        // mask clips it exactly as it clips the real glass
        if let wall = wallpaper, let m = v.material.layer {
            v.material.subviews.forEach { $0.isHidden = true }
            let panel = g.end.offsetBy(dx: g.windowFrame.minX, dy: g.windowFrame.minY)
            let glass = CALayer()
            glass.frame = g.end
            glass.contents = frostedCrop(wall.image, scale: wall.scale, rect: panel)
            glass.contentsScale = wall.scale
            let sheen = CAGradientLayer()
            sheen.frame = glass.bounds
            sheen.colors = [white(0.10), white(0.03)]
            sheen.startPoint = CGPoint(x: 0.5, y: 1)
            sheen.endPoint = CGPoint(x: 0.5, y: 0)
            glass.addSublayer(sheen)
            m.addSublayer(glass)
        }
        // The inner snow was timed when the view was built, before it joined this tree
        let now = l.convertTime(CACurrentMediaTime(), from: nil)
        func fix(_ x: CALayer) {
            if let e = x as? CAEmitterLayer, e.emitterMode == .surface { e.beginTime = now - 5 }
            x.sublayers?.forEach(fix)
        }
        fix(l)
        v.animateIn()
        return v
    }
}
