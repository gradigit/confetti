# ConfettiKit: the Swift package

Add to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/gradigit/confetti.git", from: "1.5.0")
]
```

## Firing

```swift
import ConfettiKit

// Full cannons on every screen
let controller = ConfettiController()
controller.fire()

// A pop from the cursor (or any point, in global screen coordinates)
let pop = ConfettiController(config: .pop, emissionDuration: 0.08)
pop.popStyle = .glint            // .party, .glint, .streak
pop.popOrigin = NSEvent.mouseLocation
pop.fire()

// The little snow cannon; stopGracefully() fades out whatever is still on screen
let flurry = ConfettiController(config: .flurry, emissionDuration: 0.08)
flurry.fire()
flurry.stopGracefully()

// Custom configuration
let config = ConfettiConfig(
    birthRate: 40,
    velocity: 1300,
    colors: [.systemRed, .systemBlue, .systemGreen],
    shapes: [.rectangle, .circle]
)
let custom = ConfettiController(config: config, emissionDuration: 0.2, intensity: 0.8)
custom.fire(on: [NSScreen.main!])

// Cleanup when done
custom.cleanup()
```

Keep a reference to the controller while the effect plays. `onComplete` is called once the last particle is gone; call `cleanup()` after that (or any time, to remove everything at once).

## Notch toast (experimental)

```swift
let toast = IslandToast(kind: .waiting, title: "Claude has a question",
                        subtitle: "confetti — Ship it as v1.5.0?", near: NSEvent.mouseLocation)
toast.onClick = { /* bring your window forward */ }
toast.show()
// later
toast.dismiss()
```

`.done` has a warm icon and a tiny burst; `.waiting` an ice-blue icon with flakes drifting inside. The menu bar grows down into it, out of the notch on notched displays, in the system's glass (or menu) material and label colours. It never takes keyboard focus.

## Configuration options

```swift
ConfettiConfig(
    birthRate: 40,        // Particles per second per cell
    lifetime: 4.5,        // Particle lifetime in seconds
    velocity: 1500,       // Initial velocity
    velocityRange: 450,   // Velocity variation
    emissionRange: .pi * 0.4,  // Spread angle (~72°)
    gravity: -750,        // Y acceleration (negative = down)
    spin: 12.0,           // Rotation speed
    spinRange: 20.0,      // Rotation variation
    scale: 0.8,           // Particle size
    scaleRange: 0.2,      // Size variation
    scaleSpeed: -0.1,     // Scale change over time (snow only)
    alphaSpeed: -0.15,    // Fade out speed (snow only; confetti fades over its last 0.8 s)
    colors: [...],        // Array of NSColor
    shapes: [...],        // Array of ConfettiShape
    emissionStyle: .cannons // .cannons, .curtain (snow), .blizzard, .pop, .flurry
)
```

The physics fields keep emitter-style units and are mapped onto the drag-based burst physics in `BurstParameters`; the defaults reproduce the tuned look.

Presets: `.default`, `.subtle`, `.intense`, `.fireworks`, `.snow`, `.blizzard`, `.pop`, `.flurry`, or `ConfettiConfig.preset(named:)`.

Blizzard has its own API (`onBlizzardComplete`, `stopSnowing()`, multi-session layers): see [blizzard.md](blizzard.md).
