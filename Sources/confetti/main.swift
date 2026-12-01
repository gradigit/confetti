import AppKit
import ConfettiKit

// MARK: - CLI Configuration

struct CLIConfig {
    var duration: Double?  // nil = auto (wait for particles to finish)
    var intensity: Float = 1.0
    var screenIndex: Int?
    var preset: String?
    var configPath: String?
    var saveConfig = false
    var windowLevel: String?
    var stopOnModify: String?
    var stopOnReply = false   // --stop-on-reply: like --stop-on-modify, but only a new user entry counts
    var popStyle: String?   // party, glint, streak, or rotate (default)
    var popup = false       // experimental: toast at the top of the screen
    var popupTitle: String?
    var popupMessage: String?
    var popupKind: String?     // done | waiting (default: waiting for flurry, done otherwise)
    var onClick: String?       // shell command run when the toast is clicked
    var activateApp: String?   // bundle id to bring forward when the toast is clicked
    var focusTTY: String?      // Ghostty terminal (by tty) to bring back when the toast is clicked

    // Physics overrides (nil = use base config value)
    var birthRate: Float?
    var lifetime: Float?
    var velocity: Double?
    var gravity: Double?
    var spin: Double?
    var scale: Double?

    static func parse(_ args: [String]) -> CLIConfig {
        var config = CLIConfig()
        var i = 1
        while i < args.count {
            switch args[i] {
            case "-d", "--duration":
                if i + 1 < args.count, let d = Double(args[i + 1]), d > 0 {
                    config.duration = d
                    i += 1
                } else {
                    fputs("Error: --duration requires a positive number\n", stderr)
                    exit(1)
                }
            case "-i", "--intensity":
                if i + 1 < args.count, let val = Float(args[i + 1]), val >= 0, val <= 1 {
                    config.intensity = val
                    i += 1
                } else {
                    fputs("Error: --intensity requires a number between 0.0 and 1.0\n", stderr)
                    exit(1)
                }
            case "-s", "--screen":
                if i + 1 < args.count, let s = Int(args[i + 1]), s >= 0 {
                    config.screenIndex = s
                    i += 1
                } else {
                    fputs("Error: --screen requires a non-negative integer\n", stderr)
                    exit(1)
                }
            case "-p", "--preset":
                if i + 1 < args.count {
                    let name = args[i + 1]
                    guard ConfettiConfig.preset(named: name) != nil else {
                        fputs("Error: unknown preset '\(name)'. Available: \(ConfettiConfig.presetNames.joined(separator: ", "))\n", stderr)
                        exit(1)
                    }
                    config.preset = name
                    i += 1
                } else {
                    fputs("Error: --preset requires a name (\(ConfettiConfig.presetNames.joined(separator: ", ")))\n", stderr)
                    exit(1)
                }
            case "--birth-rate":
                if i + 1 < args.count, let val = Float(args[i + 1]), val > 0 {
                    config.birthRate = val
                    i += 1
                } else {
                    fputs("Error: --birth-rate requires a positive number\n", stderr)
                    exit(1)
                }
            case "--velocity":
                if i + 1 < args.count, let val = Double(args[i + 1]) {
                    config.velocity = val
                    i += 1
                } else {
                    fputs("Error: --velocity requires a number\n", stderr)
                    exit(1)
                }
            case "--gravity":
                if i + 1 < args.count, let val = Double(args[i + 1]) {
                    config.gravity = val
                    i += 1
                } else {
                    fputs("Error: --gravity requires a number (negative = down)\n", stderr)
                    exit(1)
                }
            case "--spin":
                if i + 1 < args.count, let val = Double(args[i + 1]) {
                    config.spin = val
                    i += 1
                } else {
                    fputs("Error: --spin requires a number\n", stderr)
                    exit(1)
                }
            case "--scale":
                if i + 1 < args.count, let val = Double(args[i + 1]), val > 0 {
                    config.scale = val
                    i += 1
                } else {
                    fputs("Error: --scale requires a positive number\n", stderr)
                    exit(1)
                }
            case "--lifetime":
                if i + 1 < args.count, let val = Float(args[i + 1]), val > 0 {
                    config.lifetime = val
                    i += 1
                } else {
                    fputs("Error: --lifetime requires a positive number\n", stderr)
                    exit(1)
                }
            case "--window-level":
                if i + 1 < args.count {
                    let val = args[i + 1].lowercased()
                    guard ["normal", "floating", "statusbar"].contains(val) else {
                        fputs("Error: --window-level must be normal, floating, or statusBar\n", stderr)
                        exit(1)
                    }
                    config.windowLevel = val
                    i += 1
                } else {
                    fputs("Error: --window-level requires a value (normal, floating, statusBar)\n", stderr)
                    exit(1)
                }
            case "--pop-style":
                let names = PopStyle.allCases.map(\.rawValue) + ["rotate"]
                guard i + 1 < args.count, names.contains(args[i + 1].lowercased()) else {
                    fputs("Error: --pop-style must be one of: \(names.joined(separator: ", "))\n", stderr)
                    exit(1)
                }
                config.popStyle = args[i + 1].lowercased()
                i += 1
            case "--toast", "--popup":
                config.popup = true
            case "--title", "--message", "--app", "--on-click", "--kind", "--focus-tty":
                guard i + 1 < args.count else {
                    fputs("Error: \(args[i]) requires a value\n", stderr)
                    exit(1)
                }
                switch args[i] {
                case "--title": config.popupTitle = args[i + 1]
                case "--message": config.popupMessage = args[i + 1]
                case "--on-click": config.onClick = args[i + 1]
                case "--kind": config.popupKind = args[i + 1].lowercased()
                case "--focus-tty": config.focusTTY = args[i + 1]
                default: config.activateApp = args[i + 1]
                }
                i += 1
            case "--stop-on-reply":
                guard i + 1 < args.count else {
                    fputs("Error: --stop-on-reply requires a transcript path\n", stderr)
                    exit(1)
                }
                config.stopOnModify = args[i + 1]
                config.stopOnReply = true
                i += 1
            case "--stop-on-modify":
                if i + 1 < args.count {
                    config.stopOnModify = args[i + 1]
                    i += 1
                } else {
                    fputs("Error: --stop-on-modify requires a file path\n", stderr)
                    exit(1)
                }
            case "--config":
                if i + 1 < args.count {
                    config.configPath = args[i + 1]
                    i += 1
                } else {
                    fputs("Error: --config requires a file path\n", stderr)
                    exit(1)
                }
            case "--save-config":
                config.saveConfig = true
            case "--presets":
                print("Available presets:")
                for name in ConfettiConfig.presetNames {
                    let c = ConfettiConfig.preset(named: name)!
                    if c.emissionStyle == .pop {
                        print("  \(name.padding(toLength: 12, withPad: " ", startingAt: 0)) small burst at the mouse cursor, styles: \(PopStyle.allCases.map(\.rawValue).joined(separator: ", "))")
                    } else if c.emissionStyle == .blizzard {
                        print("  \(name.padding(toLength: 12, withPad: " ", startingAt: 0)) interactive snow with pile accumulation (SpriteKit)")
                    } else {
                        print("  \(name.padding(toLength: 12, withPad: " ", startingAt: 0)) birth-rate=\(c.birthRate) velocity=\(c.velocity) gravity=\(c.gravity) spin=\(c.spin) scale=\(c.scale)")
                    }
                }
                exit(0)
            case "-h", "--help":
                printHelp()
                exit(0)
            case "-v", "--version":
                print("confetti 1.5.0")
                exit(0)
            default:
                fputs("Unknown option: \(args[i])\n", stderr)
                printHelp()
                exit(1)
            }
            i += 1
        }
        return config
    }

    static func printHelp() {
        print("""
        confetti - Multi-monitor confetti cannon

        Usage: confetti [options]

        Options:
          -d, --duration <seconds>   Duration before exit (default: auto)
          -i, --intensity <0.0-1.0>  Particle intensity (default: 1.0)
          -s, --screen <index>       Screen index (default: all screens)
          -p, --preset <name>        Use a preset configuration
          --window-level <level>     Window level: normal, floating, statusBar (default: statusBar)
          --stop-on-modify <path>    Stop when file is modified (for hook integration)
          --stop-on-reply <path>     Stop when a Claude Code transcript gets a new user entry
          --pop-style <name>         With -p pop: party, glint, streak, or rotate (default: rotate,
                                     cycles through the three on each run)
          --toast                    Experimental: a toast at the top of the screen (grows out of
                                     the notch). --title, --message set its text; --kind done|waiting;
                                     clicking runs --on-click <shell command> or brings --app
                                     <bundle id> forward; --focus-tty <tty> brings back that exact
                                     Ghostty tab (falls back to --on-click). Done toasts hide after ~6 s; waiting
                                     ones stay until --stop-on-reply/--stop-on-modify fires (2 min cap)
          -v, --version              Show version
          -h, --help                 Show this help

        Physics:
          --birth-rate <float>       Particles per second per cell (default: 40)
          --velocity <float>         Initial velocity (default: 1500)
          --gravity <float>          Y acceleration, negative = down (default: -750)
          --spin <float>             Rotation speed (default: 12.0)
          --scale <float>            Particle size (default: 0.8)
          --lifetime <float>         Particle lifetime in seconds (default: 4.5)

        Configuration:
          --config <path>            Config file path (default: ~/.config/confetti/config.json)
          --save-config              Save current settings to config file
          --presets                   List available presets

        Presets: \(ConfettiConfig.presetNames.joined(separator: ", "))

        Blizzard singleton: When -p blizzard is used with --stop-on-modify, the first
        process claims ownership. Subsequent launches escalate with distinct visuals
        (pastel colors, different snowflake shapes). Each session de-escalates when its
        watched file is modified. The last session triggers a melt animation and exit.

        Priority: defaults < config file < preset < CLI flags

        Examples:
          confetti                                  Fire confetti on all screens
          confetti -p intense                       Use intense preset
          confetti -p pop                           Little burst at the mouse cursor
          confetti -p flurry --stop-on-modify f     Snow around the cursor until f changes
          confetti -p blizzard                      Interactive snow with accumulation
          confetti -p blizzard --stop-on-modify f   Stop blizzard when file f changes
          confetti --window-level floating          Use floating window level
          confetti --velocity 2000                  Custom velocity
          confetti -p subtle --spin 20              Preset with override
          confetti --save-config                    Save defaults to config file
        """)
    }
}

// MARK: - Config Resolution

/// Resolves the final ConfettiConfig from defaults, config file, preset, and CLI flags
func resolveConfig(cli: CLIConfig) -> ConfettiConfig {
    // 1. Start with defaults
    var config = ConfettiConfig.default

    // 2. Apply config file (if exists)
    let configPath = cli.configPath ?? ConfigFile.defaultPath
    if let fileData = ConfigFile.load(from: configPath) {
        // If config file specifies a preset, use it as the base
        if let presetName = fileData.preset, let preset = ConfettiConfig.preset(named: presetName) {
            config = preset
        }
        config = ConfigFile.apply(fileData, over: config)
    }

    // 3. Apply preset (overrides config file)
    if let presetName = cli.preset ?? (cli.popup ? "flurry" : nil), let preset = ConfettiConfig.preset(named: presetName) {
        config = preset
    }

    // 4. Apply individual CLI flags (override everything)
    let hasCLIOverrides = cli.birthRate != nil || cli.lifetime != nil || cli.velocity != nil
        || cli.gravity != nil || cli.spin != nil || cli.scale != nil

    if hasCLIOverrides {
        config = ConfettiConfig(
            birthRate: cli.birthRate ?? config.birthRate,
            lifetime: cli.lifetime ?? config.lifetime,
            velocity: cli.velocity.map { CGFloat($0) } ?? config.velocity,
            velocityRange: config.velocityRange,
            emissionRange: config.emissionRange,
            gravity: cli.gravity.map { CGFloat($0) } ?? config.gravity,
            spin: cli.spin.map { CGFloat($0) } ?? config.spin,
            spinRange: config.spinRange,
            scale: cli.scale.map { CGFloat($0) } ?? config.scale,
            scaleRange: config.scaleRange,
            scaleSpeed: config.scaleSpeed,
            alphaSpeed: config.alphaSpeed,
            colors: config.colors,
            shapes: config.shapes,
            emissionStyle: config.emissionStyle
        )
    }

    return config
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: ConfettiController?
    var coordinator: BlizzardCoordinator?
    var transcriptWatcher: TranscriptWatcher?
    var exitTimer: DispatchSourceTimer?
    var cliConfig = CLIConfig()

    /// Keeps App Nap from throttling timers and file events. Launched by launchd from a hook,
    /// confetti counts as a background process; napping delayed the popup's exit by ~10 s.
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                         reason: "on-screen effect")

        cliConfig = CLIConfig.parse(CommandLine.arguments)

        let config = resolveConfig(cli: cliConfig)

        // Handle --save-config
        if cliConfig.saveConfig {
            let path = cliConfig.configPath ?? ConfigFile.defaultPath
            ConfigFile.save(config, to: path)
            NSApp.terminate(nil)
            return
        }

        guard !NSScreen.screens.isEmpty else {
            fputs("Error: no screens available\n", stderr)
            NSApp.terminate(nil)
            return
        }

        let screens: [NSScreen]
        if let index = cliConfig.screenIndex {
            guard index < NSScreen.screens.count else {
                fputs("Error: screen index \(index) out of range (0-\(NSScreen.screens.count - 1))\n", stderr)
                NSApp.terminate(nil)
                return
            }
            screens = [NSScreen.screens[index]]
        } else {
            screens = NSScreen.screens
        }

        // Warn about ignored CLI flags for blizzard preset
        if config.emissionStyle == .blizzard {
            var ignored: [String] = []
            if cliConfig.birthRate != nil { ignored.append("--birth-rate") }
            if cliConfig.lifetime != nil { ignored.append("--lifetime") }
            if cliConfig.velocity != nil { ignored.append("--velocity") }
            if cliConfig.gravity != nil { ignored.append("--gravity") }
            if cliConfig.spin != nil { ignored.append("--spin") }
            if cliConfig.scale != nil { ignored.append("--scale") }
            if cliConfig.intensity != 1.0 { ignored.append("--intensity") }
            if !ignored.isEmpty {
                fputs("Warning: blizzard uses SpriteKit physics; \(ignored.joined(separator: ", ")) ignored\n", stderr)
            }
        }

        let windowLevel: WindowLevel
        switch cliConfig.windowLevel?.lowercased() {
        case "normal": windowLevel = .normal
        case "floating": windowLevel = .floating
        default: windowLevel = .statusBar
        }

        // Blizzard uses BlizzardCoordinator for singleton IPC and session management
        if config.emissionStyle == .blizzard {
            let coord = BlizzardCoordinator(
                screens: screens,
                windowLevel: windowLevel,
                duration: cliConfig.duration
            )
            let isOwner = coord.start(transcriptPath: cliConfig.stopOnModify)
            if !isOwner {
                // Posted escalation to existing owner — exit immediately
                NSApp.terminate(nil)
                return
            }
            self.coordinator = coord
            return
        }

        // Non-blizzard mode
        let emissionDuration: Double
        switch config.emissionStyle {
        case .cannons:
            emissionDuration = 0.15
        case .curtain:
            emissionDuration = 5.0
        case .pop:
            emissionDuration = 0.08     // one quick pop (shorter can end before the first frame)
        case .flurry:
            emissionDuration = 0.08     // one soft shot
        case .blizzard:
            emissionDuration = 0
        }

        controller = ConfettiController(
            config: config,
            angles: .default,
            emissionDuration: emissionDuration,
            intensity: cliConfig.intensity,
            windowLevel: windowLevel
        )
        if config.emissionStyle == .pop {
            controller?.popStyle = PopRotation.style(for: cliConfig.popStyle)
        }
        if cliConfig.duration == nil {
            // Exit as soon as the last particle is gone (unless a popup is still waiting)
            controller?.onComplete = { [weak self] in
                self?.controller?.cleanup()
                if self?.popup == nil { NSApp.terminate(nil) }
            }
        }
        let cursor = NSEvent.mouseLocation
        controller?.fire(on: screens)

        if cliConfig.popup {
            let waiting = cliConfig.popupKind.map { $0 == "waiting" } ?? (config.emissionStyle == .flurry)
            let toast = IslandToast(kind: waiting ? .waiting : .done,
                                    title: cliConfig.popupTitle ?? (waiting ? "Claude needs your input" : "Claude finished"),
                                    subtitle: cliConfig.popupMessage, near: cursor, windowLevel: windowLevel)
            toast.onClick = { [weak self] in
                self?.runClickAction()
                self?.finish()
            }
            toast.show()
            popup = toast
            // Compile the Ghostty focus script now, while the toast animates in (render server), so a
            // click only sends one Apple Event: ~0.15 s to the right tab instead of ~0.5 s via osascript
            if let tty = cliConfig.focusTTY {
                DispatchQueue.main.async { [weak self] in self?.focusScript = Self.ghosttyFocusScript(tty: tty) }
            }
            if !waiting && cliConfig.duration == nil { scheduleDoneToastHide(after: Self.doneToastSeconds) }
        }

        // Non-blizzard --stop-on-modify: watch file and finish on change
        if let watchPath = cliConfig.stopOnModify {
            transcriptWatcher = TranscriptWatcher(path: watchPath, untilUserEntry: cliConfig.stopOnReply)
            transcriptWatcher?.onChange = { [weak self] in self?.finish() }
        }

        // Explicit --duration overrides the automatic exit (the popup waits up to 2 min).
        // Precise timer: asyncAfter on an idle app fires ~5% late.
        let cap = cliConfig.duration ?? (cliConfig.popup && toastWaits ? Self.waitingCap : nil)
        if let duration = cap {
            let timer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + duration, leeway: .milliseconds(1))
            timer.setEventHandler { [weak self] in self?.finish() }
            timer.resume()
            exitTimer = timer
        }
    }

    /// How long flurry / the popup wait for an answer before going away on their own
    static let waitingCap: TimeInterval = 120

    var popup: IslandToast?
    static let doneToastSeconds: TimeInterval = 6
    private var toastWaits: Bool {
        cliConfig.popupKind.map { $0 == "waiting" } ?? (controller?.config.emissionStyle == .flurry)
    }

    /// Hides a "done" toast after `seconds`, waiting while the pointer is over it.
    private func scheduleDoneToastHide(after seconds: TimeInterval) {
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + seconds, leeway: .milliseconds(5))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            if self.popup?.isHovered == true { self.scheduleDoneToastHide(after: 1); return }
            self.finish()
        }
        t.resume()
        hideTimer = t
    }
    private var hideTimer: DispatchSourceTimer?

    private var focusScript: NSAppleScript?

    /// `tell Ghostty to focus the terminal on <tty>, then activate`, compiled; nil for anything that isn't a tty.
    static func ghosttyFocusScript(tty: String) -> NSAppleScript? {
        guard tty.range(of: #"^/dev/ttys?[0-9]+$"#, options: .regularExpression) != nil else { return nil }
        let script = NSAppleScript(source: """
            tell application id "com.mitchellh.ghostty"
                focus (first terminal whose tty is "\(tty)")
                activate
            end tell
            """)
        var error: NSDictionary?
        return script?.compileAndReturnError(&error) == true ? script : nil
    }

    /// Clicking the toast: focus the Ghostty tab (--focus-tty), else run --on-click, or bring --app forward.
    private func runClickAction() {
        if cliConfig.focusTTY != nil {
            var error: NSDictionary?
            if let script = focusScript ?? cliConfig.focusTTY.flatMap(Self.ghosttyFocusScript(tty:)) {
                script.executeAndReturnError(&error)
                if error == nil { return }
            }
        }
        if let cmd = cliConfig.onClick {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", cmd]
            try? p.run()
        } else if let id = cliConfig.activateApp,
                  let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate(options: [])
        }
    }
    private var finishing = false

    /// Ends the run: the popup and anything still on screen fade out, then the process exits.
    func finish() {
        guard !finishing else { return }
        finishing = true
        exitTimer?.cancel()
        transcriptWatcher = nil
        let group = DispatchGroup()
        if let popup {
            group.enter()
            popup.dismiss { group.leave() }
        }
        if let controller {
            group.enter()
            controller.onComplete = { [weak controller] in
                controller?.cleanup()
                group.leave()
            }
            controller.stopGracefully()
        }
        group.notify(queue: .main) { NSApp.terminate(nil) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // PID file cleanup for blizzard coordinator
        coordinator = nil
    }
}

// MARK: - Pop style rotation

/// `--pop-style rotate` (the default) cycles party → glint → streak across runs, remembering the
/// last one in ~/Library/Caches/confetti/last-pop-style.
enum PopRotation {
    static func style(for name: String?) -> PopStyle {
        if let name, let style = PopStyle(rawValue: name) { return style }
        let all = PopStyle.allCases
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("confetti", isDirectory: true)
        let file = dir?.appendingPathComponent("last-pop-style")
        let last = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .flatMap { PopStyle(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let next = last.flatMap { all.firstIndex(of: $0) }.map { all[(all.index(after: $0)) % all.count] } ?? all[0]
        if let dir, let file {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? next.rawValue.write(to: file, atomically: true, encoding: .utf8)
        }
        return next
    }
}

// MARK: - Main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
