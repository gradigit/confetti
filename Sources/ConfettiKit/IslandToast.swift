import AppKit
import QuartzCore

/// The menu bar expanding into a small panel: it grows down out of the notch (or the menu bar on
/// displays without one), in the system's own material (Liquid Glass on macOS 26+, the menu material
/// before), so it takes on the wallpaper's colour like the menu bar and its menus. Shows a title and
/// a one-or-two-line subtitle in the system label colours; clicking it calls `onClick`. Never takes
/// keyboard focus.
///
/// All animation is Core Animation on a few layers in one small window (render server, no
/// per-frame app work): the material is a window-server effect clipped by an animated mask.
public final class IslandToast {

    public enum Kind {
        /// Something finished: warm icon, a tiny confetti burst from the icon
        case done
        /// Waiting on you: ice-blue icon, flakes drifting inside
        case waiting
    }

    public var onClick: (() -> Void)?
    /// True while the pointer is over the toast (callers can hold off auto-dismissing)
    public private(set) var isHovered = false

    private let panel: IslandPanel
    private let view: IslandView
    private var dismissed = false

    public init(kind: Kind, title: String, subtitle: String?, near point: CGPoint,
                windowLevel: WindowLevel = .statusBar) {
        let screen = NSScreen.containing(point) ?? NSScreen.screens[0]
        let geometry = IslandGeometry(screen: screen, hasSubtitle: !(subtitle ?? "").isEmpty)
        panel = IslandPanel(contentRect: geometry.windowFrame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Above the menu bar so the island can sit in (and grow out of) the notch
        panel.level = NSWindow.Level(rawValue: max(windowLevel.nsWindowLevel.rawValue, NSWindow.Level.statusBar.rawValue) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        view = IslandView(frame: CGRect(origin: .zero, size: geometry.windowFrame.size), kind: kind,
                          title: title, subtitle: subtitle, geometry: geometry,
                          scale: screen.backingScaleFactor)
        panel.contentView = view
        view.onClick = { [weak self] in self?.onClick?() }
        view.onHover = { [weak self] in self?.isHovered = $0 }
    }

    public func show() {
        panel.orderFrontRegardless()
        view.animateIn()
    }

    /// Shrinks back into the notch / menu bar, then calls `completion`.
    public func dismiss(completion: (() -> Void)? = nil) {
        guard !dismissed else { completion?(); return }
        dismissed = true
        view.animateOut { [panel] in
            panel.orderOut(nil)
            completion?()
        }
    }
}

// MARK: - Geometry

struct IslandGeometry {
    let windowFrame: CGRect
    /// Pill frames in window coordinates
    let start: CGRect
    let end: CGRect
    let startRadius: CGFloat
    let endRadius: CGFloat
    let notched: Bool
    /// Area of `end` where content goes (below the notch on notched screens)
    let content: CGRect

    static let width: CGFloat = 400

    init(screen: NSScreen, hasSubtitle: Bool) {
        let f = screen.frame
        let top = screen.safeAreaInsets.top
        var notchW: CGFloat = 0
        if top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            notchW = f.width - l.width - r.width
        }
        self.init(frame: f, topInset: top, notchWidth: notchW,
                  menuBar: max(f.maxY - screen.visibleFrame.maxY, 0), hasSubtitle: hasSubtitle)
    }

    /// Geometry from explicit screen measurements (`notchWidth` 0 = no notch).
    init(frame f: CGRect, topInset top: CGFloat, notchWidth notchW: CGFloat, menuBar: CGFloat, hasSubtitle: Bool) {
        let contentH: CGFloat = hasSubtitle ? 60 : 46
        notched = notchW > 0
        let w = Self.width
        let margin: CGFloat = 24                     // room around the panel inside the window
        // Flush with the top edge on every display: the menu bar itself grows down into the panel.
        // It starts as the notch (or a stretch of menu bar) and the content sits below the bar.
        let bar = notched ? top : max(menuBar, 0)
        let startW = notched ? notchW : 160
        let h = bar + contentH
        windowFrame = CGRect(x: f.midX - w / 2 - margin, y: f.maxY - h - margin, width: w + 2 * margin, height: h + margin)
        end = CGRect(x: margin, y: margin, width: w, height: h)
        start = CGRect(x: margin + (w - startW) / 2, y: margin + h - bar, width: startW, height: bar)
        startRadius = notched ? 9 : 6
        endRadius = 22
        content = CGRect(x: end.minX, y: end.minY, width: w, height: contentH)
    }
}

// MARK: - Window and view

private final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Internal (not private) so offscreen renderers can host its layer, e.g. the launch-video renderer.
final class IslandView: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    /// The panel's shape, animated; it masks `material`
    private let pill = CALayer()
    private let edge = CALayer()
    private let content = CALayer()
    /// Holds the system material; offscreen renderers (the launch video) can add a stand-in layer here
    let material = NSView()
    private let geometry: IslandGeometry
    private var dark = true
    private let kind: IslandToast.Kind
    private let scale: CGFloat
    private var tracking: NSTrackingArea?

    init(frame: CGRect, kind: IslandToast.Kind, title: String, subtitle: String?, geometry: IslandGeometry, scale: CGFloat) {
        self.geometry = geometry
        self.kind = kind
        self.scale = scale
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        // The material fills the final shape; `pill` (the animated shape) masks it
        material.frame = bounds
        material.wantsLayer = true
        addSubview(material)
        let fill: NSView
        // Liquid Glass, looked up at run time: release builds use an SDK that may predate it
        if #available(macOS 26.0, *), let glassClass = NSClassFromString("NSGlassEffectView") as? NSObject.Type,
           let glass = glassClass.init() as? NSView {
            glass.frame = geometry.end
            glass.setValue(0, forKey: "cornerRadius")    // the mask gives the shape
            fill = glass
        } else {
            let v = NSVisualEffectView(frame: geometry.end)
            v.material = .menu
            v.blendingMode = .behindWindow
            v.state = .active
            fill = v
        }
        material.addSubview(fill)

        let bottomCorners: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner]   // y up
        pill.backgroundColor = CGColor(gray: 0, alpha: 1)
        pill.frame = geometry.start
        pill.cornerRadius = geometry.startRadius
        pill.maskedCorners = bottomCorners
        material.layer?.mask = pill

        edge.frame = geometry.start
        edge.cornerRadius = geometry.startRadius
        edge.maskedCorners = bottomCorners
        edge.borderColor = CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.14 : 0.1)
        edge.borderWidth = 1
        layer?.addSublayer(edge)

        // Content lives in window coordinates over the final shape, clipped to it
        content.frame = geometry.content
        content.opacity = 0
        content.masksToBounds = true
        content.cornerRadius = geometry.endRadius
        content.maskedCorners = bottomCorners
        layer?.addSublayer(content)
        // Above the material: AppKit stacks subview layers (the glass) over hand-added sublayers, and
        // anything under the glass gets blurred into it
        edge.zPosition = 10
        content.zPosition = 11
        buildContent(title: title, subtitle: subtitle)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Content

    private func buildContent(title: String, subtitle: String?) {
        let c = content.bounds
        let icon: CGFloat = 30
        let iconFrame = CGRect(x: 15, y: c.midY - icon / 2, width: icon, height: icon)

        let badge = CAGradientLayer()
        badge.frame = iconFrame
        badge.cornerRadius = icon / 2
        switch kind {
        case .done:
            badge.colors = [CGColor(srgbRed: 1, green: 0.45, blue: 0.55, alpha: 1), CGColor(srgbRed: 1, green: 0.72, blue: 0.3, alpha: 1)]
        case .waiting:
            badge.colors = [CGColor(srgbRed: 0.53, green: 0.78, blue: 1, alpha: 1), CGColor(srgbRed: 0.42, green: 0.5, blue: 0.98, alpha: 1)]
        }
        badge.startPoint = CGPoint(x: 0.1, y: 1)
        badge.endPoint = CGPoint(x: 0.9, y: 0)
        content.addSublayer(badge)

        let symbolName = kind == .done ? "party.popper.fill" : "snowflake"
        if let image = Self.symbol(symbolName, fallback: kind == .done ? "sparkles" : "snowflake", size: 14, scale: scale) {
            let s = CALayer()
            s.contents = image
            s.contentsScale = scale
            s.contentsGravity = .center
            s.frame = badge.bounds
            badge.addSublayer(s)
        }

        let textX = iconFrame.maxX + 12
        let textW = c.width - textX - 40
        let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
        let subFont = NSFont.systemFont(ofSize: 12)
        let titleLayer = Self.text(title, font: titleFont, color: resolved(.labelColor), scale: scale)
        // Line boxes from the real font metrics; CATextLayer draws from the top of its frame
        let titleH = ceil(titleFont.ascender - titleFont.descender)
        let subLine = ceil(subFont.ascender - subFont.descender + subFont.leading)
        if let subtitle, !subtitle.isEmpty {
            let lines = min(2, Self.lineCount(subtitle, font: subFont, width: textW))
            let subLayer = Self.text(subtitle, font: subFont, color: resolved(.secondaryLabelColor), scale: scale)
            subLayer.isWrapped = lines > 1
            let subH = subLine * CGFloat(lines)
            let gap: CGFloat = 2
            let y0 = round(c.midY - (titleH + gap + subH) / 2)
            subLayer.frame = CGRect(x: textX, y: y0, width: textW, height: subH)
            titleLayer.frame = CGRect(x: textX, y: y0 + subH + gap, width: textW, height: titleH)
            content.addSublayer(subLayer)
        } else {
            titleLayer.frame = CGRect(x: textX, y: round(c.midY - titleH / 2), width: textW, height: titleH)
        }
        content.addSublayer(titleLayer)

        if let arrow = Self.symbol("arrow.up.forward", fallback: "chevron.right", size: 11, scale: scale,
                                   color: resolved(.tertiaryLabelColor)) {
            let a = CALayer()
            a.contents = arrow
            a.contentsScale = scale
            a.contentsGravity = .center
            a.frame = CGRect(x: c.width - 34, y: c.midY - 10, width: 20, height: 20)
            content.addSublayer(a)
        }

        // Kind flourish
        switch kind {
        case .done: addConfettiBurst(from: CGPoint(x: iconFrame.midX, y: iconFrame.midY))
        case .waiting: addInnerSnow()
        }
        addShimmer()
    }

    private func addConfettiBurst(from p: CGPoint) {
        let e = CAEmitterLayer()
        e.frame = content.bounds
        e.emitterPosition = p
        e.emitterShape = .point
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(1, 0.35, 0.45), (1, 0.8, 0.25), (0.35, 0.8, 1), (0.55, 0.95, 0.5), (0.8, 0.5, 1)]
        e.emitterCells = colors.map { rgb in
            let cell = CAEmitterCell()
            cell.contents = Self.bit(scale: scale)
            cell.contentsScale = scale
            cell.color = CGColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
            cell.birthRate = 0
            cell.lifetime = 0.9
            cell.velocity = 120
            cell.velocityRange = 60
            cell.emissionLongitude = 0
            cell.emissionRange = .pi * 0.9
            cell.yAcceleration = -260
            cell.spin = 0
            cell.spinRange = 10
            cell.alphaSpeed = -1.1
            cell.scale = 1
            cell.scaleRange = 0.4
            return cell
        }
        content.addSublayer(e)
        burst = e
    }
    private var burst: CAEmitterLayer?

    private func addInnerSnow() {
        let e = CAEmitterLayer()
        e.frame = content.bounds
        e.emitterShape = .rectangle                 // born anywhere in the pill, so no dotted row at the top
        e.emitterMode = .surface
        e.emitterPosition = CGPoint(x: content.bounds.midX, y: content.bounds.midY)
        e.emitterSize = content.bounds.size
        let images = FlakeImages(scale: scale)
        let cell = CAEmitterCell()
        cell.contents = images.dot
        cell.contentsScale = scale
        cell.scale = 2.4 / (CGFloat(images.dot.width) / scale)
        cell.scaleRange = cell.scale * 0.4
        cell.birthRate = 3
        cell.lifetime = 6
        cell.velocity = 10
        cell.velocityRange = 4
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = 0.5
        cell.color = CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.35 : 0.22)
        cell.alphaRange = 0.2
        cell.alphaSpeed = -0.08
        e.emitterCells = [cell]
        e.beginTime = content.convertTime(CACurrentMediaTime(), from: nil) - 5   // already drifting
        content.insertSublayer(e, at: 0)
    }

    /// A system colour in this view's appearance (light or dark)
    private func resolved(_ color: NSColor) -> CGColor {
        var out = color.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { out = color.cgColor }
        return out
    }

    private func addShimmer() {
        let s = CAGradientLayer()
        s.frame = content.bounds
        s.colors = [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: dark ? 0.10 : 0.35), CGColor(gray: 1, alpha: 0)]
        s.locations = [0, 0.5, 1]
        s.startPoint = CGPoint(x: 0, y: 0.5)
        s.endPoint = CGPoint(x: 1, y: 0.5)
        s.opacity = 0
        content.addSublayer(s)
        shimmer = s
    }
    private var shimmer: CAGradientLayer?

    // MARK: Animation

    func animateIn() {
        let g = geometry
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pill.frame = g.end
        pill.cornerRadius = g.endRadius
        edge.frame = g.end
        edge.cornerRadius = g.endRadius
        CATransaction.commit()

        let now = edge.convertTime(CACurrentMediaTime(), from: nil)
        for (layer, from, to, fromR, toR) in [(pill, g.start, g.end, g.startRadius, g.endRadius),
                                             (edge, g.start, g.end, g.startRadius, g.endRadius)] {
            layer.add(spring("bounds.size", from: NSValue(size: from.size), to: NSValue(size: to.size), begin: now), forKey: "size")
            layer.add(spring("position", from: NSValue(point: CGPoint(x: from.midX, y: from.midY)),
                             to: NSValue(point: CGPoint(x: to.midX, y: to.midY)), begin: now), forKey: "pos")
            layer.add(spring("cornerRadius", from: fromR, to: toR, begin: now), forKey: "r")
        }
        if !g.notched {
            // No notch to grow out of: fade the first strip in
            for l in [material.layer, edge].compactMap({ $0 }) {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.18
                l.add(fade, forKey: "fade")
            }
        }

        let show = CABasicAnimation(keyPath: "opacity")
        show.fromValue = 0
        show.toValue = 1
        show.beginTime = now + 0.16
        show.duration = 0.22
        show.fillMode = .backwards
        content.opacity = 1
        content.add(show, forKey: "show")
        let lift = CABasicAnimation(keyPath: "transform.translation.y")
        lift.fromValue = 6
        lift.toValue = 0
        lift.beginTime = now + 0.16
        lift.duration = 0.32
        lift.timingFunction = CAMediaTimingFunction(name: .easeOut)
        lift.fillMode = .backwards
        content.add(lift, forKey: "lift")

        if let burst {
            burst.beginTime = now + 0.26
            let rate = CAKeyframeAnimation(keyPath: "birthRate")
            rate.values = [60, 60, 0]
            rate.keyTimes = [0, 0.5, 1]
            rate.duration = 0.12
            rate.beginTime = now + 0.26
            rate.fillMode = .forwards
            rate.isRemovedOnCompletion = false
            burst.birthRate = 0
            burst.add(rate, forKey: "pop")
        }
        if let shimmer {
            let sweep = CABasicAnimation(keyPath: "transform.translation.x")
            sweep.fromValue = -content.bounds.width
            sweep.toValue = content.bounds.width
            sweep.duration = 0.9
            sweep.beginTime = now + 0.4
            sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            let on = CAKeyframeAnimation(keyPath: "opacity")
            on.values = [0, 1, 1, 0]
            on.keyTimes = [0, 0.2, 0.8, 1]
            on.duration = 0.9
            on.beginTime = now + 0.4
            shimmer.add(sweep, forKey: "sweep")
            shimmer.add(on, forKey: "on")
        }
    }

    func animateOut(completion: @escaping () -> Void) {
        let g = geometry
        CATransaction.begin()
        CATransaction.setCompletionBlock(completion)
        let hide = CABasicAnimation(keyPath: "opacity")
        hide.fromValue = content.presentation()?.opacity ?? 1
        hide.toValue = 0
        hide.duration = 0.12
        content.opacity = 0
        content.add(hide, forKey: "hide")

        let d = 0.32
        let ease = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.75, 0)
        for (layer, to, r) in [(pill, g.start, g.startRadius), (edge, g.start, g.startRadius)] {
            for (key, from, value) in [("bounds.size", NSValue(size: layer.presentation()?.bounds.size ?? layer.bounds.size), NSValue(size: to.size)),
                                       ("position", NSValue(point: layer.presentation()?.position ?? layer.position), NSValue(point: CGPoint(x: to.midX, y: to.midY)))] {
                let a = CABasicAnimation(keyPath: key)
                a.fromValue = from
                a.toValue = value
                a.duration = d
                a.timingFunction = ease
                layer.add(a, forKey: key)
            }
            let rr = CABasicAnimation(keyPath: "cornerRadius")
            rr.toValue = r
            rr.duration = d
            layer.add(rr, forKey: "r")
            CATransaction.setDisableActions(true)
            layer.bounds.size = to.size
            layer.position = CGPoint(x: to.midX, y: to.midY)
            layer.cornerRadius = r
        }
        // Back into the notch / menu bar, then vanish
        for l in [material.layer, edge].compactMap({ $0 }) {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.beginTime = edge.convertTime(CACurrentMediaTime(), from: nil) + (g.notched ? d * 0.8 : d * 0.5)
            fade.duration = g.notched ? d * 0.3 : d * 0.5
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            l.add(fade, forKey: "fadeOut")
        }
        CATransaction.commit()
    }

    private func spring(_ key: String, from: Any, to: Any, begin: CFTimeInterval) -> CASpringAnimation {
        let s = CASpringAnimation(keyPath: key)
        s.fromValue = from
        s.toValue = to
        s.mass = 1
        s.stiffness = 320
        s.damping = 24
        s.initialVelocity = 0
        s.duration = s.settlingDuration
        s.beginTime = begin
        s.fillMode = .backwards
        return s
    }

    // MARK: Input

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        geometry.end.contains(convert(point, from: superview)) ? self : nil
    }
    override func mouseDown(with event: NSEvent) { onClick?() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(rect: geometry.end, options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }
    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) {
        onHover?(true)
        edge.borderColor = CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.3 : 0.22)
    }
    override func mouseExited(with event: NSEvent) {
        onHover?(false)
        edge.borderColor = CGColor(gray: dark ? 1 : 0, alpha: dark ? 0.14 : 0.1)
    }

    // MARK: Drawing helpers

    private static func lineCount(_ s: String, font: NSFont, width: CGFloat) -> Int {
        let r = (s as NSString).boundingRect(with: CGSize(width: width, height: 1000),
                                             options: [.usesLineFragmentOrigin], attributes: [.font: font])
        let line = font.ascender - font.descender + font.leading
        return max(1, Int((r.height / line).rounded()))
    }

    private static func text(_ s: String, font: NSFont, color: CGColor, scale: CGFloat) -> CATextLayer {
        let t = CATextLayer()
        t.string = s
        t.font = font
        t.fontSize = font.pointSize
        t.foregroundColor = color
        t.truncationMode = .end
        t.contentsScale = scale
        t.alignmentMode = .left
        return t
    }

    private static func symbol(_ name: String, fallback: String, size: CGFloat, scale: CGFloat,
                               color: CGColor = CGColor(gray: 1, alpha: 1)) -> CGImage? {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let base = (NSImage(systemSymbolName: name, accessibilityDescription: nil)
                          ?? NSImage(systemSymbolName: fallback, accessibilityDescription: nil))?.withSymbolConfiguration(config) else { return nil }
        let px = CGSize(width: ceil(base.size.width * scale), height: ceil(base.size.height * scale))
        guard let ctx = CGContext(data: nil, width: Int(px.width), height: Int(px.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        base.draw(in: CGRect(origin: .zero, size: px))
        NSGraphicsContext.restoreGraphicsState()
        ctx.setBlendMode(.sourceIn)
        ctx.setFillColor(color)
        ctx.fill(CGRect(origin: .zero, size: px))
        return ctx.makeImage()
    }

    private static func bit(scale: CGFloat) -> CGImage {
        let w = Int(5 * scale), h = Int(3 * scale)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }
}
