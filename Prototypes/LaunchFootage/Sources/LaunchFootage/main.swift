// LaunchFootage: plays a scripted scene on the built-in display with the real ConfettiKit effects
// and records it at 60 fps. Only this app's windows are captured (ScreenCaptureKit app filter),
// so nothing else on screen can end up in the footage.
//
//   swift run -c release LaunchFootage <out.mov> [--style party|glint|streak]
import AppKit
import AVFoundation
import ConfettiKit
import QuartzCore
import ScreenCaptureKit

// MARK: - Options

let args = CommandLine.arguments
guard args.count >= 2 else { fputs("usage: LaunchFootage <out.mov> [--style party|glint|streak]\n", stderr); exit(2) }
let outURL = URL(fileURLWithPath: args[1])
/// Everything on screen runs this many times slower than real time while recording, so the capture
/// (which only manages ~30 fps with three displays attached) still yields 60+ frames per scene
/// second. `ffmpeg -vf setpts=PTS/K` restores the speed.
let K: Double = Double(ProcessInfo.processInfo.environment["SLOWMO"] ?? "4") ?? 4
let popStyle: PopStyle = {
    if let i = args.firstIndex(of: "--style"), i + 1 < args.count, let s = PopStyle(rawValue: args[i + 1]) { return s }
    return .party
}()

// MARK: - Recorder

final class Recorder: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private var writer: AVAssetWriter!
    private var input: AVAssetWriterInput!
    private var started = false
    private let queue = DispatchQueue(label: "frames")
    private(set) var frames = 0
    private var firstPTS = CMTime.invalid, lastPTS = CMTime.invalid
    private var gaps: [Double] = []

    func start(display: SCDisplay, app: SCRunningApplication, size: CGSize, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,              // hardware encoder: keeps up at 60 fps
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 60_000_000,
                AVVideoExpectedSourceFrameRateKey: 60,
                AVVideoMaxKeyFrameIntervalKey: 60,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        writer.startWriting()

        let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
        let cfg = SCStreamConfiguration()
        cfg.width = Int(size.width)
        cfg.height = Int(size.height)
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        cfg.queueDepth = 15
        cfg.showsCursor = false
        cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        cfg.colorSpaceName = CGColorSpace.sRGB
        let s = SCStream(filter: filter, configuration: cfg, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = atts.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if !started { writer.startSession(atSourceTime: pts); started = true; firstPTS = pts }
        if lastPTS.isValid { gaps.append((pts - lastPTS).seconds) }
        lastPTS = pts
        if input.isReadyForMoreMediaData, input.append(sb) { frames += 1 }
    }

    func stop() async -> String {
        try? await stream?.stopCapture()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { c.resume() }
        }
        input.markAsFinished()
        await writer.finishWriting()
        let span = (lastPTS - firstPTS).seconds
        let long = gaps.filter { $0 > 1.5 / 60 }.count
        return String(format: "%d frames over %.2f s; %d gaps longer than 1.5 frames (idle or dropped)", frames, span, long)
    }
}

// MARK: - Scene

/// Draws the desktop: wallpaper, menu bar, notch, a terminal with a Claude-style session.
final class Desk {
    let window: NSWindow
    let screen: NSScreen
    private let term = CATextLayer()
    private var lines: [NSAttributedString] = []
    let termFrame: CGRect     // in screen-local points, y up

    static let mono = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    static let monoBold = NSFont.monospacedSystemFont(ofSize: 15, weight: .semibold)

    init(screen: NSScreen) {
        self.screen = screen
        let size = screen.frame.size
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)   // global coords: no screen:
        window.level = .floating
        window.isOpaque = true
        window.backgroundColor = .black
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.ignoresMouseEvents = true
        let root = CALayer()
        root.frame = CGRect(origin: .zero, size: size)
        // Layer-hosting view: assign the layer before turning layers on
        let host = NSView(frame: root.frame)
        host.layer = root
        host.wantsLayer = true
        window.contentView = host
        let scale = screen.backingScaleFactor

        // Wallpaper: deep blue-violet with soft colour glows
        let wall = CALayer()
        wall.frame = root.bounds
        wall.contents = Desk.wallpaper(size: size, scale: scale)
        wall.contentsScale = scale
        root.addSublayer(wall)

        // Menu bar
        let barH = max(screen.safeAreaInsets.top, 24)
        let bar = CALayer()
        bar.frame = CGRect(x: 0, y: size.height - barH, width: size.width, height: barH)
        bar.backgroundColor = CGColor(gray: 0, alpha: 0.22)
        root.addSublayer(bar)
        let left = Desk.text("Terminal     Shell     Edit     View     Window     Help", size: 13.5, weight: .medium,
                             color: CGColor(gray: 1, alpha: 0.92), scale: scale)
        left.frame = CGRect(x: 22, y: (barH - 18) / 2, width: 520, height: 18)
        bar.addSublayer(left)
        let right = Desk.text("Tue 9:41 AM", size: 13.5, weight: .medium, color: CGColor(gray: 1, alpha: 0.92), scale: scale)
        right.alignmentMode = .right
        right.frame = CGRect(x: size.width - 220, y: (barH - 18) / 2, width: 200, height: 18)
        bar.addSublayer(right)
        // The notch (its pixels are captured even though the hardware hides them)
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            let w = size.width - l.width - r.width
            let notch = CALayer()
            notch.frame = CGRect(x: l.width, y: size.height - barH, width: w, height: barH)
            notch.backgroundColor = CGColor(gray: 0, alpha: 1)
            notch.cornerRadius = 9
            notch.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            root.addSublayer(notch)
        }

        // Terminal window
        let tw: CGFloat = 1060, th: CGFloat = 640
        termFrame = CGRect(x: (size.width - tw) / 2 - 60, y: (size.height - barH - th) / 2 - 20, width: tw, height: th)
        let win = CALayer()
        win.frame = termFrame
        win.backgroundColor = CGColor(srgbRed: 0.09, green: 0.09, blue: 0.1, alpha: 0.97)
        win.cornerRadius = 14
        win.borderColor = CGColor(gray: 1, alpha: 0.12)
        win.borderWidth = 1
        win.shadowColor = CGColor(gray: 0, alpha: 1)
        win.shadowOpacity = 0.5
        win.shadowRadius = 40
        win.shadowOffset = CGSize(width: 0, height: -18)
        root.addSublayer(win)
        for (i, c) in [(1.0, 0.37, 0.34), (1.0, 0.74, 0.18), (0.16, 0.79, 0.26)].enumerated() {
            let dot = CALayer()
            dot.frame = CGRect(x: 18 + CGFloat(i) * 20, y: th - 26, width: 12, height: 12)
            dot.cornerRadius = 6
            dot.backgroundColor = CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
            win.addSublayer(dot)
        }
        let title = Desk.text("confetti — claude", size: 13, weight: .semibold, color: CGColor(gray: 1, alpha: 0.55), scale: scale)
        title.alignmentMode = .center
        title.frame = CGRect(x: 0, y: th - 30, width: tw, height: 18)
        win.addSublayer(title)
        term.frame = CGRect(x: 28, y: 24, width: tw - 56, height: th - 76)
        term.contentsScale = scale
        term.isWrapped = true
        term.actions = ["contents": NSNull(), "string": NSNull()]
        win.addSublayer(term)
    }

    func show() { window.orderFrontRegardless() }

    enum Kind { case dim, user, tool, result, done, ask, typing }
    func add(_ s: String, _ kind: Kind) {
        let color: CGColor
        var font = Desk.mono
        switch kind {
        case .dim: color = CGColor(gray: 1, alpha: 0.38)
        case .user: color = CGColor(gray: 1, alpha: 0.95); font = Desk.monoBold
        case .tool: color = CGColor(gray: 1, alpha: 0.85)
        case .result: color = CGColor(gray: 1, alpha: 0.48)
        case .done: color = CGColor(srgbRed: 0.55, green: 0.92, blue: 0.62, alpha: 1); font = Desk.monoBold
        case .ask: color = CGColor(srgbRed: 0.98, green: 0.82, blue: 0.5, alpha: 1); font = Desk.monoBold
        case .typing: color = CGColor(gray: 1, alpha: 0.95); font = Desk.monoBold
        }
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 9
        lines.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para]))
        render()
    }
    func replaceLast(_ s: String) {
        guard let last = lines.popLast() else { return }
        lines.append(NSAttributedString(string: s, attributes: last.attributes(at: 0, effectiveRange: nil)))
        render()
    }
    private func render() {
        let all = NSMutableAttributedString()
        for (i, l) in lines.enumerated() {
            if i > 0 { all.append(NSAttributedString(string: "\n")) }
            all.append(l)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        term.string = all
        CATransaction.commit()
    }

    static func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: CGColor, scale: CGFloat) -> CATextLayer {
        let t = CATextLayer()
        t.string = s
        t.font = NSFont.systemFont(ofSize: size, weight: weight)
        t.fontSize = size
        t.foregroundColor = color
        t.contentsScale = scale
        return t
    }

    static func wallpaper(size: CGSize, scale: CGFloat) -> CGImage {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let base = CGGradient(colorsSpace: space, colors: [CGColor(srgbRed: 0.05, green: 0.06, blue: 0.16, alpha: 1),
                                                            CGColor(srgbRed: 0.13, green: 0.07, blue: 0.24, alpha: 1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(base, start: .zero, end: CGPoint(x: w, y: h), options: [])
        for (x, y, r, c) in [(0.18, 0.25, 0.55, (0.95, 0.35, 0.45)), (0.85, 0.75, 0.5, (0.3, 0.45, 1.0)), (0.7, 0.15, 0.4, (1.0, 0.65, 0.3))] {
            let g = CGGradient(colorsSpace: space, colors: [CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 0.42),
                                                             CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 0)] as CFArray, locations: [0, 1])!
            let center = CGPoint(x: Double(w) * x, y: Double(h) * y)
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: CGFloat(Double(w) * r), options: [])
        }
        return ctx.makeImage()!
    }
}

/// A drawn mouse pointer above everything (the real one isn't captured).
final class Pointer {
    let window: NSWindow
    private let layer = CALayer()
    private(set) var position: CGPoint   // screen-local, y up (the hotspot)

    init(screen: NSScreen, at p: CGPoint) {
        position = p
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)   // global coords: no screen:
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        let root = CALayer()
        root.frame = CGRect(origin: .zero, size: screen.frame.size)
        let host = NSView(frame: root.frame)
        host.layer = root
        host.wantsLayer = true
        window.contentView = host
        let arrow = NSCursor.arrow
        var rect = CGRect(origin: .zero, size: arrow.image.size)
        layer.contents = arrow.image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        layer.contentsScale = screen.backingScaleFactor
        layer.bounds = CGRect(origin: .zero, size: arrow.image.size)
        // hotSpot is measured from the top-left; layer anchor is from the bottom-left
        layer.anchorPoint = CGPoint(x: arrow.hotSpot.x / arrow.image.size.width, y: 1 - arrow.hotSpot.y / arrow.image.size.height)
        layer.position = p
        layer.shadowColor = CGColor(gray: 0, alpha: 1)
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 2
        layer.shadowOffset = CGSize(width: 0, height: -1)
        root.addSublayer(layer)
    }

    func show() { window.orderFrontRegardless() }

    func move(to p: CGPoint, duration: CFTimeInterval) {
        let a = CABasicAnimation(keyPath: "position")
        a.fromValue = NSValue(point: position)
        a.toValue = NSValue(point: p)
        a.duration = duration
        a.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0, 0.2, 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = p
        CATransaction.commit()
        layer.add(a, forKey: "move")
        position = p
    }

    func click() {
        let a = CAKeyframeAnimation(keyPath: "transform.scale")
        a.values = [1, 0.82, 1]
        a.keyTimes = [0, 0.4, 1]
        a.duration = 0.22
        layer.add(a, forKey: "click")
    }
}

// MARK: - Script

final class Show: NSObject, NSApplicationDelegate {
    var desk: Desk!
    var pointer: Pointer!
    let recorder = Recorder()
    var keep: [AnyObject] = []
    var screen: NSScreen!

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // The built-in display (it has the notch); else the main one
        screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main!
        desk = Desk(screen: screen)
        desk.show()
        let start = CGPoint(x: desk.termFrame.maxX - 180, y: desk.termFrame.minY + 120)
        pointer = Pointer(screen: screen, at: start)
        pointer.show()
        slowAll()

        desk.add("~/Projects/confetti", .dim)
        desk.add("", .dim)
        desk.add("> release 1.4.0 and update the homebrew tap", .user)
        desk.add("", .dim)

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let pid = ProcessInfo.processInfo.processIdentifier
                let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
                guard let display = content.displays.first(where: { $0.displayID == id }),
                      let me = content.applications.first(where: { $0.processID == pid }) else {
                    fputs("could not find this display or app in ScreenCaptureKit\n", stderr); exit(1)
                }
                let w = Double(ProcessInfo.processInfo.environment["WIDTH"] ?? "2560") ?? 2560
                let h = (w * screen.frame.height / screen.frame.width / 2).rounded() * 2
                try await recorder.start(display: display, app: me, size: CGSize(width: w, height: h), to: outURL)
            } catch {
                fputs("recording failed: \(error.localizedDescription)\n", stderr); exit(1)
            }
            runScript()
        }
    }

    /// Runs `body` at scene time `t` (wall clock t × K).
    private func at(_ t: Double, _ body: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + t * K, execute: body)
    }

    /// Slows every window's layer tree by K, keeping each tree's clock continuous at the switch so
    /// anything already scheduled in it stays put.
    private var slowed = Set<ObjectIdentifier>()
    private func slowAll() {
        let now = CACurrentMediaTime()
        for w in NSApp.windows {
            guard let l = w.contentView?.layer, !slowed.contains(ObjectIdentifier(l)) else { continue }
            let local = l.convertTime(now, from: nil)
            l.beginTime = now
            l.timeOffset = local
            l.speed = Float(1 / K)
            slowed.insert(ObjectIdentifier(l))
        }
    }
    private func global(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + screen.frame.minX, y: p.y + screen.frame.minY) }

    private func type(_ text: String, from t0: Double, cps: Double = 28) {
        at(t0) { self.desk.add("> ", .typing) }
        for i in 1...text.count {
            at(t0 + Double(i) / cps) { self.desk.replaceLast("> " + String(text.prefix(i))) }
        }
    }

    func runScript() {
        let aim = CGPoint(x: desk.termFrame.minX + 560, y: desk.termFrame.minY + 300)
        at(0.3) { self.desk.add("⏺ Running the test suite", .tool) }
        at(0.8) { self.desk.add("  ⎿  62 passed, 0 failed", .result) }
        at(1.3) { self.desk.add("⏺ Tagged v1.4.0 and pushed it to GitHub", .tool) }
        at(1.8) { self.desk.add("⏺ Updated gradigit/homebrew-tap", .tool) }
        at(1.5) { self.pointer.move(to: aim, duration: 0.9) }
        at(2.6) {
            self.desk.add("", .dim)
            self.desk.add("✻ Released 1.4.0 and installed it.", .done)
            self.pop(.pop, style: popStyle)
            self.toast(.done, "Claude finished", "confetti — Released 1.4.0 and installed it.", hide: 2.6)
        }
        at(5.6) {
            self.desk.add("", .dim)
            self.desk.add("Want me to make the launch video too?", .ask)
            self.pop(.flurry, style: popStyle)
            self.toast(.waiting, "Claude has a question", "confetti — Want me to make the launch video too?", hide: nil)
        }
        let toastSpot = CGPoint(x: screen.frame.width / 2 + 120, y: screen.frame.height - 52)
        at(7.4) { self.pointer.move(to: toastSpot, duration: 0.8) }
        at(8.35) { self.pointer.click(); self.dismissToast() }
        at(8.7) { self.pointer.move(to: CGPoint(x: aim.x + 40, y: aim.y - 60), duration: 0.7) }
        type("yes", from: 8.9, cps: 12)
        at(9.6) { self.desk.add("", .dim); self.desk.add("⏺ Rendering the launch video", .tool) }
        at(10.0) { self.pop(.default, style: popStyle) }
        at(15.2) {
            Task { @MainActor in
                print("scene: 15.2 s at \(K)x slow motion; retime with setpts=(PTS-STARTPTS)/\(K)")
                let report = await self.recorder.stop()
                print(report)
                exit(0)
            }
        }
    }

    private var toastRef: IslandToast?
    private func toast(_ kind: IslandToast.Kind, _ title: String, _ msg: String, hide: Double?) {
        let t = IslandToast(kind: kind, title: title, subtitle: msg, near: global(pointer.position))
        slowAll()
        t.show()
        toastRef = t
        if let hide { at(hide) { if self.toastRef === t { self.dismissToast() } } }
    }
    private func dismissToast() { toastRef?.dismiss(); toastRef = nil }

    private func pop(_ config: ConfettiConfig, style: PopStyle) {
        // The controller stops emission on a wall-clock timer, so stretch it by K too
        let emission: TimeInterval = (config.emissionStyle == .cannons ? 0.15 : 0.08) * K
        let c = ConfettiController(config: config, emissionDuration: emission)
        c.popOrigin = global(pointer.position)
        c.popStyle = style
        c.onComplete = nil        // its completion timer is wall-clock; the recording ends first
        c.fire(on: [screen])
        slowAll()
        keep.append(c)
    }
}

let app = NSApplication.shared
let show = Show()
app.delegate = show
app.run()
