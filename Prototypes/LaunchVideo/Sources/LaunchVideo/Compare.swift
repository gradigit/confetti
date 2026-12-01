import AppKit
import AVFoundation
import QuartzCore
import ScreenCaptureKit
@testable import ConfettiKit

// `LaunchVideo compare <dir>`: is the film's confetti the app's confetti?
//   A  the app itself (ConfettiController, `-p pop` party, random aim), on screen
//   B  the film's pop code (same aim + emitter seed as C) in a real overlay window, on screen
//   C  the film's renderer (CARenderer, offscreen), same pop as B
// A and B are recorded with ScreenCaptureKit, this process's windows only, cropped to the pop window.
// Writes compare.mov (A, B), C-*.png, and times.txt; frames are lined up by host time.

private let tipGlobal = CGPoint(x: 855, y: 330)     // on the built-in display (global, y up)
private let aim: Float = 90
private let seed: UInt32 = 7

/// The film's pop, without the film: emitter + tip effects added to `layer` (a pop window's root).
/// Returns the emitter so the caller closes the 0.08 s burst window.
func addFilmPop(to layer: CALayer, tip: CGPoint, scale: CGFloat) -> CAEmitterLayer {
    var params = BurstParameters(config: .pop, angles: .default, intensity: 1, burstWindow: 0.08)
    var look = PopLook.of(.party)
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
    let e = EmitterBurst.makeCannon(at: tip, aimDegrees: look.aimDegrees, in: layer.bounds, params: params,
                                    images: images, screenScale: scale)
    e.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil)
    e.seed = seed
    layer.addSublayer(e)
    PopEffects.add(look, at: tip, to: layer, colors: params.colors, scale: scale)
    return e
}

final class CompareRecorder: NSObject, SCStreamOutput, SCStreamDelegate {
    private var stream: SCStream?
    private var writer: AVAssetWriter!
    private var input: AVAssetWriterInput!
    private let queue = DispatchQueue(label: "frames")
    private(set) var firstHostTime: Double = -1
    private(set) var frames = 0

    func start(display: SCDisplay, app: SCRunningApplication, sourceRect: CGRect, scale: CGFloat, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let size = CGSize(width: sourceRect.width * scale, height: sourceRect.height * scale)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 80_000_000,
                                              AVVideoExpectedSourceFrameRateKey: 60,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
        writer.startWriting()
        let cfg = SCStreamConfiguration()
        cfg.sourceRect = sourceRect               // display points, origin top-left
        cfg.width = Int(size.width)
        cfg.height = Int(size.height)
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        cfg.queueDepth = 15
        cfg.showsCursor = false
        cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        cfg.colorSpaceName = CGColorSpace.sRGB
        let s = SCStream(filter: SCContentFilter(display: display, including: [app], exceptingWindows: []),
                         configuration: cfg, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = atts.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        if firstHostTime < 0 { writer.startSession(atSourceTime: pts); firstHostTime = pts.seconds }
        if input.isReadyForMoreMediaData, input.append(sb) { frames += 1 }
    }

    func stop() async {
        try? await stream?.stopCapture()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in queue.async { c.resume() } }
        input.markAsFinished()
        await writer.finishWriting()
    }
}

@MainActor
func runCompare(dir: String) async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    guard let screen = NSScreen.containing(tipGlobal) else { print("no screen at the tip"); exit(1) }
    let r = ConfettiController.popReach
    let rect = Effects.window(around: tipGlobal, side: r.side, up: r.up, down: r.down, screen: screen.frame)
    let tipLocal = CGPoint(x: tipGlobal.x - rect.minX, y: tipGlobal.y - rect.minY)

    let env = ProcessInfo.processInfo.environment
    let prefix = env["COMPARE_PREFIX"] ?? "C"
    var rec = CompareRecorder(), fireA = 0.0, fireB = 0.0
    if env["COMPARE_ONLY_C"] == nil {
    // A black card behind the pop windows, so A, B and C all sit on black
    let card = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
    card.backgroundColor = .black
    card.isOpaque = true
    card.level = .floating
    card.ignoresMouseEvents = true
    card.orderFrontRegardless()
    try await Task.sleep(nanoseconds: 300_000_000)

    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
    let pid = ProcessInfo.processInfo.processIdentifier
    guard let app = content.applications.first(where: { $0.processID == pid }),
          let display = content.displays.first(where: { $0.displayID == (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) })
    else { print("own app or display not shareable"); exit(1) }
    let top = CGRect(x: rect.minX - screen.frame.minX, y: screen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    rec = CompareRecorder()
    try await rec.start(display: display, app: app, sourceRect: top, scale: screen.backingScaleFactor,
                        to: URL(fileURLWithPath: "\(dir)/compare.mov"))
    try await Task.sleep(nanoseconds: 400_000_000)

    // A: the app's own pop
    let controller = ConfettiController(config: .pop, emissionDuration: 0.08)
    controller.popOrigin = tipGlobal
    controller.popStyle = .party
    controller.fire(on: [screen])
    fireA = CACurrentMediaTime() + ConfettiController.popLead     // it fires after its window is up
    try await Task.sleep(nanoseconds: 3_200_000_000)
    controller.cleanup()

    // B: the film's pop in a real overlay window
    let w = ConfettiWindow(rect: rect, windowLevel: .statusBar)
    w.orderFrontRegardless()
    let root = w.contentView!.layer!
    try await Task.sleep(nanoseconds: UInt64(ConfettiController.popLead * 1e9))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    fireB = CACurrentMediaTime()
    let e = addFilmPop(to: root, tip: tipLocal, scale: screen.backingScaleFactor)
    CATransaction.commit()
    try await Task.sleep(nanoseconds: 80_000_000)
    e.birthRate = 0
    try await Task.sleep(nanoseconds: 2_600_000_000)
    await rec.stop()
    w.orderOut(nil)
    card.orderOut(nil)
    }

    // C: the film's renderer, same pop as B
    let px = CGSize(width: rect.width * 2, height: rect.height * 2)
    let rend = Renderer(pixels: px)
    let stage = CALayer()
    quiet {
        stage.anchorPoint = .zero
        stage.position = .zero
        stage.bounds = CGRect(origin: .zero, size: rect.size)
        stage.transform = CATransform3DMakeScale(2, 2, 1)
        rend.root.addSublayer(stage)
    }
    let offsets = [0.05, 0.12, 0.25, 0.5, 0.9, 1.4]
    let t0 = 0.2
    let burst = Double(env["COMPARE_BURST"] ?? "0.08")!
    var emitter: CAEmitterLayer?
    var saved = 0
    for f in 0..<Int((t0 + 1.6) * 60) {
        let t = Double(f) / 60
        if emitter == nil && t >= t0 { rend.seek(t0); quiet { emitter = addFilmPop(to: stage, tip: tipLocal, scale: 2) } }
        if let e = emitter, t >= t0 + burst, e.birthRate != 0 { rend.seek(t0 + burst); quiet { e.birthRate = 0 } }
        if saved < offsets.count, abs(t - (t0 + offsets[saved])) < 0.5 / 60 {
            writePNG(rend.image(at: t).flippedVertically(), to: "\(dir)/\(prefix)-\(saved).png")
            saved += 1
        } else {
            rend.renderOnly(at: t)
        }
    }
    let lines = ["first \(rec.firstHostTime)", "fireA \(fireA - rec.firstHostTime)", "fireB \(fireB - rec.firstHostTime)",
                 "offsets \(offsets.map { String($0) }.joined(separator: ","))", "frames \(rec.frames)"]
    try lines.joined(separator: "\n").write(toFile: "\(dir)/times.txt", atomically: true, encoding: .utf8)
    print(lines.joined(separator: "\n"))
}
