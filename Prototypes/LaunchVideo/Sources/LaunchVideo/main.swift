import AppKit
import QuartzCore

// LaunchVideo stills <dir> <t1,t2,…> [--scale 1]    PNGs at those times (the film runs from 0 to get there)
// LaunchVideo video <out.mp4> [--scale 2] [--crf 14] [--preset slow]
//
// Build in debug: the effects come in through @testable import.

_ = NSApplication.shared
let args = CommandLine.arguments
func opt(_ name: String, _ fallback: String) -> String {
    if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
    return fallback
}
guard args.count >= 3 else {
    print("usage: LaunchVideo stills <dir> <t1,t2,…> [--scale 1] | video <out.mp4> [--scale 2] [--crf 14]")
    exit(2)
}
if args[1] == "compare" || args[1] == "toastshot" {
    Task { @MainActor in
        do {
            if args[1] == "compare" { try await runCompare(dir: args[2]) } else { try await runToastShot(dir: args[2]) }
        } catch { print("\(args[1]) failed: \(error)"); exit(1) }
        exit(0)
    }
    NSApplication.shared.run()
}
let scale = CGFloat(Double(opt("--scale", args[1] == "video" ? "2" : "1"))!)
let fps = 60.0
let film = Film(scale: scale)
quiet { film.build() }
let clock = Date()

switch args[1] {
case "stills":
    let dir = args[2]
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let times = args[3].split(separator: ",").compactMap { Double($0) }
    let frames = Dictionary(uniqueKeysWithValues: times.map { (Int(($0 * fps).rounded()), $0) })
    let last = (frames.keys.max() ?? 0) + 1
    film.run(fps: fps, until: Double(last) / fps) { i, t in
        if let label = frames[i] {
            writePNG(film.r.image(at: t).flippedVertically(), to: "\(dir)/t\(String(format: "%05.2f", label)).png")
        } else {
            film.r.renderOnly(at: t)
        }
    }
case "video":
    let out = args[2]
    let size = film.r.size
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    p.arguments = ["-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra",
                   "-s", "\(Int(size.width))x\(Int(size.height))", "-r", "60", "-i", "-",
                   "-vf", "vflip", "-c:v", "libx264", "-preset", opt("--preset", "slow"), "-crf", opt("--crf", "14"),
                   "-pix_fmt", "yuv420p", "-profile:v", "high", "-movflags", "+faststart", out]
    let pipe = Pipe()
    p.standardInput = pipe
    try p.run()
    let bpr = Int(size.width) * 4
    let buffer = UnsafeMutableRawPointer.allocate(byteCount: bpr * Int(size.height), alignment: 64)
    let until = Double(opt("--until", String(film.duration)))!
    film.run(fps: fps, until: until) { i, t in
        film.r.render(at: t, into: buffer, bytesPerRow: bpr)
        pipe.fileHandleForWriting.write(Data(bytesNoCopy: buffer, count: bpr * Int(size.height), deallocator: .none))
        if i % 120 == 0 { print(String(format: "%5.1f s  (%.0f s elapsed)", t, Date().timeIntervalSince(clock))) }
    }
    try pipe.fileHandleForWriting.close()
    p.waitUntilExit()
    print("exit", p.terminationStatus)
default:
    print("unknown mode \(args[1])")
    exit(2)
}
print(String(format: "done in %.1f s", Date().timeIntervalSince(clock)))
