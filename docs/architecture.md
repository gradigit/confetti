# How it works

```
┌──────────────────────────────────────────────────────────────┐
│                    ConfettiController                        │
│  - Windows, bursts and emitters across screens               │
│  - Routes to Core Animation or SpriteKit by emission style   │
└────────────────┬─────────────────────┬───────────────────────┘
                 │                     │
    ┌────────────▼────────────┐  ┌─────▼────────────────────┐
    │  Core Animation path    │  │  Blizzard path (SpriteKit)│
    │                         │  │                           │
    │  ConfettiWindow         │  │  BlizzardWindow           │
    │  EmitterBurst (cannons) │  │  BlizzardScene            │
    │  BurstParameters        │  │  BlizzardSessionLayer(s)  │
    │  PopEffect (pop)        │  │  HeightMap                │
    │  FlurryEffect (flurry)  │  │  SKView + physics         │
    │  ConfettiEmitter (snow) │  └──────────┬────────────────┘
    │  IslandToast (toast)    │             │
    └─────────────────────────┘  ┌──────────▼────────────────┐
                                 │  BlizzardCoordinator (CLI) │
                                 │  - PID file singleton      │
                                 │  - DNC escalation IPC      │
                                 │  - TranscriptWatcher(s)    │
                                 └────────────────────────────┘
```

## Performance

Confetti runs in Core Animation's `CAEmitterLayer`: the CPU sets up the cannons, then the system's render server simulates and draws every particle, with no per-frame work in the app. The drag, sway and fade come from the emitter's built-in behaviors (`CAEmitterBehavior`), and the paper flip from its sprite-sheet frames: each piece plays a flip strip from a random starting frame. Both are undocumented Core Animation APIs looked up at runtime; if a future macOS removes them, confetti falls back to 3D tumbling or the plain 1.2.0 emitter. The process exits on a precise timer the moment the last particle is gone. Blizzard is the exception since it needs SpriteKit for per-particle physics and pile interaction. Heavier, but still 60 FPS.

- `pop` and `flurry` use one small click-through window around the cursor, on that screen only. The effects at the cursor tip (flash, rings, speed lines) are a handful of layers animated once, under a second.
- The notch toast is a few layers in one small non-activating panel; its springs and shimmer are Core Animation too.
- Particle images are drawn per colour and shape at the display's pixel scale.
- 1.3.0 animated one Core Animation layer per particle instead. That kept the app idle but cost the compositor more: with three displays attached it ran ~12 fps below the emitter. 1.3.1 went back to the emitter; 1.3.2 restored the per-piece flip inside it. Details in [`research/2026-11-20-confetti-engine-ab.md`](../research/2026-11-20-confetti-engine-ab.md).
- `Prototypes/MetalConfetti/fps-ab.sh` measures real on-screen frame rate between builds.

### Benchmark results

Run `swift build -c release --product benchmark && .build/release/benchmark` to reproduce.

MacBook Air 13" with Apple M4 (10 cores, 24 GB):

| Operation | Median | p95 | Min | Stddev |
|---|---|---|---|---|
| Full fire cycle (1 screen) | 23.28 ms | 28.96 ms | 20.24 ms | 2.58 ms |
| Emitter creation (9 cells) | 13.09 us | 16.03 us | 12.47 us | 1.23 us |
| Emitter creation (4 cells) | 6.32 us | 7.66 us | 6.14 us | 360.9 ns |
| Controller init | 38.2 ns | 40.7 ns | 37.9 ns | 0.7 ns |
| Config creation | 37.7 ns | 38.9 ns | 36.6 ns | 0.5 ns |
| Particle count estimate | 8.5 ns | 9.2 ns | 8.1 ns | 0.4 ns |
| Cell count | 7.0 ns | 7.3 ns | 6.9 ns | 0.1 ns |

### Visual benchmark (5 runs)

| Metric | Value |
|---|---|
| fire() latency (median) | 2.56 ms |
| fire() latency (cold start) | 83.27 ms |
| Average FPS | 60.0 +/- 0.1 |
| 1% low FPS | 60.0 |
| Min FPS (worst run) | 30.0 |
| Dropped frames | 1 / 944 (0.1%) |

First fire() call takes ~83 ms (window creation + initial `CATransaction` flush). After that, ~2.5 ms. One dropped frame out of 944, during window creation on the first run. Runs 2-5 had zero drops at 60 FPS.

These numbers predate the 1.3 engine changes and the `pop`/`flurry` presets.

### Preset overview

| Preset | Cells | Emitters | Particles | Lifetime | Style |
|---|---|---|---|---|---|
| default | 24 | 2 | 288 | 4.5s | cannons |
| subtle | 24 | 2 | 108 | 3.5s | cannons |
| intense | 24 | 2 | 576 | 5.0s | cannons |
| fireworks | 24 | 2 | 720 | 3.0s | cannons |
| pop | 24 | 1 | ~45 | 2.0s | pop (cursor) |
| flurry | 2 | 1 | ~22 | 3.8s | flurry (cursor) |
| snow | 2 | 1 | 1 | 7.0s | curtain |
| blizzard | - | - | ~8/sec | until done | blizzard (SpriteKit) |

*Cannon particles = birthRate x cells x emitters x 0.15s emission duration.*

### Runtime

- ~288 particles per burst (default preset)
- ~12 MB peak memory
- Under 10% CPU during animation
- 60 FPS with under 0.2% dropped frames

## Project structure

```
confetti/
├── Package.swift
├── Sources/
│   ├── ConfettiKit/                  # Reusable library
│   │   ├── ConfettiController.swift  # Orchestrates windows and effects on every screen
│   │   ├── ConfettiConfig.swift      # Config, shapes, emission styles, presets
│   │   ├── BurstParameters.swift     # Config → burst physics
│   │   ├── EmitterBurst.swift        # Cannons: emitter + drag/sway/fade behaviors, paper flip
│   │   ├── PopEffect.swift           # pop: the cursor burst and its tip effects
│   │   ├── FlurryEffect.swift        # flurry: the little snow cannon
│   │   ├── IslandToast.swift         # The notch toast
│   │   ├── ConfettiEmitter.swift     # snow (curtain) and the legacy fallback emitter
│   │   ├── ConfettiWindow.swift      # Transparent click-through overlay window
│   │   ├── BlizzardScene.swift       # Blizzard (SpriteKit)
│   │   ├── BlizzardWindow.swift
│   │   ├── BlizzardSessionStyle.swift
│   │   └── HeightMap.swift
│   ├── confetti/                     # CLI executable
│   │   ├── main.swift
│   │   ├── ConfigFile.swift
│   │   ├── BlizzardCoordinator.swift
│   │   └── TranscriptWatcher.swift
│   └── benchmark/                    # Performance benchmarks
├── hooks/confetti_hook.py            # Claude Code hook
├── Tests/ConfettiKitTests/
└── Prototypes/                       # Experiments, A/B harnesses, the launch-video renderer
```

## The launch video

`Prototypes/LaunchVideo` renders the launch video offscreen, frame by frame, with Core Animation's `CARenderer`, using the real ConfettiKit effects (pop, flurry, cannons, the toast). There is no screen capture involved, so it renders at 4K60 regardless of the displays attached. See its README.
