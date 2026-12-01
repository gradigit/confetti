# LaunchVideo

Renders the ~30 s launch video offscreen, frame by frame, with Core Animation's `CARenderer`. Everything
on screen is a layer tree, and the effects are the real ConfettiKit code (`pop`, `flurry`, the cannons,
the notch toast), reached through `@testable import`, so **build in debug**.

No screen capture: the root layer runs at speed 0 and its `timeOffset` is the clock, so every
animation and emitter sees exactly the frame's time. It renders 4K60 at ~100 frames/s on an M4, no
matter how many displays are attached.

```fish
cd ~/Projects/confetti/Prototypes/LaunchVideo
swift build
.build/debug/LaunchVideo stills /tmp/lv 1.2,4.5,13.4 --scale 1       # preview PNGs (1080p)
.build/debug/LaunchVideo video /tmp/launch-4k.mp4 --scale 2           # 4K60 master (~3 min with x264 slow)
zsh deliver.sh /tmp/launch-4k.mp4 ../../assets/launch ../../docs/media # X / GitHub cuts, stills, README media
```

Files
- `Renderer.swift`: `CARenderer` into a Metal texture; the readback is bottom row first (`vflip`).
- `Kit.swift`: easing, springs, Core Text text images, the vector cursor, the camera, `TimeMap` (slow
  motion per world: the world layer's `timeOffset` = L(t) − t), backdrop and grain.
- `Effects.swift`: the real effects added to a film layer, with their burst windows closed by timeline
  events (scheduled through the world's `TimeMap`).
- `Film.swift`: the timeline, the backdrop and scene 3 (Claude Code on a Mac).
- `CursorStage.swift`: scenes 1, 2 and 5 (cold open, the three pop styles, end card).
- `Displays.swift`: scene 4 (the cannons, then three displays in perspective).

Accuracy (checked 2026-12-01)
- `LaunchVideo compare <dir>` puts three pops side by side on black, lined up by host time:
  - A is the app itself (`ConfettiController`, `-p pop` party), on screen.
  - B is the film's pop code in a real overlay window, on screen.
  - C is this renderer.
  
  A and B are recorded with ScreenCaptureKit, this process's windows only, and the comparison shows
  a black card on the built-in display for ~7 s.
- Timing, reach, spread, piece size and the tip effects match.
- Piece count did not match at first. The renderer releases pieces in whole frame steps, and a burst
  closed at exactly 0.08 s showed ~20 pieces against ~40 on screen. On screen the app's stop lands
  about a frame later. `Effects.screenLag` (0.02 s) closes every burst that much later, which brings
  the count to 41 against the screen's 40. This was measured for the pop only; the same lag is
  applied to the snow cannon and the cannons.
- Staging that differs from real use:
  - The camera zooms in on the cursor scenes.
  - The close-ups of the three pop styles run 4× slower, and say so on screen. The cold open, the
    rapid fire, the desk scene, the cannons and the end card run at real speed.
- Matching real use:
  - The cursor is the real arrow's size (`Cursor.real`).
  - Pops and snow are clipped to the same overlay window the app opens (`Effects.window`).
  - The desk scene uses a measured MacBook screen: 1710 pt wide, 37.5 pt top inset, 208 pt notch.
  - The only click is the one on the toast. The app never needs a click to pop.

Gotchas
- Effects time themselves with `layer.convertTime(CACurrentMediaTime(), from: nil)`; add them after
  `seek(t)` to the layer they belong to, and close burst windows with timeline events.
- `IslandView` sets up its inner snow when it is built, before it joins the tree: re-time it after
  adding (see `Effects.toast`).
- Text and particle textures are drawn at render scale × the camera's largest zoom, or close-ups go soft.
- Emitters need every frame rendered in order (`stills` runs the film from 0 and renders without
  reading back the frames it doesn't save).
