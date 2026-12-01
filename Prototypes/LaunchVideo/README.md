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

Gotchas
- Effects time themselves with `layer.convertTime(CACurrentMediaTime(), from: nil)`; add them after
  `seek(t)` to the layer they belong to, and close burst windows with timeline events.
- `IslandView` sets up its inner snow when it is built, before it joins the tree: re-time it after
  adding (see `Effects.toast`).
- Text and particle textures are drawn at render scale × the camera's largest zoom, or close-ups go soft.
- Emitters need every frame rendered in order (`stills` runs the film from 0 and renders without
  reading back the frames it doesn't save).
