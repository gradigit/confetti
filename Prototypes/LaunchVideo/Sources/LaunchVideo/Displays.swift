import AppKit
import QuartzCore
@testable import ConfettiKit

// Scene 4: the full cannons, then a pull-back to a three-display setup firing at once
extension Film {

    func buildDisplays(k: CGFloat, overlay: CALayer) {
        let cam = Camera(frame: CGSize(width: W, height: H), zoom: 1.0, focus: CGPoint(x: 960, y: 540))
        cam.move(zoom: 0.36, focus: CGPoint(x: 960, y: 610), at: 21.75, dur: 1.25, ease: easeInOut5)
        cam.move(zoom: 0.385, focus: CGPoint(x: 960, y: 600), at: 23.0, dur: 1.8, ease: { $0 })
        let holder = CALayer()
        holder.frame = stage.bounds
        stage.addSublayer(holder)
        every { t in holder.opacity = Float(window(t, 19.5, 24.4, fadeIn: 0.45, fadeOut: 0.4)) }
        let world = self.world(cam, in: holder)

        let rig = CALayer()
        rig.frame = world.bounds
        var persp = CATransform3DIdentity
        persp.m34 = -1 / 3400
        rig.sublayerTransform = persp
        world.addSublayer(rig)

        let wallImage = gradientImage(size: CGSize(width: W, height: H), scale: 0.5,
                                      base: [rgb(0.05, 0.06, 0.15), rgb(0.12, 0.07, 0.22)],
                                      glows: [(0.2, 0.3, 0.6, rgb(0.9, 0.35, 0.5, 0.38)),
                                              (0.8, 0.75, 0.55, rgb(0.3, 0.45, 1.0, 0.38))])
        func display() -> CALayer {
            let d = roundedBox(CGRect(x: 0, y: 0, width: W, height: H), radius: 30, fill: black(1),
                               border: white(0.25), borderWidth: 7)
            d.masksToBounds = true
            d.contents = wallImage
            let bar = CALayer()
            bar.frame = CGRect(x: 0, y: H - 34, width: W, height: 34)
            bar.backgroundColor = black(0.3)
            d.addSublayer(bar)
            return d
        }
        let mid = display()
        mid.frame = CGRect(x: 0, y: 0, width: W, height: H)
        let left = display()
        left.anchorPoint = CGPoint(x: 1, y: 0.5)
        left.position = CGPoint(x: -70, y: H / 2)
        left.transform = CATransform3DMakeRotation(0.52, 0, 1, 0)
        let right = display()
        right.anchorPoint = CGPoint(x: 0, y: 0.5)
        right.position = CGPoint(x: W + 70, y: H / 2)
        right.transform = CATransform3DMakeRotation(-0.52, 0, 1, 0)
        for d in [left, right, mid] { rig.addSublayer(d) }

        let fx = self.fx
        at(19.95) { fx.cannons(.intense, in: mid, scale: 1.3 * self.S) }
        at(22.55) { for d in [left, mid, right] { fx.cannons(.default, in: d, scale: 1.3 * self.S) } }

        let big = Pieces("Or go all out.", font: Fonts.sans(150, .heavy), color: white(1), kern: -3.5, scale: 1.5 * k)
        big.layer.shadowColor = black(1)
        big.layer.shadowOpacity = 0.35
        big.layer.shadowRadius = 30
        add(big.layer, to: overlay, at: CGPoint(x: 960, y: 560))
        every { t in big.animate(t, start: 20.0, end: 21.6, stagger: 0.07, rise: 44) }
        let note = commandPill("confetti -p intense", size: 32, k: k)
        add(note, to: overlay, at: CGPoint(x: 960, y: 415))
        every { t in
            let p = easeOut5(prog(t, 20.35, 0.6)) * (1 - easeInOut(prog(t, 21.5, 0.35)))
            note.opacity = Float(p)
            note.setAffineTransform(CGAffineTransform(translationX: 0, y: (1 - CGFloat(p)) * -16))
        }
        let all = Pieces("On every display at once.", font: Fonts.sans(76, .bold), color: white(1), kern: -1.2, scale: 1.5 * k)
        add(all.layer, to: overlay, at: CGPoint(x: 960, y: 168))
        every { t in all.animate(t, start: 22.6, end: 24.2, stagger: 0.05) }
    }
}
