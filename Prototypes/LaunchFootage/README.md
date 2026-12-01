# LaunchFootage

Makes the launch video (`assets/launch/confetti-launch.mp4`) and stills from the real effects.

1. **Record** a scripted desktop scene on the built-in (notched) display with the real ConfettiKit
   effects. Only this app's windows are captured. Everything runs `SLOWMO`× slower (default 4) so the
   capture gets 60+ frames per scene second even when the window server can't keep up (three
   displays: ~30 fps), then ffmpeg restores the speed:

   ```fish
   cd ~/Projects/confetti/Prototypes/LaunchFootage
   swift build -c release
   .build/release/LaunchFootage /tmp/slow.mov --style party
   ffmpeg -i /tmp/slow.mov -vf "setpts=(PTS-STARTPTS)/4,fps=60" -c:v libx264 -crf 12 -pix_fmt yuv420p /tmp/scene60.mp4
   ```

2. **Film** it with [pritamux/ui-perspective-shots](https://github.com/pritamux/ui-perspective-shots)
   (MIT; needs Google Chrome, ffmpeg, Node). The kit films web pages; here the "page" is the footage,
   one `<img>` swapped per frame (`shots/make_data.py` makes the renderer wait for each frame to decode).

   ```fish
   mkdir -p /tmp/shots; and cd /tmp/shots
   git clone --depth 1 https://github.com/pritamux/ui-perspective-shots /tmp/ups
   cp -r /tmp/ups/skills/ui-perspective-shots/kit kit; cp kit/stage.html index.html
   cp -r ~/Projects/confetti/Prototypes/LaunchFootage/shots/* .
   npm i playwright-core
   mkdir -p frames out; and ffmpeg -i /tmp/scene60.mp4 -q:v 2 frames/f%04d.jpg
   python3 make_data.py
   node kit/flat.cjs                      # check the page
   zsh look.sh look 0.1 1 1.7 2 3 4.3     # contact sheet of shot starts/ends
   node kit/render.cjs video out/confetti-launch.mp4   # ~20 min for 15 s
   SCALE=2 node kit/render.cjs stills 1,2,3,4,5,6      # 3840×2160
   ```

Notes
- Re-measure the footage times in `shots/project.js` after re-recording: each shot must open on
  motion, and the pop appears ~0.2 s after it is fired (the new window's first frame).
- The camera uses a gentler tilt than the kit default (rx 46, rz -38) so particles read.
- `NSWindow(contentRect:screen:)` treats the rect as relative to that screen: pass the global frame
  without `screen:`. Layer-hosting views need `layer` assigned before `wantsLayer`.
