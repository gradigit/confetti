import AppKit
import QuartzCore

/// A small frosted card beside the cursor saying Claude (or anything) is waiting for you.
///
/// - Never takes keyboard focus (non-activating panel); clicking it calls `onClick`.
/// - Springs in, fades out on `dismiss()`. A few flakes drift inside it.
/// - Follows the system light/dark appearance.
public final class PopupCard {

    public var onClick: (() -> Void)?
    private let panel: CardPanel
    private var dismissed = false

    public static let width: CGFloat = 330

    /// - Parameters:
    ///   - near: global screen point (y up) to sit beside, usually the cursor
    public init(title: String, message: String?, near point: CGPoint, windowLevel: WindowLevel = .statusBar) {
        let content = CardView(title: title, message: message)
        let size = content.fittingSize
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? CGRect(origin: .zero, size: size)

        // Below-right of the cursor; flip left / above when it would run off the screen
        var origin = CGPoint(x: point.x + 22, y: point.y - 20 - size.height)
        if origin.x + size.width > visible.maxX - 8 { origin.x = point.x - 22 - size.width }
        if origin.y < visible.minY + 8 { origin.y = point.y + 20 }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
        origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)

        panel = CardPanel(contentRect: CGRect(origin: origin, size: size),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = windowLevel.nsWindowLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = content
        content.onClick = { [weak self] in self?.onClick?() }
    }

    public func show() {
        guard let layer = panel.contentView?.layer else { return }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = CATransform3DConcat(CATransform3DMakeScale(0.94, 0.94, 1), CATransform3DMakeTranslation(0, 6, 0))
        spring.toValue = CATransform3DIdentity
        spring.damping = 14
        spring.stiffness = 260
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "in")
    }

    /// Fades out, then calls `completion`.
    public func dismiss(completion: (() -> Void)? = nil) {
        guard !dismissed else { completion?(); return }
        dismissed = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [panel] in
            panel.orderOut(nil)
            completion?()
        })
    }
}

private final class CardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class CardView: NSView {
    var onClick: (() -> Void)?
    private let blur = NSVisualEffectView()
    private let snow = CAEmitterLayer()
    private let radius: CGFloat = 16

    init(title: String, message: String?) {
        super.init(frame: .zero)
        wantsLayer = true

        blur.material = .popover
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.maskImage = Self.roundedMask(radius: radius)
        addSubview(blur)

        let icon = IconView()
        let titleLabel = Self.label(title, font: .systemFont(ofSize: 13, weight: .semibold), color: .labelColor, lines: 1)
        let messageLabel = message.flatMap { $0.isEmpty ? nil : Self.label($0, font: .systemFont(ofSize: 12),
                                                                          color: .secondaryLabelColor, lines: 3) }
        let hint = Self.label("Click to jump back", font: .systemFont(ofSize: 10.5, weight: .medium),
                              color: .tertiaryLabelColor, lines: 1)

        let pad: CGFloat = 14, iconSize: CGFloat = 34, gap: CGFloat = 11
        let textX = pad + iconSize + gap
        let textW = PopupCard.width - textX - pad
        func height(_ l: NSTextField, lines: Int) -> CGFloat {
            let full = l.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: textW, height: 10_000)).height ?? 16
            let line = ceil((l.font?.ascender ?? 12) - (l.font?.descender ?? -3) + (l.font?.leading ?? 0)) + 1
            return min(ceil(full), line * CGFloat(lines))
        }
        var heights: [CGFloat] = [height(titleLabel, lines: 1)]
        if let m = messageLabel {
            m.preferredMaxLayoutWidth = textW
            heights.append(height(m, lines: 3))
        }
        heights.append(height(hint, lines: 1))
        let spacing: CGFloat = 3
        let textH = heights.reduce(0, +) + spacing * CGFloat(heights.count - 1) + 4
        let height = max(pad * 2 + iconSize, pad * 2 + textH)
        frame = CGRect(x: 0, y: 0, width: PopupCard.width, height: height)
        blur.frame = bounds

        // Text, laid out top-down
        var y = height - pad
        for (label, h) in zip([titleLabel] + (messageLabel.map { [$0] } ?? []) + [hint], heights) {
            y -= h
            label.frame = CGRect(x: textX, y: y, width: textW, height: h)
            addSubview(label)
            y -= spacing
            if label === hint { label.frame.origin.y -= 4 }
        }
        icon.frame = CGRect(x: pad, y: height - pad - iconSize, width: iconSize, height: iconSize)
        addSubview(icon)

        // Hairline edge
        let edge = CAShapeLayer()
        edge.path = CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil)
        edge.fillColor = nil
        edge.strokeColor = NSColor.white.withAlphaComponent(0.22).cgColor
        edge.lineWidth = 1
        layer?.addSublayer(edge)

        // A few flakes drifting inside the card, behind the text
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let images = FlakeImages(scale: scale)
        let clip = CALayer()
        clip.frame = bounds
        clip.cornerRadius = radius
        clip.masksToBounds = true
        snow.frame = bounds
        snow.emitterShape = .line
        snow.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 4)
        snow.emitterSize = CGSize(width: bounds.width, height: 1)
        let cell = CAEmitterCell()
        cell.contents = images.dot
        cell.contentsScale = scale
        cell.scale = 2.6 / (CGFloat(images.dot.width) / scale)
        cell.scaleRange = cell.scale * 0.4
        cell.birthRate = 2.2
        cell.lifetime = 9
        cell.velocity = 9
        cell.velocityRange = 4
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = 0.4
        cell.color = CGColor(gray: 1, alpha: 0.32)
        cell.alphaRange = 0.25
        snow.emitterCells = [cell]
        snow.beginTime = CACurrentMediaTime() - 8     // already snowing when it appears
        clip.addSublayer(snow)
        layer?.insertSublayer(clip, above: blur.layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var fittingSize: NSSize { frame.size }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    private static func label(_ text: String, font: NSFont, color: NSColor, lines: Int) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = font
        l.textColor = color
        l.maximumNumberOfLines = lines
        l.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping   // truncating disables wrapping
        l.cell?.truncatesLastVisibleLine = true
        l.isSelectable = false
        l.drawsBackground = false
        l.isBordered = false
        return l
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let d = radius * 2 + 1
        let image = NSImage(size: NSSize(width: d, height: d), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// Ice-blue gradient circle with a snowflake, breathing gently
private final class IconView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        guard let layer, layer.sublayers == nil else { return }
        let g = CAGradientLayer()
        g.frame = bounds
        g.cornerRadius = bounds.width / 2
        g.colors = [CGColor(srgbRed: 0.53, green: 0.78, blue: 1, alpha: 1), CGColor(srgbRed: 0.42, green: 0.5, blue: 0.98, alpha: 1)]
        g.startPoint = CGPoint(x: 0.2, y: 1)
        g.endPoint = CGPoint(x: 0.85, y: 0)
        layer.addSublayer(g)

        let symbol = CALayer()
        let config = NSImage.SymbolConfiguration(pointSize: bounds.width * 0.5, weight: .semibold)
        if let img = NSImage(systemSymbolName: "snowflake", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
            let tinted = NSImage(size: img.size, flipped: false) { rect in
                img.draw(in: rect)
                NSColor.white.set()
                rect.fill(using: .sourceAtop)
                return true
            }
            symbol.contents = tinted
            symbol.contentsGravity = .center
            symbol.contentsScale = window?.backingScaleFactor ?? 2
        }
        symbol.frame = bounds
        layer.addSublayer(symbol)

        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 1
        breathe.toValue = 1.07
        breathe.duration = 1.4
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        g.add(breathe, forKey: "breathe")
    }
}
