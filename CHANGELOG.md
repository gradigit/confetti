# Changelog

## [1.5.0] - 2026-12-01

### Added
- `flurry` preset: the snow counterpart of `pop`. One soft shot of ~22 flakes from the mouse
  cursor that drifts, sways and fades in about 4 s, on the cursor's screen only.
  `ConfettiController.stopGracefully()` fades out anything still on screen.
- Menu bar toast (experimental), `--toast` (`--popup` also works): the menu bar grows down into a
  small panel, out of the notch on notched displays. It uses the system material (Liquid Glass on
  macOS 26+, the menu material before), so it takes on the wallpaper's colours like the menu bar,
  and the system label colours, so it works in light and dark mode. Two kinds via `--kind`:
  - `done` leaves after ~6 s, and stays while the pointer is over it.
  - `waiting` stays until `--stop-on-reply` / `--stop-on-modify` fires (2 minutes at most).
  - `--title` and `--message` set the text, and `--on-click <command>` runs when it's clicked.
  - It never takes keyboard focus. `IslandToast` in ConfettiKit.
- `--stop-on-reply`: with `--stop-on-modify` on a Claude Code transcript, stop only when a new
  user message arrives, not on the bookkeeping lines Claude Code appends after a turn.
- Hook: `question` mode for a `PreToolUse` hook with matcher `AskUserQuestion`. Changes to
  `permission` and `stop`:
  - `permission` and `question` default to `flurry`.
  - `--toast` adds the toast with the question, or the command waiting for approval.
  - With `--toast`, a Stop whose reply ends with a question shows the snow and the question toast
    instead of the pop.
  - Clicking a toast brings the session back: the exact Ghostty tab and split, found by the
    session's tty. Other terminals are brought to the front.
- `--focus-tty <tty>`: clicking the toast focuses that Ghostty terminal. The AppleScript is compiled
  while the toast is showing and runs in-process on click: ~0.17 s from click to the right tab,
  against ~0.3 s through `osascript`.

### Changed
- Effects time their animations on their own layer's clock (`convertTime`), so they also work
  inside layer trees that run at another speed.
- The CLI turns off App Nap while it runs. Launched from a hook by launchd it counts as a
  background app, and napping delayed its exit by ~10 s.
- The hook's launchd jobs set `AbandonProcessGroup`, so a toast's click command isn't killed when
  confetti exits right after the click.
- The hook's launchd jobs set `ProcessType: Interactive`. launchd throttles a job's CPU by default,
  and a toast click sometimes took 1–6 s to reach the right tab.
- README rewritten around the launch, with agent install steps; reference material moved to
  `docs/`.

## [1.4.0] - 2026-12-01

### Added
- `pop` preset: a small burst fired from the mouse cursor, on the cursor's screen only, in one
  small click-through window (~45 pieces, ~2 s). Same paper flip and drag as the full confetti.
  Each pop aims in a random upward direction (62–118°).
- Three firing effects at the cursor tip, `--pop-style party|glint|streak`; the default `rotate`
  cycles through them across runs (last one kept in `~/Library/Caches/confetti/last-pop-style`).
  Effects are a handful of Core Animation layers animated once, under a second.
- `ConfettiController.popOrigin` and `popStyle`; `EmissionStyle.pop`; `PopStyle`.
- `hooks/confetti_hook.py`: one script for the Claude Code `Stop` and `PermissionRequest` hooks,
  replacing the inline Stop command and `blizzard-hook.sh` in the README.
  - Skips headless/SDK sessions (transcript `entrypoint` is `sdk-cli`, not `cli`), subagents
    (`agent_id`), and turns under 30 seconds; plays one burst at a time across sessions.
  - One launchd job per session for the permission effect, so a second session's request no longer
    ends the first session's snow (both used the same job label before).
  - Plists written with `plistlib`, so transcript paths containing `&` or `<` no longer break the job.
  - No own sounds: hooks have no controlling terminal, so the old `printf '\a'` never rang.

### Notes
- An emitter cell asked for less than one particle in a short burst emits nothing, so `pop` uses
  one flip-speed group (24 cells, ~2 pieces each) and waits 0.12 s for its new window to reach
  the screen before firing.

## [1.3.2] - 2026-11-28

### Fixed
- Confetti looks like paper again. 1.3.1 kept 1.3.0's drag and fade but lost the per-piece flip:
  pieces held one fixed tilt and spun flat, with the same colour on both sides and one shared sway.
  Each piece now plays a flip strip (full width, edge-on, darker back) through the emitter's
  sprite-sheet frames, starting at a random point, in three flip speeds that each sway at their own
  rhythm. Spin is back to 1.3.0's speed. Still entirely in `CAEmitterLayer`: same particle count,
  no per-frame app work, ~7 MB more memory for the flip strips.

## [1.3.1] - 2026-11-27

### Fixed
- Frame drops with several displays attached. 1.3.0 animated one Core Animation layer per
  particle; with three screens (two QHD) the system compositor fell ~12 fps behind the 1.2.0
  emitter. Confetti now runs in `CAEmitterLayer` again, keeping the drag, sway, fade and 3D
  tumbling through the emitter's private behaviors (`drag`, `wave`, `valueOverLife`, plane
  particles with per-particle mass). Falls back to the plain 1.2.0 emitter if those are missing.
- Launch CPU back to 1.2.0 levels (~60 ms per burst; 1.3.0 was 70–140 ms).

## [1.3.0] - 2026-11-20

### Changed
- Confetti presets (default, subtle, intense, fireworks) use a new burst engine instead of
  `CAEmitterLayer`: velocity-proportional air drag, sideways sway, and a 3D flip with a darker
  back face. The burst is simulated once at launch (~4 ms) and committed to Core Animation as
  keyframe animations, so the app does no per-frame work.
- Lower GPU use than 1.2.0 (11% vs 16% system-wide during a default burst on an M4 MacBook Air)
  and the overlay exits ~0.3 s sooner. About 30 ms more CPU at launch.
- Existing physics flags and config-file fields keep working; they're mapped onto the new physics,
  calibrated so the defaults keep the same overall look. `scaleSpeed` and `alphaSpeed` now apply to
  `snow` only.

### Added
- `ConfettiController.onComplete` and `duration`: completion fires when the last particle is gone.

### Fixed
- Overlays stayed up a few hundred ms after the animation ended: `asyncAfter` on an idle app fires
  ~5% late. Exit, `--duration` and the snow emission stop now use precise timers.
- Particle size depended on the main display's scale (2× design size on Retina). Burst images are
  drawn at the target display's pixel scale.

## [1.0.0] - 2026-01-31

### Added
- Initial release
- ConfettiKit library with configurable particle system
- CLI executable with screen selection, duration, and intensity options
- Physics flags: --birth-rate, --velocity, --gravity, --spin, --scale, --lifetime
- Presets: default, subtle, intense, snow, fireworks
- Config file support (~/.config/confetti/config.json) with --save-config
- Multi-monitor support
- Hardware-accelerated rendering via CAEmitterLayer
- Texture caching with CGContext fallback for headless environments
- 8 colors, 3 shapes (rectangle, triangle, circle)
- Input validation and error messages for CLI arguments
- Main thread preconditions on public API
- Cancellable emission timer to prevent cleanup races
- Emission styles: `.cannons` (corner cannons) and `.curtain` (top-edge line emitter)
- Snow preset uses curtain emission with gravity-driven fall and gentle lateral sway

[1.0.0]: https://github.com/gradigit/confetti/releases/tag/v1.0.0
