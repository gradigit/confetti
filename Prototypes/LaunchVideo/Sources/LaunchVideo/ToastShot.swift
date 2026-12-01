import AppKit
import QuartzCore
import ScreenCaptureKit
@testable import ConfettiKit

// `LaunchVideo toastshot <dir>`: the real IslandToast at the real notch, over a synthetic wallpaper
// window of ours (so the glass blurs our pixels, not the user's screen). Captures this process's
// windows only, at several moments of the grow-in, for a done and a waiting toast.
@MainActor
func runToastShot(dir: String) async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let screen = NSScreen.screens[0]
    let f = screen.frame
    let area = CGRect(x: f.midX - 420, y: f.maxY - 260, width: 840, height: 260)

    // Wallpaper stand-in, above the menu bar (level statusBar), below the toast (statusBar + 1)
    let bg = NSWindow(contentRect: area, styleMask: .borderless, backing: .buffered, defer: false)
    bg.level = .statusBar
    bg.isOpaque = true
    bg.ignoresMouseEvents = true
    let v = NSView(frame: CGRect(origin: .zero, size: area.size))
    v.wantsLayer = true
    let g = CAGradientLayer()
    g.frame = v.bounds
    g.colors = [rgb(0.13, 0.09, 0.32), rgb(0.55, 0.22, 0.48), rgb(0.95, 0.55, 0.35)]
    g.startPoint = CGPoint(x: 0, y: 1)
    g.endPoint = CGPoint(x: 1, y: 0)
    v.layer!.addSublayer(g)
    for i in 0..<10 {
        let c = CALayer()
        c.frame = CGRect(x: CGFloat(i) * 86 + 10, y: CGFloat((i * 47) % 150) + 40, width: 46, height: 46)
        c.cornerRadius = 23
        c.backgroundColor = CGColor(gray: CGFloat(i % 2), alpha: 0.7)
        v.layer!.addSublayer(c)
    }
    bg.contentView = v
    bg.orderFrontRegardless()
    try await Task.sleep(nanoseconds: 400_000_000)

    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
    let pid = ProcessInfo.processInfo.processIdentifier
    guard let app = content.applications.first(where: { $0.processID == pid }),
          let display = content.displays.first(where: { $0.displayID == (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) })
    else { print("not shareable"); exit(1) }
    let cfg = SCStreamConfiguration()
    cfg.sourceRect = CGRect(x: area.minX - f.minX, y: f.maxY - area.maxY, width: area.width, height: 150)
    cfg.width = Int(area.width * 2)
    cfg.height = 300
    cfg.showsCursor = false
    let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])

    var n = 0
    for (kind, title, sub) in [(IslandToast.Kind.done, "Claude finished", "confetti — Release notes are ready for v1.5.0."),
                               (.waiting, "Claude has a question", "confetti — One more thing: ship it as v1.5.0?")] {
        let toast = IslandToast(kind: kind, title: title, subtitle: sub, near: CGPoint(x: f.midX, y: f.midY))
        let t0 = CACurrentMediaTime()
        toast.show()
        for target in [0.08, 0.16, 0.3, 1.2] {
            while CACurrentMediaTime() - t0 < target { try await Task.sleep(nanoseconds: 5_000_000) }
            let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            writePNG(img, to: "\(dir)/t\(n).png")
            n += 1
        }
        toast.dismiss()
        try await Task.sleep(nanoseconds: 700_000_000)
    }
    bg.orderOut(nil)
}
