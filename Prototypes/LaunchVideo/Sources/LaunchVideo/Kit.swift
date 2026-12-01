import AppKit
import CoreImage
import CoreText
import QuartzCore

// MARK: - Colors

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
func white(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }
func black(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 0, green: 0, blue: 0, alpha: a) }

// MARK: - Time and easing (t in seconds)

func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }
func prog(_ t: Double, _ start: Double, _ dur: Double) -> Double { clamp01((t - start) / dur) }
func easeOut(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
func easeOut5(_ p: Double) -> Double { 1 - pow(1 - p, 5) }
func easeIn(_ p: Double) -> Double { p * p * p }
func easeInOut(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }
func easeInOut5(_ p: Double) -> Double { p < 0.5 ? 16 * pow(p, 5) : 1 - pow(-2 * p + 2, 5) / 2 }
/// Damped spring from 0 to 1 (overshoots a little); `dt` seconds since it started.
func spring(_ dt: Double, freq: Double = 1.9, damping: Double = 0.62) -> Double {
    if dt <= 0 { return 0 }
    let w = 2 * Double.pi * freq, z = damping, wd = w * sqrt(1 - z * z)
    return 1 - exp(-z * w * dt) * (cos(wd * dt) + z * w / wd * sin(wd * dt))
}
func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * CGFloat(p) }
func mix(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint { CGPoint(x: mix(a.x, b.x, p), y: mix(a.y, b.y, p)) }
/// 0 → 1 over `fadeIn` from `start`, then 1 → 0 over `fadeOut` from `end` (end nil = stays)
func window(_ t: Double, _ start: Double, _ end: Double?, fadeIn: Double = 0.35, fadeOut: Double = 0.35) -> Double {
    var v = easeOut(prog(t, start, fadeIn))
    if let end { v *= 1 - easeInOut(prog(t, end, fadeOut)) }
    return v
}

func quiet(_ body: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    body()
    CATransaction.commit()
}

// MARK: - Fonts

enum Fonts {
    static func sans(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont { NSFont.systemFont(ofSize: size, weight: weight) }
    static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let f = NSFont.systemFont(ofSize: size, weight: weight)
        guard let d = f.fontDescriptor.withDesign(.rounded) else { return f }
        return NSFont(descriptor: d, size: size) ?? f
    }
    static func mono(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont { NSFont.monospacedSystemFont(ofSize: size, weight: weight) }
}

// MARK: - Text

struct TextImage {
    let image: CGImage
    let size: CGSize        // points, padding included
    let pad: CGFloat
    let advance: CGFloat    // typographic width
    let ascent: CGFloat
    let descent: CGFloat
}

/// One line of text drawn with Core Text into an image at `scale` (crisp at any camera zoom).
func renderText(_ s: String, font: NSFont, color: CGColor, kern: CGFloat = 0, scale: CGFloat) -> TextImage {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font, .kern: kern,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
    var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
    let w = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
    let pad = ceil(font.pointSize * 0.3)
    let size = CGSize(width: ceil(w) + 2 * pad, height: ceil(asc + desc) + 2 * pad)
    let ctx = CGContext(data: nil, width: Int(ceil(size.width * scale)), height: Int(ceil(size.height * scale)),
                        bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsFontSmoothing(false)
    ctx.textPosition = CGPoint(x: pad, y: pad + desc)
    CTLineDraw(line, ctx)
    return TextImage(image: ctx.makeImage()!, size: size, pad: pad, advance: w, ascent: asc, descent: desc)
}

/// A layer showing one line of text; anchor at the center of the text box.
func textLayer(_ s: String, font: NSFont, color: CGColor, kern: CGFloat = 0, scale: CGFloat) -> CALayer {
    let ti = renderText(s, font: font, color: color, kern: kern, scale: scale)
    let l = CALayer()
    l.contents = ti.image
    l.contentsScale = scale
    l.bounds = CGRect(origin: .zero, size: ti.size)
    return l
}

/// A line split into pieces (words or letters) that animate one after another.
final class Pieces {
    let layer = CALayer()          // bounds = the text's box; anchor center
    private(set) var items: [(layer: CALayer, home: CGPoint)] = []
    let width: CGFloat
    let height: CGFloat

    init(_ text: String, letters: Bool = false, font: NSFont, color: CGColor, kern: CGFloat = 0, scale: CGFloat) {
        let parts: [String] = letters ? text.map { String($0) } : text.split(separator: " ").map(String.init)
        let space = letters ? 0 : renderText(" ", font: font, color: color, scale: 1).advance
        var x: CGFloat = 0
        var rendered: [(TextImage, CGFloat)] = []
        for (i, p) in parts.enumerated() {
            let ti = renderText(p, font: font, color: color, kern: kern, scale: scale)
            rendered.append((ti, x))
            x += ti.advance + (letters ? kern : space)
            if letters && i == parts.count - 1 { x -= kern }
        }
        width = x
        let asc = font.ascender, desc = -font.descender
        height = ceil(asc + desc)
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        for (ti, x0) in rendered {
            let l = CALayer()
            l.contents = ti.image
            l.contentsScale = scale
            l.bounds = CGRect(origin: .zero, size: ti.size)
            // Glyph origin at (x0, desc) inside the box
            let home = CGPoint(x: x0 - ti.pad + ti.size.width / 2, y: desc - (ti.pad + ti.descent) + ti.size.height / 2)
            l.position = home
            layer.addSublayer(l)
            items.append((l, home))
        }
    }

    /// Rise-and-fade in from `start` (pieces staggered), fade out at `end`.
    func animate(_ t: Double, start: Double, end: Double? = nil, stagger: Double = 0.055, dur: Double = 0.75,
                 rise: CGFloat = 30, outRise: CGFloat = 16, outDur: Double = 0.4) {
        for (i, it) in items.enumerated() {
            let p = easeOut5(prog(t, start + Double(i) * stagger, dur))
            var o = p
            var dy = (1 - CGFloat(p)) * -rise
            if let end {
                let q = easeInOut(prog(t, end + Double(i) * stagger * 0.4, outDur))
                o *= 1 - q
                dy += CGFloat(q) * outRise
            }
            it.layer.opacity = Float(o)
            it.layer.position = CGPoint(x: it.home.x, y: it.home.y + dy)
        }
    }

    /// Letters drop in like landing confetti: from above, tilted, with a spring.
    func drop(_ t: Double, start: Double, end: Double? = nil, stagger: Double = 0.045, seed: Int = 1) {
        for (i, it) in items.enumerated() {
            let dt = t - (start + Double(i) * stagger)
            let s = spring(dt, freq: 1.7, damping: 0.55)
            let tilt = CGFloat(((i * 7 + seed * 13) % 9) - 4) * 0.11
            var o = clamp01(dt / 0.18)
            if let end { o *= 1 - easeInOut(prog(t, end, 0.4)) }
            it.layer.opacity = Float(o)
            it.layer.position = CGPoint(x: it.home.x, y: it.home.y + (1 - CGFloat(s)) * 90)
            it.layer.transform = CATransform3DMakeRotation(tilt * (1 - CGFloat(s)), 0, 0, 1)
        }
    }
}

// MARK: - Cursor

/// A macOS-style arrow drawn as a vector (sharp at any zoom). `layer` sits at the hotspot.
final class Cursor {
    /// Size factor that matches the real macOS arrow (measured: ~10 × 17 pt opaque, incl. its outline)
    static let real: CGFloat = 0.82
    let layer = CALayer()
    private let shape = CAShapeLayer()
    private var moves: [(t0: Double, t1: Double, to: CGPoint)] = []
    private var clicks: [Double] = []
    private var start: CGPoint
    private var shows: [(Double, Double?)] = []

    init(at p: CGPoint, size k: CGFloat, scale: CGFloat) {
        start = p
        let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 17.2), (4.2, 13.3), (7.1, 19.6), (9.7, 18.5), (6.9, 12.3), (12.4, 12.3)]
        let path = CGMutablePath()
        path.addLines(between: pts.map { CGPoint(x: $0.0 * k, y: -$0.1 * k) })
        path.closeSubpath()
        shape.path = path
        shape.fillColor = black(1)
        shape.strokeColor = white(1)
        shape.lineWidth = 1.45 * k
        shape.lineJoin = .round
        shape.contentsScale = scale
        shape.shadowColor = black(1)
        shape.shadowOpacity = 0.45
        shape.shadowRadius = 2.2 * k
        shape.shadowOffset = CGSize(width: 0, height: -1.2 * k)
        layer.bounds = .zero
        layer.position = p
        layer.addSublayer(shape)
        layer.opacity = 0
    }

    func show(_ t: Double, until end: Double? = nil) { shows.append((t, end)) }
    func move(to p: CGPoint, at t: Double, dur: Double) { moves.append((t, t + dur, p)) }
    func click(at t: Double) { clicks.append(t) }

    func update(_ t: Double) {
        var p = start
        for m in moves where t >= m.t0 {
            let k = easeInOut(prog(t, m.t0, m.t1 - m.t0))
            p = mix(p, m.to, k)
        }
        layer.position = p
        var o = 0.0
        for (a, b) in shows { o = max(o, window(t, a, b, fadeIn: 0.25, fadeOut: 0.3)) }
        layer.opacity = Float(o)
        var s: CGFloat = 1
        for c in clicks {
            let d = t - c
            if d >= 0 && d < 0.26 { s = 1 - 0.17 * CGFloat(sin(d / 0.26 * .pi)) }
        }
        layer.transform = CATransform3DMakeScale(s, s, 1)
    }

    var position: CGPoint { layer.position }
}

// MARK: - Slow motion

/// A world's own clock: film time t → local time L(t), with speed ramps. Set as the world layer's
/// `timeOffset` (L(t) − t), so the real effects inside slow down while the camera keeps film speed.
final class TimeMap {
    private var ramps: [(a: Double, b: Double, c: Double, d: Double, speed: Double)] = []
    private var table: [Double] = []
    private let dt = 0.0005

    /// Ease into `speed` over [t, t+down], hold, ease back to 1 over `up`.
    func slow(at t: Double, speed: Double = 0.28, down: Double = 0.14, hold: Double, up: Double = 0.4) {
        ramps.append((t, t + down, t + down + hold, t + down + hold + up, speed))
        table = []
    }

    func speed(_ t: Double) -> Double {
        var s = 1.0
        for r in ramps where t > r.a && t < r.d {
            let k: Double
            if t < r.b { k = easeInOut(prog(t, r.a, r.b - r.a)) }
            else if t < r.c { k = 1 }
            else { k = 1 - easeInOut(prog(t, r.c, r.d - r.c)) }
            s = min(s, 1 - (1 - r.speed) * k)
        }
        return s
    }

    private func build() {
        let n = Int(40 / dt)
        table = [Double](repeating: 0, count: n + 1)
        for i in 1...n { table[i] = table[i - 1] + speed((Double(i) - 0.5) * dt) * dt }
    }

    func local(_ t: Double) -> Double {
        if table.isEmpty { build() }
        let x = max(0, t / dt), i = min(Int(x), table.count - 2), f = x - Double(i)
        return table[i] + (table[i + 1] - table[i]) * f
    }

    func film(_ l: Double) -> Double {
        if table.isEmpty { build() }
        var lo = 0, hi = table.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if table[mid] < l { lo = mid } else { hi = mid }
        }
        let span = table[hi] - table[lo]
        return (Double(lo) + (span > 0 ? (l - table[lo]) / span : 0)) * dt
    }
}

// MARK: - Camera

/// Keyframed zoom/pan for a full-frame layer (anchor at origin). focus = world point at frame center.
final class Camera {
    let frame: CGSize
    private var keys: [(t0: Double, t1: Double, zoom: CGFloat, focus: CGPoint, ease: (Double) -> Double)] = []
    private var zoom: CGFloat
    private var focus: CGPoint

    init(frame: CGSize, zoom: CGFloat, focus: CGPoint) {
        self.frame = frame
        self.zoom = zoom
        self.focus = focus
    }

    func move(zoom z: CGFloat, focus f: CGPoint, at t: Double, dur: Double, ease: @escaping (Double) -> Double = easeInOut) {
        keys.append((t, t + dur, z, f, ease))
    }
    func cut(zoom z: CGFloat, focus f: CGPoint, at t: Double) { keys.append((t, t, z, f, { _ in 1 })) }

    func transform(_ t: Double) -> CATransform3D {
        var z = zoom, f = focus
        for k in keys where t >= k.t0 {
            let p = k.t1 > k.t0 ? k.ease(prog(t, k.t0, k.t1 - k.t0)) : 1
            // zoom interpolates in log space so pull-backs feel even
            z = exp(mix(log(z), log(k.zoom), p))
            f = mix(f, k.focus, p)
        }
        var m = CATransform3DMakeTranslation(frame.width / 2, frame.height / 2, 0)
        m = CATransform3DScale(m, z, z, 1)
        return CATransform3DTranslate(m, -f.x, -f.y, 0)
    }
}

// MARK: - Backdrop

/// `rect` (points, y up) of an image drawn at `scale`, blurred like the system glass: what the real
/// toast's Liquid Glass shows, which the offscreen renderer can't draw (it's a window-server effect).
func frostedCrop(_ image: CGImage, scale: CGFloat, rect: CGRect, radius: CGFloat = 22) -> CGImage {
    let ci = CIImage(cgImage: image).clampedToExtent()
        .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius * scale])
        .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.15, kCIInputBrightnessKey: 0.04])
    let r = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
    return CIContext().createCGImage(ci, from: r)!
}

func radialGlow(_ color: CGColor, diameter d: CGFloat) -> CAGradientLayer {
    let g = CAGradientLayer()
    g.type = .radial
    g.colors = [color, color.copy(alpha: 0)!]
    g.startPoint = CGPoint(x: 0.5, y: 0.5)
    g.endPoint = CGPoint(x: 1, y: 1)
    g.bounds = CGRect(x: 0, y: 0, width: d, height: d)
    return g
}

/// Grey noise frames, drawn over everything at low opacity: film grain and dither against banding.
func noiseImages(count: Int, size: CGSize) -> [CGImage] {
    let w = Int(size.width), h = Int(size.height)
    return (0..<count).map { _ in
        var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, w * h) }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

func gradientImage(size: CGSize, scale: CGFloat, base: [CGColor], glows: [(CGFloat, CGFloat, CGFloat, CGColor)]) -> CGImage {
    let w = Int(size.width * scale), h = Int(size.height * scale)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let g = CGGradient(colorsSpace: sRGB, colors: base as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    for (x, y, r, c) in glows {
        let gg = CGGradient(colorsSpace: sRGB, colors: [c, c.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        let center = CGPoint(x: CGFloat(w) * x, y: CGFloat(h) * y)
        ctx.drawRadialGradient(gg, startCenter: center, startRadius: 0, endCenter: center,
                               endRadius: CGFloat(w) * r, options: [])
    }
    return ctx.makeImage()!
}

func roundedBox(_ frame: CGRect, radius: CGFloat, fill: CGColor, border: CGColor? = nil, borderWidth: CGFloat = 1) -> CALayer {
    let l = CALayer()
    l.frame = frame
    l.cornerRadius = radius
    l.backgroundColor = fill
    if let border {
        l.borderColor = border
        l.borderWidth = borderWidth
    }
    return l
}
