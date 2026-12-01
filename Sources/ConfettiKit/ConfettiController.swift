import AppKit
import SpriteKit

/// Controls confetti display across screens
public final class ConfettiController {

    /// Angles for the left and right cannons
    public struct CannonAngles {
        public let left: CGFloat
        public let right: CGFloat

        public static let `default` = CannonAngles(
            left: .pi * 0.47,   // ~85°
            right: .pi * 0.53  // ~95°
        )

        public init(left: CGFloat, right: CGFloat) {
            self.left = left
            self.right = right
        }
    }

    private var windows: [ConfettiWindow] = []
    private var blizzardWindows: [BlizzardWindow] = []
    private var emitters: [CAEmitterLayer] = []
    private var hasFired = false
    private var stopTimer: DispatchSourceTimer?
    private var completionTimer: DispatchSourceTimer?

    private var blizzardCompletedCount = 0

    /// Seconds from `fire()` until the last particle is gone. Set by `fire()`; 0 for blizzard.
    public private(set) var duration: TimeInterval = 0

    /// Called on the main thread once the confetti (`.cannons`) or snow (`.curtain`) has finished.
    /// Fires on a precise timer: `asyncAfter` on an idle app runs ~5% late, which kept an empty
    /// overlay on screen for ~220 ms. Not called for blizzard — use `onBlizzardComplete`.
    public var onComplete: (() -> Void)?

    public let config: ConfettiConfig
    public let angles: CannonAngles
    public let emissionDuration: TimeInterval
    public let intensity: Float
    public let windowLevel: WindowLevel

    /// Where `.pop` bursts, in global screen coordinates (y up). Defaults to the mouse cursor.
    public var popOrigin: CGPoint?

    /// Look of a `.pop` burst
    public var popStyle: PopStyle = .party

    /// Called when all blizzard scenes have finished their fade-out animation.
    /// Only relevant for `.blizzard` emission style.
    public var onBlizzardComplete: (() -> Void)?

    /// Creates a confetti controller
    /// - Parameters:
    ///   - config: Configuration for the confetti particles
    ///   - angles: Angles for the left and right cannons
    ///   - emissionDuration: How long to emit particles
    ///   - intensity: Multiplier for particle birth rate
    ///   - windowLevel: Window level for overlay windows
    public init(
        config: ConfettiConfig = .default,
        angles: CannonAngles = .default,
        emissionDuration: TimeInterval = 0.15,
        intensity: Float = 1.0,
        windowLevel: WindowLevel = .statusBar
    ) {
        self.config = config
        self.angles = angles
        self.emissionDuration = emissionDuration
        self.intensity = intensity
        self.windowLevel = windowLevel
    }

    /// Fires confetti on specified screens
    /// - Parameter screens: Screens to display confetti on. Defaults to all screens.
    public func fire(on screens: [NSScreen]? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !hasFired else { return }
        hasFired = true

        let targetScreens = screens ?? NSScreen.screens
        guard !targetScreens.isEmpty else { return }

        // Blizzard uses SpriteKit — separate code path
        if config.emissionStyle == .blizzard {
            for screen in targetScreens {
                let window = BlizzardWindow(screen: screen, windowLevel: windowLevel)
                window.orderFrontRegardless()
                blizzardWindows.append(window)
                window.blizzardScene.onComplete = { [weak self] in
                    self?.handleBlizzardSceneComplete()
                }
            }
            return
        }

        if config.emissionStyle == .pop {
            duration = addPop(screens: targetScreens)
            scheduleCompletion(after: duration)
            return
        }
        if config.emissionStyle == .flurry {
            duration = addFlurry(screens: targetScreens)
            scheduleCompletion(after: duration)
            return
        }

        // Create windows
        for screen in targetScreens {
            let window = ConfettiWindow(screen: screen, windowLevel: windowLevel)
            window.orderFrontRegardless()
            windows.append(window)
        }

        // Force windows to render before adding emitters
        for window in windows {
            window.contentView?.layer?.display()
        }
        CATransaction.flush()

        switch config.emissionStyle {
        case .cannons:
            duration = addBursts()
        case .curtain:
            addCurtainEmitters()
            duration = emissionDuration + TimeInterval(config.lifetime)
        case .blizzard, .pop, .flurry:
            return  // handled above
        }
        scheduleCompletion(after: duration)
    }

    /// Stops the blizzard gracefully. New snowflakes stop spawning, existing flakes
    /// settle, the pile fades out, then `onBlizzardComplete` is called.
    public func stopSnowing() {
        dispatchPrecondition(condition: .onQueue(.main))
        for window in blizzardWindows {
            window.blizzardScene.stopSnowing()
        }
    }

    /// Estimated particle count per screen based on current configuration
    /// - Parameter emitterCount: Number of emitters per screen (default: 2 for left/right cannons)
    public func estimatedParticleCount(emitterCount: Int = 2) -> Int {
        ConfettiEmitter.estimatedParticleCount(
            config: config,
            emissionDuration: emissionDuration,
            emitterCount: emitterCount,
            intensity: intensity
        )
    }

    /// Adds a new session layer to all blizzard scenes (multi-session escalation).
    public func escalateBlizzard(sessionID: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        for window in blizzardWindows {
            window.blizzardScene.addSessionLayer(sessionID: sessionID)
        }
    }

    /// Removes a session layer from all blizzard scenes (de-escalation).
    /// If no sessions remain, triggers stopSnowing → melt → onBlizzardComplete.
    public func deescalateBlizzard(sessionID: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        for window in blizzardWindows {
            window.blizzardScene.removeSessionLayer(sessionID: sessionID)
        }
    }

    private func handleBlizzardSceneComplete() {
        dispatchPrecondition(condition: .onQueue(.main))
        blizzardCompletedCount += 1
        if blizzardCompletedCount >= blizzardWindows.count {
            onBlizzardComplete?()
        }
    }

    // MARK: - Cannons

    /// Fires both corner cannons on every window. Uses `EmitterBurst` (emitter + private drag,
    /// sway and fade behaviors); falls back to the plain 1.2.0 emitter if those aren't available.
    /// Returns seconds until the last particle is gone.
    private func addBursts() -> TimeInterval {
        guard EmitterBurst.isAvailable else {
            addLegacyCannons()
            return emissionDuration + TimeInterval(config.lifetime)
        }
        let params = BurstParameters(config: config, angles: angles, intensity: intensity,
                                     burstWindow: emissionDuration)
        guard params.perCannon > 0 else { return 0 }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for window in windows {
            guard let root = window.contentView?.layer else { continue }
            let bounds = root.bounds
            let scale = window.screen?.backingScaleFactor ?? window.backingScaleFactor
            let images = ParticleImageCache(
                maxSizeScale: CGFloat(params.sizeScale * (1 + params.sizeJitter)), screenScale: scale)
            let cannons: [(CGFloat, Float)] = [(0, params.leftAimDegrees), (bounds.width, params.rightAimDegrees)]
            for (x, aim) in cannons {
                let emitter = EmitterBurst.makeCannon(at: CGPoint(x: x, y: -10), aimDegrees: aim, in: bounds,
                                                      params: params, images: images, screenScale: scale)
                emitter.beginTime = root.convertTime(CACurrentMediaTime(), from: nil)
                root.addSublayer(emitter)
                emitters.append(emitter)
            }
        }
        CATransaction.commit()
        scheduleEmissionStop()
        return TimeInterval(params.burstWindow + params.lifeMax)
    }

    // MARK: - Pop

    /// Room around the cursor for a pop: pieces fly ~350 pt up and sideways, then fall.
    static let popReach = (side: CGFloat(440), up: CGFloat(400), down: CGFloat(560))

    /// One small window around the cursor on the screen it's on, one upward burst from the cursor.
    /// Returns seconds until the last particle is gone.
    private func addPop(screens: [NSScreen]) -> TimeInterval {
        let origin = popOrigin ?? NSEvent.mouseLocation
        guard let screen = NSScreen.containing(origin) ?? screens.first else { return 0 }
        var params = BurstParameters(config: config, angles: angles, intensity: intensity,
                                     burstWindow: emissionDuration)
        guard params.perCannon > 0 else { return 0 }
        let look = PopLook.of(popStyle)
        params.fixedSpeedScale = 1
        params.emissionRangeFactor = 1
        params.spreadDegrees = look.coneDegrees
        params.speedMin = look.speedMin
        params.speedMax = look.speedMax
        params.swayAmplitude = 7
        params.fadeTime = 0.6
        params.flipSpeeds = [1.7]   // one group: each cell must emit ≥ 1 piece in the short burst

        let r = Self.popReach
        var rect = CGRect(x: origin.x - r.side, y: origin.y - r.down, width: 2 * r.side, height: r.up + r.down)
        let f = screen.frame
        rect.origin.x = min(max(rect.minX, f.minX), max(f.minX, f.maxX - rect.width))
        rect.origin.y = min(max(rect.minY, f.minY), max(f.minY, f.maxY - rect.height))
        rect = rect.intersection(f)

        let window = ConfettiWindow(rect: rect, windowLevel: windowLevel)
        window.orderFrontRegardless()
        windows.append(window)
        guard let root = window.contentView?.layer else { return 0 }
        root.display()
        CATransaction.flush()

        // A new window takes a variable ~50–100 ms to reach the screen, and a pop's emission is
        // shorter than that: fire once the (transparent) window is up, or nothing may be emitted.
        let lead = Self.popLead
        let start = DispatchSource.makeTimerSource(queue: .main)
        start.schedule(deadline: .now() + lead, leeway: .milliseconds(1))
        start.setEventHandler { [weak self] in
            self?.popStartTimer = nil
            self?.firePop(params: params, look: look, origin: origin, rect: rect, root: root, screen: screen)
        }
        popStartTimer = start
        start.resume()
        return lead + TimeInterval(params.burstWindow + params.lifeMax)
    }

    static let popLead: TimeInterval = 0.12
    private var popStartTimer: DispatchSourceTimer?

    private func firePop(params: BurstParameters, look: PopLook, origin: CGPoint, rect: CGRect,
                         root: CALayer, screen: NSScreen) {
        let scale = screen.backingScaleFactor
        let images = ParticleImageCache(maxSizeScale: CGFloat(params.sizeScale * (1 + params.sizeJitter)),
                                        screenScale: scale)
        let local = CGPoint(x: origin.x - rect.minX, y: origin.y - rect.minY)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let emitter = EmitterBurst.makeCannon(at: local, aimDegrees: look.aimDegrees, in: root.bounds,
                                              params: params, images: images, screenScale: scale)
        emitter.beginTime = root.convertTime(CACurrentMediaTime(), from: nil)
        root.addSublayer(emitter)
        emitters.append(emitter)
        PopEffects.add(look, at: local, to: root, colors: params.colors, scale: scale)
        CATransaction.commit()
        scheduleEmissionStop()
    }

    // MARK: - Flurry

    private func addFlurry(screens: [NSScreen]) -> TimeInterval {
        let origin = popOrigin ?? NSEvent.mouseLocation
        guard intensity > 0,
              let screen = NSScreen.containing(origin) ?? screens.first else { return 0 }
        let r = FlurryEffect.reach
        var rect = CGRect(x: origin.x - r.side, y: origin.y - r.down, width: 2 * r.side, height: r.up + r.down)
        let f = screen.frame
        rect.origin.x = min(max(rect.minX, f.minX), max(f.minX, f.maxX - rect.width))
        rect.origin.y = min(max(rect.minY, f.minY), max(f.minY, f.maxY - rect.height))
        rect = rect.intersection(f)

        let window = ConfettiWindow(rect: rect, windowLevel: windowLevel)
        window.orderFrontRegardless()
        windows.append(window)
        guard let root = window.contentView?.layer else { return 0 }
        root.display()
        CATransaction.flush()
        let local = CGPoint(x: origin.x - rect.minX, y: origin.y - rect.minY)
        let scale = screen.backingScaleFactor

        // Same as pop: fire once the new window is on screen, or a short burst can emit nothing
        let start = DispatchSource.makeTimerSource(queue: .main)
        start.schedule(deadline: .now() + Self.popLead, leeway: .milliseconds(1))
        start.setEventHandler { [weak self] in
            guard let self else { return }
            self.popStartTimer = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let emitter = FlurryEffect.makeCannon(at: local, in: root.bounds, scale: scale)
            emitter.beginTime = root.convertTime(CACurrentMediaTime(), from: nil)
            root.addSublayer(emitter)
            self.emitters.append(emitter)
            FlurryEffect.addPuff(at: local, to: root, scale: scale)
            CATransaction.commit()
            self.scheduleEmissionStop()
        }
        popStartTimer = start
        start.resume()
        return Self.popLead + TimeInterval(FlurryEffect.burstWindow + FlurryEffect.lifeMax)
    }

    /// Stops emitting and fades everything out over `fade` seconds, then cleans up and calls
    /// `onComplete`. Safe to call at any point, including after the effect already finished.
    public func stopGracefully(fade: TimeInterval = 0.8) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !isStopping else { return }
        isStopping = true
        completionTimer?.cancel()
        completionTimer = nil
        popStartTimer?.cancel()
        popStartTimer = nil
        guard !windows.isEmpty else { duration = 0; scheduleCompletion(after: 0); return }
        stopEmission()
        for window in windows {
            guard let root = window.contentView?.layer else { continue }
            let out = CABasicAnimation(keyPath: "opacity")
            out.fromValue = root.presentation()?.opacity ?? 1
            out.toValue = 0
            out.duration = fade
            out.timingFunction = CAMediaTimingFunction(name: .easeIn)
            root.opacity = 0
            root.add(out, forKey: "out")
        }
        duration = fade
        scheduleCompletion(after: fade)
    }

    private var isStopping = false

    /// The 1.2.0 cannons: plain CAEmitterLayer physics (constant gravity, no drag).
    private func addLegacyCannons() {
        for window in windows {
            guard let layer = window.contentView?.layer else { continue }
            let bounds = layer.bounds
            let cannons: [(CGPoint, CGFloat)] = [(CGPoint(x: 0, y: 0), angles.left),
                                                 (CGPoint(x: bounds.width, y: 0), angles.right)]
            for (origin, angle) in cannons {
                let emitter = ConfettiEmitter.createEmitter(at: origin, angle: angle, in: bounds,
                                                            config: config, intensity: intensity)
                emitter.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
                layer.addSublayer(emitter)
                emitters.append(emitter)
            }
        }
        scheduleEmissionStop()
    }

    // MARK: - Curtain (CAEmitterLayer)

    private func addCurtainEmitters() {
        for window in windows {
            guard let layer = window.contentView?.layer else { continue }
            let bounds = layer.bounds

            // Line emitter across top edge, particles fall down
            let emitter = ConfettiEmitter.createEmitter(
                at: CGPoint(x: bounds.width / 2, y: bounds.height),
                angle: 0,  // along line's inward normal = downward
                in: bounds,
                config: config,
                intensity: intensity
            )
            emitter.emitterShape = .line
            emitter.emitterSize = CGSize(width: bounds.width, height: 1)
            emitter.emitterMode = .outline
            emitter.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.addSublayer(emitter)
            emitters.append(emitter)
        }

        scheduleEmissionStop()
    }

    /// Stops all emitters after the emission window (precise timer, see `onComplete`).
    private func scheduleEmissionStop() {
        stopTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + emissionDuration, leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            self?.stopTimer?.cancel()
            self?.stopTimer = nil
            self?.stopEmission()
        }
        stopTimer = timer
        timer.resume()
    }

    private func stopEmission() {
        dispatchPrecondition(condition: .onQueue(.main))
        for emitter in emitters {
            emitter.birthRate = 0
        }
    }

    private func scheduleCompletion(after seconds: TimeInterval) {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(seconds, 0), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            self?.completionTimer?.cancel()
            self?.completionTimer = nil
            self?.onComplete?()
        }
        completionTimer = timer
        timer.resume()
    }

    /// Removes all windows and cleans up
    public func cleanup() {
        dispatchPrecondition(condition: .onQueue(.main))
        stopTimer?.cancel()
        stopTimer = nil
        popStartTimer?.cancel()
        popStartTimer = nil
        completionTimer?.cancel()
        completionTimer = nil
        duration = 0
        for window in windows {
            window.contentView?.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        }
        for emitter in emitters {
            emitter.removeFromSuperlayer()
        }
        for window in windows {
            window.orderOut(nil)
        }
        for window in blizzardWindows {
            window.orderOut(nil)
        }
        windows.removeAll()
        blizzardWindows.removeAll()
        emitters.removeAll()
        blizzardCompletedCount = 0
        hasFired = false
    }
}

extension NSScreen {
    /// The screen showing `point` (global, y up). Edges count, so the top row of pixels (the menu
    /// bar, where the cursor often is near the notch) belongs to its screen; a point between
    /// screens goes to the nearest one.
    public static func containing(_ point: CGPoint) -> NSScreen? {
        let all = NSScreen.screens
        if let s = all.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(point) }) { return s }
        func distance(_ r: CGRect) -> CGFloat {
            let dx = max(r.minX - point.x, 0, point.x - r.maxX), dy = max(r.minY - point.y, 0, point.y - r.maxY)
            return dx * dx + dy * dy
        }
        return all.min { distance($0.frame) < distance($1.frame) }
    }
}
