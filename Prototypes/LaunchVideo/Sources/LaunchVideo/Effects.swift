import AppKit
import QuartzCore
@testable import ConfettiKit

/// The real ConfettiKit effects, added to a layer of the film instead of an overlay window. Same
/// parameters as `ConfettiController`; the burst windows are closed by timeline events.
struct Effects {
    let film: Film
    var map: TimeMap? = nil

    /// Film time of a moment on the effect layer's own clock.
    private func filmTime(_ local: Double) -> Double { map?.film(local) ?? local }

    /// `confetti -p pop`: burst + tip effects from the cursor hotspot. `scale` = texture scale.
    func pop(_ style: PopStyle, aim: Float, at tip: CGPoint, in layer: CALayer, scale: CGFloat) {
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
        layer.addSublayer(e)
        PopEffects.add(look, at: tip, to: layer, colors: params.colors, scale: scale)
        film.at(filmTime(now + 0.08)) { e.birthRate = 0 }
        film.at(filmTime(now + 4.5)) { e.removeFromSuperlayer() }
    }

    /// `confetti -p flurry`: the little snow cannon.
    func flurry(at tip: CGPoint, in layer: CALayer, scale: CGFloat) {
        let e = FlurryEffect.makeCannon(at: tip, in: layer.bounds, scale: scale)
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        e.beginTime = now
        layer.addSublayer(e)
        FlurryEffect.addPuff(at: tip, to: layer, scale: scale)
        film.at(filmTime(now + 0.08)) { e.birthRate = 0 }
        film.at(filmTime(now + 6)) { e.removeFromSuperlayer() }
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
            film.at(filmTime(now + burst)) { e.birthRate = 0 }
        }
    }

    /// The notch toast on a drawn screen of `screen` size (origin 0, y up). Returns the view so the
    /// film can dismiss it later.
    func toast(_ kind: IslandToast.Kind, title: String, subtitle: String, screen: CGSize, notch: CGFloat,
               top: CGFloat, in parent: CALayer, scale: CGFloat) -> IslandView {
        let g = IslandGeometry(frame: CGRect(origin: .zero, size: screen), topInset: top, notchWidth: notch,
                               menuBar: top, hasSubtitle: true)
        let v = IslandView(frame: CGRect(origin: .zero, size: g.windowFrame.size), kind: kind, title: title,
                           subtitle: subtitle, geometry: g, scale: scale)
        let l = v.layer!
        l.frame = g.windowFrame
        parent.addSublayer(l)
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
