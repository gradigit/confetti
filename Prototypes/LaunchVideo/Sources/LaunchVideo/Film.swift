import AppKit
import QuartzCore
@testable import ConfettiKit

let W: CGFloat = 1920, H: CGFloat = 1080

/// The timeline: layers built up front, per-frame updates for the motion graphics, and timed events
/// (seeked to their exact time) for the real effects.
final class Film {
    let S: CGFloat
    let r: Renderer
    let stage = CALayer()
    let duration: Double = 30
    private var events: [(t: Double, n: Int, f: () -> Void)] = []
    private var counter = 0
    private var updates: [(Double) -> Void] = []
    var fx: Effects { Effects(film: self) }

    init(scale: CGFloat) {
        S = scale
        r = Renderer(pixels: CGSize(width: W * scale, height: H * scale))
        quiet {
            stage.anchorPoint = .zero
            stage.position = .zero
            stage.bounds = CGRect(x: 0, y: 0, width: W, height: H)
            stage.transform = CATransform3DMakeScale(scale, scale, 1)
            stage.masksToBounds = true
            r.root.addSublayer(stage)
        }
    }

    func at(_ t: Double, _ f: @escaping () -> Void) {
        counter += 1
        let i = events.firstIndex { $0.t > t } ?? events.count
        events.insert((t, counter, f), at: i)
    }
    func every(_ f: @escaping (Double) -> Void) { updates.append(f) }

    func run(fps: Double, until end: Double? = nil, frame: (Int, Double) -> Void) {
        let n = Int(((end ?? duration) * fps).rounded())
        for i in 0..<n {
            let t = Double(i) / fps
            while let e = events.first, e.t <= t {
                events.removeFirst()
                r.seek(e.t)
                quiet { e.f() }
            }
            r.seek(t)
            quiet { for u in updates { u(t) } }
            frame(i, t)
        }
    }

    /// A full-frame container whose sublayers live in world coordinates under a camera.
    func world(_ cam: Camera, in parent: CALayer) -> CALayer {
        let w = CALayer()
        w.anchorPoint = .zero
        w.position = .zero
        w.bounds = CGRect(x: 0, y: 0, width: W, height: H)
        parent.addSublayer(w)
        every { t in w.transform = cam.transform(t) }
        return w
    }

    func add(_ l: CALayer, to parent: CALayer, at p: CGPoint) {
        l.position = p
        parent.addSublayer(l)
    }

    // MARK: - Build

    func build() {
        let k = S                       // texture scale for things at zoom ≤ 1
        // Backdrop: dark, with slow colour glows
        let bg = CALayer()
        bg.frame = stage.bounds
        bg.contents = gradientImage(size: CGSize(width: W, height: H), scale: 1,
                                    base: [rgb(0.035, 0.035, 0.06), rgb(0.05, 0.04, 0.085)],
                                    glows: [(0.15, 0.85, 0.5, rgb(0.42, 0.2, 0.75, 0.22)),
                                            (0.9, 0.15, 0.55, rgb(0.1, 0.45, 0.65, 0.16))])
        stage.addSublayer(bg)
        let glowA = radialGlow(rgb(1.0, 0.45, 0.35, 0.10), diameter: 1500)
        let glowB = radialGlow(rgb(0.35, 0.5, 1.0, 0.10), diameter: 1700)
        stage.addSublayer(glowA)
        stage.addSublayer(glowB)
        every { t in
            glowA.position = CGPoint(x: 1300 + 160 * sin(t * 0.21), y: 760 + 90 * cos(t * 0.17))
            glowB.position = CGPoint(x: 520 + 180 * cos(t * 0.15), y: 300 + 110 * sin(t * 0.19))
        }

        let overlay = CALayer()        // titles, in frame space
        let cover = CALayer()          // fade from / to black
        buildCursorStage(k: k, overlay: overlay)
        buildDesk(k: k, overlay: overlay)
        buildDisplays(k: k, overlay: overlay)

        overlay.frame = stage.bounds
        stage.addSublayer(overlay)

        let grain = CALayer()
        grain.frame = stage.bounds
        grain.opacity = 0.045
        grain.magnificationFilter = .nearest
        let noise = noiseImages(count: 4, size: CGSize(width: W, height: H))
        stage.addSublayer(grain)
        cover.frame = stage.bounds
        cover.backgroundColor = black(1)
        stage.addSublayer(cover)
        var frameNo = 0
        every { t in
            frameNo += 1
            grain.contents = noise[(frameNo / 2) % noise.count]
            cover.opacity = Float(1 - easeOut(prog(t, 0, 0.5)) + easeInOut(prog(t, 29.45, 0.55)))
        }
    }

    // MARK: - Scene 3: Claude Code on a Mac

    private func buildDesk(k: CGFloat, overlay: CALayer) {
        // Henry's MacBook screen as measured (1710 pt wide, 37.5 pt top inset, 208 pt notch), cut to 16:9
        let screen = CGSize(width: 1710, height: 962)
        let fill = W / screen.width      // zoom at which the screen fills the frame
        let mid = CGPoint(x: screen.width / 2, y: screen.height / 2)
        let cam = Camera(frame: CGSize(width: W, height: H), zoom: 0.87, focus: mid)
        cam.move(zoom: fill, focus: mid, at: 10.35, dur: 1.05, ease: easeInOut5)
        cam.move(zoom: 1.5, focus: CGPoint(x: 900, y: 640), at: 12.3, dur: 1.0)
        cam.move(zoom: fill, focus: CGPoint(x: 855, y: 500), at: 14.2, dur: 0.9)
        cam.move(zoom: 1.45, focus: CGPoint(x: 900, y: 650), at: 15.0, dur: 0.75)
        cam.move(zoom: 1.75, focus: CGPoint(x: 870, y: 760), at: 16.55, dur: 1.0)
        cam.move(zoom: fill, focus: CGPoint(x: 855, y: 470), at: 17.82, dur: 0.85)
        cam.move(zoom: 0.9, focus: mid, at: 19.4, dur: 0.7, ease: easeIn)

        let holder = CALayer()
        holder.frame = stage.bounds
        stage.addSublayer(holder)
        every { t in holder.opacity = Float(window(t, 10.35, 19.55, fadeIn: 0.5, fadeOut: 0.45)) }
        let world = self.world(cam, in: holder)
        let tk: CGFloat = 1.9 * S       // text/texture scale at up to 1.75× zoom

        let shadow = roundedBox(CGRect(origin: .zero, size: screen), radius: 18, fill: black(1))
        shadow.shadowColor = black(1)
        shadow.shadowOpacity = 0.6
        shadow.shadowRadius = 60
        shadow.shadowOffset = CGSize(width: 0, height: -20)
        world.addSublayer(shadow)
        let desk = CALayer()
        desk.frame = CGRect(origin: .zero, size: screen)
        desk.cornerRadius = 18
        desk.masksToBounds = true
        world.addSublayer(desk)

        let wall = CALayer()
        wall.frame = desk.bounds
        let wallScale: CGFloat = 2
        let wallImage = gradientImage(size: screen, scale: wallScale,
                                      base: [rgb(0.06, 0.07, 0.17), rgb(0.15, 0.08, 0.25)],
                                      glows: [(0.15, 0.25, 0.55, rgb(0.95, 0.35, 0.45, 0.42)),
                                              (0.85, 0.8, 0.5, rgb(0.3, 0.45, 1.0, 0.42)),
                                              (0.7, 0.12, 0.4, rgb(1.0, 0.65, 0.3, 0.32))])
        wall.contents = wallImage
        desk.addSublayer(wall)

        // Menu bar + notch
        let top: CGFloat = 37.5, notchW: CGFloat = 208
        let bar = CALayer()
        bar.frame = CGRect(x: 0, y: screen.height - top, width: screen.width, height: top)
        bar.backgroundColor = black(0.06)
        desk.addSublayer(bar)
        var x: CGFloat = 22
        for (i, item) in ["Terminal", "Shell", "Edit", "View", "Window", "Help"].enumerated() {
            let l = textLayer(item, font: Fonts.sans(13.5, i == 0 ? .bold : .medium), color: white(0.92), scale: tk)
            l.position = CGPoint(x: x + l.bounds.width / 2, y: top / 2)
            bar.addSublayer(l)
            x += l.bounds.width + 4
        }
        let clock = textLayer("Tue 9:41 AM", font: Fonts.sans(13.5, .medium), color: white(0.92), scale: tk)
        clock.position = CGPoint(x: screen.width - 16 - clock.bounds.width / 2, y: top / 2)
        bar.addSublayer(clock)
        let notch = roundedBox(CGRect(x: (screen.width - notchW) / 2, y: screen.height - top, width: notchW, height: top),
                               radius: 9, fill: black(1))
        notch.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        desk.addSublayer(notch)

        // Terminal window with a Claude Code session
        let tf = CGRect(x: 238, y: 123, width: 1234, height: 684)
        let term = roundedBox(tf, radius: 12, fill: rgb(0.08, 0.08, 0.095, 0.98), border: white(0.13))
        term.shadowColor = black(1)
        term.shadowOpacity = 0.5
        term.shadowRadius = 30
        term.shadowOffset = CGSize(width: 0, height: -14)
        desk.addSublayer(term)
        windowChrome(term, title: "confetti — claude", dark: true, tk: tk)
        let lines: [(String, CGColor, NSFont.Weight)] = [
            ("> polish the release notes, then run the tests", white(0.95), .semibold),
            ("", white(0), .regular),
            ("⏺ Update(CHANGELOG.md)", white(0.86), .regular),
            ("  ⎿  Added 14 lines", white(0.45), .regular),
            ("⏺ Bash(swift test)", white(0.86), .regular),
            ("  ⎿  Executed 62 tests, with 0 failures", white(0.45), .regular),
            ("", white(0), .regular),
            ("✻ Done. Release notes are ready for v1.5.0.", rgb(0.56, 0.93, 0.64), .semibold),
            ("", white(0), .regular),
            ("⏺ One more thing: ship it as v1.5.0?", rgb(0.99, 0.82, 0.5), .semibold),
            ("  ❯ 1. Yes, tag and release", white(0.95), .semibold),
            ("    2. Not yet", white(0.45), .regular),
        ]
        let times: [Double] = [10.75, 0, 11.7, 11.82, 12.0, 12.12, 0, 12.38, 0, 15.3, 15.38, 15.44]
        for (i, line) in lines.enumerated() where !line.0.isEmpty {
            let ti = renderText(line.0, font: Fonts.mono(17, line.2), color: line.1, scale: tk)
            let l = CALayer()
            l.contents = ti.image
            l.contentsScale = tk
            l.anchorPoint = CGPoint(x: 0, y: 0)
            l.bounds = CGRect(origin: .zero, size: ti.size)
            l.position = CGPoint(x: 30 - ti.pad, y: tf.height - 80 - CGFloat(i) * 33 - ti.pad - ti.descent)
            term.addSublayer(l)
            let start = times[i]
            if i == 0 {
                // typed: reveal left to right in whole characters
                let mask = CALayer()
                mask.backgroundColor = black(1)
                mask.anchorPoint = .zero
                mask.position = .zero
                l.mask = mask
                let charW = ti.advance / CGFloat(line.0.count)
                every { t in
                    let n = CGFloat(Int(clamp01((t - start) / 0.75) * Double(line.0.count)))
                    mask.bounds = CGRect(x: 0, y: 0, width: ti.pad + n * charW, height: ti.size.height)
                }
            } else {
                every { t in l.opacity = t >= start ? 1 : 0 }
            }
        }
        // Blinking block cursor after the prompt while it types
        let caret = CALayer()
        caret.backgroundColor = white(0.85)
        caret.bounds = CGRect(x: 0, y: 0, width: 10, height: 20)
        term.addSublayer(caret)
        let charW = renderText("x", font: Fonts.mono(17, .semibold), color: white(1), scale: 1).advance
        every { t in
            let n = CGFloat(Int(clamp01((t - 10.75) / 0.75) * 46))
            caret.position = CGPoint(x: 30 + n * charW + 6, y: tf.height - 80 + 9)
            caret.opacity = (t > 10.5 && t < 11.65 && Int(t * 2.5) % 2 == 0) || (t >= 10.75 && t < 11.5) ? 1 : 0
        }

        // Another app, where you went while Claude worked
        let of = CGRect(x: 604, y: 184, width: 962, height: 574)
        let other = roundedBox(of, radius: 12, fill: rgb(0.15, 0.15, 0.175), border: white(0.12))
        other.shadowColor = black(1)
        other.shadowOpacity = 0.45
        other.shadowRadius = 34
        other.shadowOffset = CGSize(width: 0, height: -16)
        desk.addSublayer(other)
        windowChrome(other, title: "Release checklist", dark: true, tk: tk)
        let bars: [(CGFloat, CGFloat, CGFloat, CGColor)] = [
            (52, 480, 26, white(0.82)), (52, 400, 12, white(0.3)), (52, 750, 12, white(0.16)), (52, 690, 12, white(0.16)),
            (52, 815, 12, white(0.16)), (52, 450, 12, white(0.16)),
        ]
        var y = of.height - 86
        for (i, b) in bars.enumerated() {
            let l = roundedBox(CGRect(x: b.0, y: y, width: b.1, height: b.2), radius: b.2 / 2, fill: b.3)
            other.addSublayer(l)
            y -= (i == 0 ? 56 : 34)
        }
        let code = roundedBox(CGRect(x: 52, y: 84, width: of.width - 104, height: 160), radius: 12, fill: black(0.28))
        other.addSublayer(code)
        for i in 0..<4 {
            code.addSublayer(roundedBox(CGRect(x: 28, y: 116 - CGFloat(i) * 30, width: [350, 510, 300, 400][i], height: 12),
                                        radius: 6, fill: [rgb(0.45, 0.6, 1, 0.6), white(0.22), rgb(1, 0.5, 0.6, 0.55), white(0.22)][i]))
        }

        let fxLayer = CALayer()
        fxLayer.frame = desk.bounds
        desk.addSublayer(fxLayer)
        let toasts = CALayer()
        toasts.frame = desk.bounds
        desk.addSublayer(toasts)

        let cursor = Cursor(at: CGPoint(x: 1349, y: 240), size: Cursor.real, scale: tk)
        desk.addSublayer(cursor.layer)
        every { t in cursor.update(t) }
        cursor.show(10.6, until: 19.6)
        let tipDone = CGPoint(x: 1229, y: 329)
        cursor.move(to: tipDone, at: 11.0, dur: 0.9)

        every { t in
            other.zPosition = t >= 14.25 ? 2 : 0
            term.zPosition = t >= 17.72 ? 3 : 1
            fxLayer.zPosition = 10
            toasts.zPosition = 11
            cursor.layer.zPosition = 12
            let inP = easeOut5(prog(t, 14.25, 0.55))
            other.opacity = Float(inP)
            other.setAffineTransform(CGAffineTransform(translationX: 0, y: (1 - CGFloat(inP)) * -24))
            // focus: the terminal comes forward with a glow
            let f = easeOut(prog(t, 17.72, 0.25)) * (1 - easeInOut(prog(t, 18.3, 0.9)))
            term.borderColor = CGColor(srgbRed: mix(1, 0.53, f), green: mix(1, 0.78, f), blue: 1, alpha: mix(0.13, 0.85, f))
            term.borderWidth = mix(1, 2, f)
            let s = t >= 17.72 ? 1 - 0.012 * (1 - spring(t - 17.72, freq: 2.4, damping: 0.5)) : 1
            term.setAffineTransform(CGAffineTransform(scaleX: s, y: s))
        }

        // Done: a pop at the cursor and the toast from the notch
        var doneToast: IslandView?
        at(12.5) { [unowned self] in self.fx.pop(.party, aim: 99, at: tipDone, in: fxLayer, scale: tk) }
        at(12.56) { [unowned self] in
            doneToast = self.fx.toast(.done, title: "Claude finished", subtitle: "confetti — Release notes are ready for v1.5.0.",
                                      screen: screen, notch: notchW, top: top, in: toasts, scale: tk,
                                      wallpaper: (wallImage, wallScale))
        }
        at(14.35) { doneToast?.animateOut {} }

        // Waiting: snow from the cursor and the question; click it to go back
        let tipAsk = CGPoint(x: 935, y: 401)
        cursor.move(to: tipAsk, at: 14.15, dur: 0.7)
        var askToast: IslandView?
        at(15.3) { [unowned self] in self.fx.flurry(at: tipAsk, in: fxLayer, scale: tk) }
        at(15.36) { [unowned self] in
            askToast = self.fx.toast(.waiting, title: "Claude has a question", subtitle: "confetti — One more thing: ship it as v1.5.0?",
                                     screen: screen, notch: notchW, top: top, in: toasts, scale: tk,
                                     wallpaper: (wallImage, wallScale))
        }
        let tipToast = CGPoint(x: 905, y: 893)
        cursor.move(to: tipToast, at: 16.75, dur: 0.78)
        cursor.click(at: 17.62)
        at(17.68) { askToast?.animateOut {} }

        // Captions
        caption("When Claude finishes: a pop, and a toast from the notch.", from: 11.05, to: 14.05, overlay: overlay, k: k)
        caption("When it needs you: a little snow, and the question up top.", from: 14.6, to: 17.55, overlay: overlay, k: k)
        caption("Click it to jump straight back to that session.", from: 17.8, to: 19.4, overlay: overlay, k: k)
    }

    private func windowChrome(_ w: CALayer, title: String, dark: Bool, tk: CGFloat) {
        let h = w.bounds.height
        for (i, c) in [rgb(1, 0.37, 0.34), rgb(1, 0.74, 0.18), rgb(0.16, 0.79, 0.26)].enumerated() {
            let d = roundedBox(CGRect(x: 16 + CGFloat(i) * 20, y: h - 24, width: 12, height: 12), radius: 6, fill: c)
            w.addSublayer(d)
        }
        let tl = textLayer(title, font: Fonts.sans(13, .semibold), color: dark ? white(0.5) : black(0.5), scale: tk)
        tl.position = CGPoint(x: w.bounds.midX, y: h - 18)
        w.addSublayer(tl)
        let rule = CALayer()
        rule.frame = CGRect(x: 0, y: h - 36, width: w.bounds.width, height: 1)
        rule.backgroundColor = dark ? white(0.07) : black(0.07)
        w.addSublayer(rule)
    }

    private func caption(_ s: String, from: Double, to: Double, overlay: CALayer, k: CGFloat) {
        let ti = renderText(s, font: Fonts.sans(34, .semibold), color: white(0.96), scale: 1.5 * k)
        let pill = roundedBox(CGRect(x: 0, y: 0, width: ti.advance + 64, height: 76), radius: 38,
                              fill: rgb(0.05, 0.05, 0.07, 0.96), border: white(0.14), borderWidth: 1.5)
        pill.shadowColor = black(1)
        pill.shadowOpacity = 0.4
        pill.shadowRadius = 24
        let t = CALayer()
        t.contents = ti.image
        t.contentsScale = 1.5 * k
        t.bounds = CGRect(origin: .zero, size: ti.size)
        t.position = CGPoint(x: pill.bounds.midX, y: pill.bounds.midY + 1)
        pill.addSublayer(t)
        add(pill, to: overlay, at: CGPoint(x: 960, y: 96))
        every { t in
            let p = easeOut5(prog(t, from, 0.6)), q = easeInOut(prog(t, to, 0.35))
            pill.opacity = Float(p * (1 - q))
            let s = mix(0.94, 1, p)
            pill.setAffineTransform(CGAffineTransform(translationX: 0, y: (1 - CGFloat(p)) * -16 + CGFloat(q) * 10).scaledBy(x: s, y: s))
        }
    }

}
