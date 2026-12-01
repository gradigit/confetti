import AppKit
import ConfettiKit

// MARK: - Options

struct Options {
    var engine = "metal"        // metal | ca | layers | split
    var metalScale: Double?     // drawable pixels per point (default: screen backing scale)
    var tuning = EmitterXOverlay.Tuning()
    var opaqueBackground = false
    var backdrop = false        // opaque black window under the confetti, for screenshots
    var lightBackdrop = false
    var preset = "default"
    var popStyle = "party"
    var popup = false
    var snapTimes: [Double] = [0.3, 0.7, 1.3, 2.2, 3.2]
    var popAt: CGPoint?         // fraction of the main screen (x, y from bottom-left)
    var snapDir: String?        // with --backdrop: PNGs of this app's own windows only (main screen)
    var bench = false
    var screenIndex: Int?
    var params = ConfettiSim.Params()

    static func parse() -> Options {
        var o = Options()
        var args = CommandLine.arguments.dropFirst().makeIterator()
        func num(_ flag: String) -> Float {
            guard let s = args.next(), let v = Float(s) else { fail("\(flag) needs a number") }
            return v
        }
        while let a = args.next() {
            switch a {
            case "--engine":
                guard let e = args.next(), ["metal", "ca", "layers", "baked", "emitterx", "split"].contains(e) else { fail("--engine metal|ca|layers|baked|emitterx|split") }
                o.engine = e
            case "--bench": o.bench = true
            case "--drag": o.tuning.drag = Double(num(a))
            case "--wave-force": o.tuning.waveForce = Double(num(a))
            case "--wave-freq": o.tuning.waveFrequency = Double(num(a))
            case "--spin-range": o.tuning.spinRange = CGFloat(num(a))
            case "--no-plane": o.tuning.plane = false
            case "--flip": o.tuning.flip = true; o.tuning.spinRange = 5
            case "--flip-frames": o.tuning.flipFrames = Int(num(a))
            case "--flip-speeds":
                guard let v = args.next() else { fail("--flip-speeds a,b,c") }
                o.tuning.flipSpeeds = v.split(separator: ",").compactMap { Double($0) }
            case "--back-shade": o.tuning.backShade = CGFloat(num(a))
            case "--preset":
                guard let v = args.next() else { fail("--preset NAME") }
                o.preset = v
            case "--popup": o.popup = true
            case "--pop-style":
                guard let v = args.next() else { fail("--pop-style NAME") }
                o.popStyle = v
            case "--snap-times":
                guard let v = args.next() else { fail("--snap-times a,b,c") }
                o.snapTimes = v.split(separator: ",").compactMap { Double($0) }
            case "--pop-at":
                guard let v = args.next() else { fail("--pop-at fx,fy") }
                let n = v.split(separator: ",").compactMap { Double($0) }
                o.popAt = CGPoint(x: n[0], y: n[1])
            case "--snap":
                guard let v = args.next() else { fail("--snap DIR") }
                o.snapDir = v
            case "--mass-range": o.tuning.massRange = CGFloat(num(a))
            case "--spread-scale": o.tuning.spreadScale = CGFloat(num(a))
            case "--speed-scale": o.tuning.speedScale = CGFloat(num(a))
            case "--bg": o.opaqueBackground = true
            case "--backdrop": o.backdrop = true
            case "--light": o.backdrop = true; o.lightBackdrop = true
            case "--metal-scale": o.metalScale = Double(num(a))
            case "--screen": o.screenIndex = Int(num(a))
            case "--count": o.params.perCannon = Int(num(a))
            case "--size": o.params.sizeScale = num(a)
            case "--gravity": o.params.gravity = num(a)
            case "--drag-min": o.params.dragMin = num(a)
            case "--drag-max": o.params.dragMax = num(a)
            case "--speed-min": o.params.speedMin = num(a)
            case "--speed-max": o.params.speedMax = num(a)
            case "--spread": o.params.spreadDeg = num(a)
            case "--inward": o.params.inwardDeg = num(a)
            case "--burst-window": o.params.burstWindow = num(a)
            case "-h", "--help":
                print("""
                metal-confetti A/B prototype
                  --engine metal|ca|layers|baked|split   metal = Metal engine, ca = current ConfettiKit, layers = same sim drawn as CALayers, baked = same sim pre-computed into CA animations (no per-frame work), split = CA left cannon + layers right cannon
                  --bench                   print one JSON line of measurements at exit
                  --screen N                one screen only (default: all)
                  --count N                 particles per cannon (default 144, matches CA default)
                  --size X  --gravity X  --drag-min X  --drag-max X  --speed-min X  --speed-max X  --spread DEG  --burst-window S
                """)
                exit(0)
            default: fail("unknown option \(a)")
            }
        }
        return o
    }
}

func fail(_ msg: String) -> Never {
    fputs("Error: \(msg)\n", stderr)
    exit(1)
}

/// The default preset's palette, converted to sRGB bytes once (not during any scene setup).
func paletteBytes() -> [SIMD3<UInt8>] {
    ConfettiConfig.default.colors.map { color in
        let c = color.usingColorSpace(.sRGB) ?? color
        func b(_ v: CGFloat) -> UInt8 { UInt8(max(0, min(255, (v * 255).rounded()))) }
        return SIMD3(b(c.redComponent), b(c.greenComponent), b(c.blueComponent))
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    let options = Options.parse()
    let stats = Stats()
    var controller: ConfettiController?
    var popupCard: IslandToast?
    var overlays: [MetalOverlay] = []
    var layerOverlays: [LayerOverlay] = []
    var bakedOverlays: [BakedOverlay] = []
    var emitterOverlays: [EmitterXOverlay] = []
    var exitTimer: DispatchSourceTimer?
    var backdrops: [OverlayWindow] = []
    var caWindows: [OverlayWindow] = []
    var pending = 0
    var screenCount = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let screens: [NSScreen]
        if let i = options.screenIndex {
            guard i < NSScreen.screens.count else { fail("screen \(i) out of range") }
            screens = [NSScreen.screens[i]]
        } else {
            screens = NSScreen.screens
        }

        screenCount = screens.count
        if options.backdrop {
            for screen in screens {
                let w = OverlayWindow(screen: screen)
                w.isOpaque = true
                w.backgroundColor = options.lightBackdrop ? NSColor(white: 0.97, alpha: 1) : .black
                w.level = .floating          // below the confetti's .statusBar
                w.orderFrontRegardless()
                backdrops.append(w)
            }
        }
        if let dir = options.snapDir, options.backdrop {
            Snap.schedule(dir: dir, times: options.snapTimes, label: options.engine == "ca" && options.preset == "pop" ? options.popStyle : options.engine + (options.tuning.flip ? "-flip" : ""))
        }
        stats.fireStart = Date()
        stats.mark("0_launch_done")
        switch options.engine {
        case "ca": runCA(screens)
        case "metal": runMetal(screens, cannons: (true, true))
        case "layers": runLayers(screens, cannons: (true, true))
        case "baked": runBaked(screens)
        case "emitterx": runEmitterX(screens)
        default: runSplit(screens)
        }
    }

    // MARK: A — current ConfettiKit path, exactly as the `confetti` CLI runs it

    private func runCA(_ screens: [NSScreen]) {
        guard let config = ConfettiConfig.preset(named: options.preset) else { fail("unknown preset") }
        let pop = config.emissionStyle == .pop
        let c = ConfettiController(config: config, emissionDuration: pop ? (Double(ProcessInfo.processInfo.environment["POP_EMIT"] ?? "0.08") ?? 0.08) : 0.15, intensity: 1.0, windowLevel: .statusBar)
        if pop { c.popStyle = PopStyle(rawValue: options.popStyle) ?? .party }
        if pop || config.emissionStyle == .flurry, let f = options.popAt, let main = screens.first {
            c.popOrigin = CGPoint(x: main.frame.minX + main.frame.width * f.x, y: main.frame.minY + main.frame.height * f.y)
        }
        c.fire(on: screens)
        if options.popup, let main = screens.first {
            let f = options.popAt ?? CGPoint(x: 0.5, y: 0.5)
            let at = CGPoint(x: main.frame.minX + main.frame.width * f.x, y: main.frame.minY + main.frame.height * f.y)
            let waiting = config.emissionStyle == .flurry
            let card = IslandToast(kind: waiting ? .waiting : .done,
                                   title: waiting ? "Claude has a question" : "Claude finished",
                                   subtitle: waiting ? "confetti — Want me to release this as 1.5.0 the same way as 1.4.0?"
                                                     : "confetti — Released 1.4.0 and installed it",
                                   near: at)
            card.show()
            popupCard = card
        }
        CATransaction.flush()
        stats.firstCommit = Date()
        stats.spawned = ConfettiEmitter.estimatedParticleCount(config: config, emissionDuration: 0.15) * screens.count
        controller = c
        pending += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 + Double(config.lifetime)) { [weak self] in
            c.cleanup()
            self?.done()
        }
    }

    // MARK: B — new Metal engine

    private func runMetal(_ screens: [NSScreen], cannons: (left: Bool, right: Bool)) {
        let ctx = MetalContext()
        stats.mark("1_metal_context")
        stats.shaderCompileMs = ctx.compileMs
        var params = options.params
        params.colors = paletteBytes()
        for screen in screens {
            let o = MetalOverlay(screen: screen, ctx: ctx, params: params, stats: stats, pixelScale: options.metalScale)
            o.cannons = cannons
            o.onFinished = { [weak self] in self?.done() }
            overlays.append(o)
            pending += 1
        }
        stats.mark("2_overlays_created")
        for o in overlays { o.fire() }
    }

    // MARK: C — same sim, one CALayer per particle

    private func runLayers(_ screens: [NSScreen], cannons: (left: Bool, right: Bool)) {
        var params = options.params
        params.colors = paletteBytes()
        for screen in screens {
            let o = LayerOverlay(screen: screen, params: params, stats: stats)
            o.cannons = cannons
            o.onFinished = { [weak self] in self?.done() }
            layerOverlays.append(o)
            pending += 1
        }
        stats.mark("2_overlays_created")
        for o in layerOverlays { o.fire() }
    }

    // MARK: E — CAEmitterLayer with private drag / wave / fade behaviors

    private func runEmitterX(_ screens: [NSScreen]) {
        var params = options.params
        params.colors = paletteBytes()
        emitterOverlays = screens.map { EmitterXOverlay(screen: $0, stats: stats, tuning: options.tuning, opaqueBackground: options.opaqueBackground) }
        stats.mark("2_overlays_created")
        let longest = emitterOverlays.map { $0.fire(params: params) }.max() ?? 0
        stats.firstCommit = Date()
        stats.mark("3_committed")
        pending += 1
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + longest, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.done() }
        t.resume()
        exitTimer = t
    }

    // MARK: D — same sim, baked into Core Animation animations, committed once

    private func runBaked(_ screens: [NSScreen]) {
        var params = options.params
        params.colors = paletteBytes()
        bakedOverlays = screens.map { BakedOverlay(screen: $0, params: params, stats: stats) }
        stats.mark("2_overlays_created")
        bakedOverlays.forEach { $0.fire() }
        stats.firstCommit = Date()
        stats.mark("3_committed")
        pending += 1
        let longest = bakedOverlays.map(\.duration).max() ?? 0
        // asyncAfter on an idle app gets coalesced ~5% late (~220 ms on a 4.6 s delay), keeping
        // the overlay up for nothing. A timer source with explicit 1 ms leeway fires on time.
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + longest, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.done() }
        t.resume()
        exitTimer = t
    }

    // MARK: Split — CA fires the left cannon, the layers engine fires the right, same screen

    private func runSplit(_ screens: [NSScreen]) {
        let config = ConfettiConfig.default
        for screen in screens {
            let w = OverlayWindow(screen: screen)
            w.orderFrontRegardless()
            caWindows.append(w)
            guard let layer = w.contentView?.layer else { continue }
            layer.display()
            CATransaction.flush()
            let emitter = ConfettiEmitter.createEmitter(
                at: .zero, angle: ConfettiController.CannonAngles.default.left,
                in: layer.bounds, config: config)
            emitter.beginTime = CACurrentMediaTime()
            layer.addSublayer(emitter)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { emitter.birthRate = 0 }
        }
        pending += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 + Double(config.lifetime)) { [weak self] in
            self?.caWindows.forEach { $0.orderOut(nil) }
            self?.done()
        }
        runLayers(screens, cannons: (false, true))
    }

    // MARK: Exit

    private func done() {
        pending -= 1
        guard pending == 0 else { return }
        stats.end = Date()
        stats.mark("4_end")
        overlays.forEach { $0.close() }
        layerOverlays.forEach { $0.close() }
        bakedOverlays.forEach { $0.close() }
        emitterOverlays.forEach { $0.close() }
        // Let late GPU-completion and presented handlers land on main before reporting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [self] in
            if options.bench {
                let name = options.engine == "metal" && options.metalScale != nil ? "metal@\(options.metalScale!)x" : options.engine
                print(stats.json(engine: name, screens: screenCount))
            }
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
