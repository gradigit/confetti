# Blizzard preset (experimental)

`confetti -p blizzard`: snow that piles up at the bottom of the screen, and you sweep it away with your mouse.

The other presets use Core Animation's `CAEmitterLayer` for fire-and-forget GPU particles (confetti adds drag, sway and tumbling through the emitter's behaviors). Blizzard uses SpriteKit instead, which gives it per-particle physics, collision detection, and a scene graph. Heavier, but that's what makes the interactive parts possible:

- Snow accumulates into a pile at the bottom of the screen using a height map
- You can sweep the pile away by moving your mouse cursor through it
- A repulsion field around the cursor pushes falling snowflakes aside
- Wind drift via a noise field gives organic movement
- The pile has a glow edge and gradient fill

Blizzard ends automatically when any column of the pile reaches 25% screen height, or when you sweep away enough snow (8% of max pile area). Both trigger a 2-second melt animation where the pile shrinks and fades. You can also set a hard timeout with `--duration`.

Physics flags (`--gravity`, `--velocity`, etc.) are ignored for blizzard: it uses its own tuned SpriteKit physics internally. A warning is printed if you pass them.

```bash
confetti -p blizzard        # Runs until the pile fills or you sweep it away
confetti -p blizzard -d 20  # Hard timeout at 20 seconds, then melts
```

On large high-resolution monitors SpriteKit can get choppy. For hooks, the lighter `flurry` (a small snow cannon at the cursor) or `snow` presets are the better choice.

## Multi-session escalation

Only one blizzard process runs at a time. If a second Claude Code session triggers a permission request while one is already snowing, it joins the existing blizzard instead of spawning another.

Each session gets its own snow layer with a different color and shape:

| Session | Color | Shape | Wind |
|---------|-------|-------|------|
| 1 | Ice blue | Circle | Vertical |
| 2 | Lavender | Hexagon | Left drift |
| 3 | Mint | Star | Right drift |
| 4 | Rose | Diamond | Gusty |

Colors cycle after 4. When you approve or deny a permission (the transcript file changes), that session's snow fades out. Last session gone = full melt, process exits.

Coordination uses a PID file at `/tmp/confetti-blizzard.pid` and `DistributedNotificationCenter`. SIGTERM triggers a graceful melt, not an instant kill.

```bash
# First launch claims ownership, starts blizzard
confetti -p blizzard --stop-on-modify /path/to/transcript.jsonl &

# Second launch detects running blizzard, posts escalation, exits immediately
confetti -p blizzard --stop-on-modify /path/to/other-transcript.jsonl
```

To use it from the Claude Code hook: `~/.claude/hooks/confetti_hook.py permission blizzard`.

## Window level

By default blizzard renders above all windows. You can change this:

```bash
confetti -p blizzard --window-level normal    # Behind active windows
confetti -p blizzard --window-level floating  # Above normal, below menus
confetti -p blizzard --window-level statusBar # Above everything (default)
```

## Status

The core scenarios work (single session, multi-session escalation/de-escalation, SIGTERM, stale PID recovery, file watching). The pastel colors are subtle on dark backgrounds, and there are no automated visual tests (the tests check process lifecycle, not pixels).

## Swift API

```swift
let config = ConfettiConfig.preset(named: "blizzard")!
let controller = ConfettiController(config: config)

// Called once all screens finish their melt animation
controller.onBlizzardComplete = {
    controller.cleanup()
}

controller.fire()

// Optionally stop early: triggers the melt, then onBlizzardComplete
controller.stopSnowing()

// Multi-session: add/remove visual layers
controller.escalateBlizzard(sessionID: "session-1")
controller.deescalateBlizzard(sessionID: "session-1")
```
