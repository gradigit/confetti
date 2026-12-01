import AppKit
import QuartzCore
@testable import ConfettiKit

// Scenes 1, 2 and 5: the cursor stage (cold open, the three pop styles, the end card)
extension Film {

    func buildCursorStage(k: CGFloat, overlay: CALayer) {
        let cam = Camera(frame: CGSize(width: W, height: H), zoom: 2.6, focus: CGPoint(x: 960, y: 430))
        cam.move(zoom: 2.72, focus: CGPoint(x: 960, y: 440), at: 0, dur: 1.3, ease: { $0 })
        cam.move(zoom: 1.3, focus: CGPoint(x: 960, y: 470), at: 1.3, dur: 1.5, ease: easeInOut5)
        let clock = TimeMap()
        let holder = CALayer()
        holder.frame = stage.bounds
        stage.addSublayer(holder)
        every { t in holder.opacity = Float(window(t, -1, 10.35, fadeOut: 0.45) + window(t, 24.55, nil, fadeIn: 0.45)) }
        let world = self.world(cam, in: holder)
        every { t in world.timeOffset = clock.local(t) - t }
        let fxLayer = CALayer()
        fxLayer.frame = world.bounds
        world.addSublayer(fxLayer)
        let tex: CGFloat = 2.8 * S      // particles seen at up to 2.7× zoom
        var fx = self.fx
        fx.map = clock

        let cursor = Cursor(at: CGPoint(x: 1050, y: 230), size: Cursor.real, scale: 2.8 * S)
        world.addSublayer(cursor.layer)
        every { t in cursor.update(t) }
        cursor.show(0.12, until: 10.4)
        cursor.show(26.0, until: 29.4)

        func shot(_ t: Double, _ style: PopStyle, aim: Float, tip: CGPoint, slow: Double? = nil) {
            if let slow { clock.slow(at: t - 0.04, speed: 0.25, hold: slow) }
            at(t) { fx.pop(style, aim: aim, at: tip, in: fxLayer, scale: tex) }
        }

        // 1 · Cold open: close on the cursor, a click, a slow-motion pop, pull back to the name
        let tip0 = CGPoint(x: 960, y: 300)
        cursor.move(to: tip0, at: 0.15, dur: 0.65)
        shot(0.92, .party, aim: 96, tip: tip0)

        let (name, dot) = wordmark(size: 184, scale: 2.4 * k)
        add(name.layer, to: overlay, at: CGPoint(x: 960, y: 650))
        every { t in self.animateWordmark(name, dot, t, start: 1.75, end: 3.0) }
        let sub = Pieces("Little celebrations for your Mac and Claude Code.", font: Fonts.sans(44, .medium),
                         color: white(0.7), kern: -0.3, scale: 1.5 * k)
        add(sub.layer, to: overlay, at: CGPoint(x: 960, y: 515))
        every { t in sub.animate(t, start: 2.2, end: 3.0, stagger: 0.035) }

        // 2 · "Pops right from your cursor": push in on each style, slow-motion at the tip
        let head = Pieces("Pops right from your cursor.", font: Fonts.sans(92, .bold), color: white(1), kern: -1.6, scale: 1.5 * k)
        overlay.addSublayer(head.layer)
        let hw = head.width
        every { t in
            head.animate(t, start: 3.05, end: 10.1, stagger: 0.05)
            let p = easeInOut5(prog(t, 4.0, 0.7))
            let s = mix(1, 0.46, p)
            head.layer.position = mix(CGPoint(x: 960, y: 610), CGPoint(x: 64 + hw * 0.46 / 2, y: 1010), p)
            head.layer.transform = CATransform3DMakeScale(s, s, 1)
        }
        let cmd = commandPill("confetti -p pop", size: 30, k: k)
        add(cmd, to: overlay, at: CGPoint(x: 960, y: 500))
        every { t in
            let p = easeOut5(prog(t, 3.35, 0.6)) * (1 - easeInOut(prog(t, 3.95, 0.3)))
            cmd.opacity = Float(p)
            cmd.setAffineTransform(CGAffineTransform(translationX: 0, y: (1 - CGFloat(p)) * -16))
        }

        let shots: [(PopStyle, CGFloat, Float, String, String, String)] = [
            (.party, 600, 103, "01", "Party", "flash · pop lines · smoke"),
            (.glint, 960, 85, "02", "Glint", "bloom · ring · glitter"),
            (.streak, 1320, 75, "03", "Streak", "bright core · speed lines"),
        ]
        let fires = [4.25, 6.0, 7.75]
        for (i, s) in shots.enumerated() {
            let tip = CGPoint(x: s.1, y: 300)
            let fire = fires[i]
            cursor.move(to: tip, at: fire - (i == 0 ? 1.15 : 0.85), dur: i == 0 ? 0.9 : 0.68)
            cam.move(zoom: 2.25, focus: CGPoint(x: s.1, y: 450), at: fire - (i == 0 ? 0.95 : 0.88), dur: i == 0 ? 0.85 : 0.72)
            shot(fire, s.0, aim: s.2, tip: tip, slow: 0.62)
            let end = i < 2 ? fires[i + 1] - 0.55 : 8.55
            let num = Pieces(s.3, font: Fonts.mono(28, .semibold), color: rgb(1, 0.72, 0.4), scale: 1.5 * k)
            let big = Pieces(s.4, font: Fonts.rounded(96, .bold), color: white(1), kern: -1.5, scale: 1.5 * k)
            let note = Pieces(s.5, font: Fonts.mono(28, .regular), color: white(0.6), scale: 1.5 * k)
            add(num.layer, to: overlay, at: CGPoint(x: 112 + num.width / 2, y: 292))
            add(big.layer, to: overlay, at: CGPoint(x: 108 + big.width / 2, y: 214))
            add(note.layer, to: overlay, at: CGPoint(x: 112 + note.width / 2, y: 136))
            every { t in
                num.animate(t, start: fire + 0.05, end: end, stagger: 0, rise: 20)
                big.animate(t, start: fire + 0.1, end: end, stagger: 0.03, rise: 36)
                note.animate(t, start: fire + 0.22, end: end, stagger: 0.02, rise: 18)
            }
        }
        // Rapid fire, wide and in real time
        cam.move(zoom: 1.3, focus: CGPoint(x: 960, y: 470), at: 8.5, dur: 0.85)
        let center = CGPoint(x: 960, y: 300)
        cursor.move(to: center, at: 8.45, dur: 0.7)
        shot(9.3, .party, aim: 66, tip: center)
        shot(9.72, .glint, aim: 116, tip: center)
        shot(10.12, .streak, aim: 92, tip: center)
        let rapid = Pieces("A new upward angle, every time.", font: Fonts.sans(52, .bold), color: white(1), kern: -0.8, scale: 1.5 * k)
        add(rapid.layer, to: overlay, at: CGPoint(x: 960, y: 150))
        every { t in rapid.animate(t, start: 8.85, end: 10.2, stagger: 0.04) }
        let slowTag = commandPill("4× slower", size: 24, k: k)
        let realTag = commandPill("real speed", size: 24, k: k)
        for tag in [slowTag, realTag] {
            add(tag, to: overlay, at: CGPoint(x: W - 64 - tag.bounds.width / 2, y: 1012))
        }
        every { t in
            let slow = t > 3 && t < 8.6 ? clamp01((1 - clock.speed(t)) / 0.6) : 0
            slowTag.opacity = Float(easeInOut(slow))
            realTag.opacity = Float(window(t, 8.9, 10.15, fadeIn: 0.3, fadeOut: 0.3))
        }

        // 5 · End card
        cam.cut(zoom: 1, focus: CGPoint(x: 960, y: 540), at: 24.0)
        cam.move(zoom: 1.04, focus: CGPoint(x: 960, y: 548), at: 24.6, dur: 5.4, ease: { $0 })
        let (name2, dot2) = wordmark(size: 184, scale: 1.6 * k)
        add(name2.layer, to: overlay, at: CGPoint(x: 960, y: 668))
        every { t in self.animateWordmark(name2, dot2, t, start: 24.85, end: nil) }
        let tag = Pieces("Little celebrations for your Mac and Claude Code.", font: Fonts.sans(44, .medium),
                         color: white(0.7), kern: -0.3, scale: 1.5 * k)
        add(tag.layer, to: overlay, at: CGPoint(x: 960, y: 535))
        every { t in tag.animate(t, start: 25.45, stagger: 0.03) }
        let brew = commandPill("brew install gradigit/tap/confetti", size: 36, k: k, padX: 38, height: 84)
        add(brew, to: overlay, at: CGPoint(x: 960, y: 402))
        every { t in
            let p = easeOut5(prog(t, 25.85, 0.8))
            brew.opacity = Float(p)
            brew.setAffineTransform(CGAffineTransform(translationX: 0, y: (1 - CGFloat(p)) * -20))
        }
        let url = Pieces("github.com/gradigit/confetti", font: Fonts.mono(30, .medium), color: white(0.55), scale: 1.5 * k)
        add(url.layer, to: overlay, at: CGPoint(x: 960, y: 290))
        every { t in url.animate(t, start: 27.55, stagger: 0) }
        let endTip = CGPoint(x: 1185, y: 396)
        cursor.move(to: CGPoint(x: 1500, y: 140), at: 24.5, dur: 0.01)
        cursor.move(to: endTip, at: 26.05, dur: 0.9)
        shot(27.15, .party, aim: 99, tip: endTip)
    }

    /// "confettı" with a confetti piece for the dot of the i.
    func wordmark(size: CGFloat, scale: CGFloat) -> (Pieces, CALayer) {
        let font = Fonts.rounded(size, .heavy)
        let p = Pieces("confett\u{0131}", letters: true, font: font, color: white(1), kern: -size * 0.018, scale: scale)
        let d = size * 0.16
        let dot = CALayer()
        dot.bounds = CGRect(x: 0, y: 0, width: d, height: d * 0.92)
        dot.cornerRadius = d * 0.2
        dot.backgroundColor = rgb(1, 0.36, 0.46)
        let home = p.items.last!.home
        dot.position = CGPoint(x: home.x + size * 0.005, y: -font.descender + font.xHeight + size * 0.1 + d / 2)
        dot.setValue(NSValue(point: dot.position), forKey: "home")
        p.layer.addSublayer(dot)
        return (p, dot)
    }

    func animateWordmark(_ p: Pieces, _ dot: CALayer, _ t: Double, start: Double, end: Double?) {
        p.drop(t, start: start, end: end, stagger: 0.05)
        let home = (dot.value(forKey: "home") as! NSValue).pointValue
        let dt = t - (start + 0.5)
        let s = spring(dt, freq: 1.5, damping: 0.5)
        var o = clamp01(dt / 0.12)
        if let end { o *= 1 - easeInOut(prog(t, end, 0.4)) }
        dot.opacity = Float(o)
        dot.position = CGPoint(x: home.x - (1 - CGFloat(s)) * 40, y: home.y + (1 - CGFloat(s)) * 170)
        dot.transform = CATransform3DMakeRotation(0.32 + (1 - CGFloat(s)) * 5, 0, 0, 1)
    }

    func commandPill(_ s: String, size: CGFloat, k: CGFloat, padX: CGFloat = 26, height: CGFloat? = nil) -> CALayer {
        let ti = renderText(s, font: Fonts.mono(size, .medium), color: white(0.94), scale: 1.5 * k)
        let h = height ?? size * 2.1
        let box = roundedBox(CGRect(x: 0, y: 0, width: ti.advance + 2 * padX, height: h), radius: h / 2,
                             fill: white(0.08), border: white(0.18), borderWidth: 1.5)
        let t = CALayer()
        t.contents = ti.image
        t.contentsScale = 1.5 * k
        t.bounds = CGRect(origin: .zero, size: ti.size)
        // center the x-height band, not the whole line box
        t.position = CGPoint(x: box.bounds.midX, y: box.bounds.midY + (ti.size.height / 2 - ti.pad - ti.descent) - ti.ascent * 0.36)
        box.addSublayer(t)
        return box
    }
}
