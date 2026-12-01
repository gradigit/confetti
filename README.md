# confetti

Little celebrations for your Mac and Claude Code. A pop of confetti from your cursor when Claude finishes, a little snow when it needs you, and the full cannons on every display when you want to go all out.

[![Release](https://img.shields.io/github/v/release/gradigit/confetti)](https://github.com/gradigit/confetti/releases/latest)
![macOS 12+](https://img.shields.io/badge/macOS-12%2B-blue)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

https://github.com/user-attachments/assets/596a159f-1365-4c9f-b8f9-b17b85efd130

```bash
brew install gradigit/tap/confetti

confetti -p pop     # a little pop from your cursor
confetti            # the full cannons, on every display
```

Then [hook it up to Claude Code](#claude-code-hooks), or paste this into Claude Code and let it do the setup:

```text
Install confetti from https://github.com/gradigit/confetti and set up its Claude Code hooks.
Follow the "Agent install steps" section of its README exactly: install with Homebrew, check
`confetti --version`, then ask me which effects I want before changing ~/.claude/settings.json.
Back up settings.json first, and add to the existing hooks; never replace them.
```

## What's new in 1.5

<table>
<tr>
<td width="50%"><img src="docs/media/question.jpg" alt="Snow from the cursor and the question panel under the notch"></td>
<td width="50%"><img src="docs/media/toast.jpg" alt="The menu bar grown into a glass panel: Claude finished"></td>
</tr>
<tr>
<td><b>A little snow when Claude needs you.</b> When Claude asks you something or waits for a permission, a small shot of snow comes from your cursor, and the question shows up top.</td>
<td><b>The menu bar opens up</b> (experimental, <code>--toast</code>). It grows down out of the notch in the system's glass, so it takes on your wallpaper's colours, and says what happened.</td>
</tr>
<tr>
<td width="50%"><img src="docs/media/jump.jpg" alt="The Claude Code session's terminal brought back to the front after clicking the panel"></td>
<td width="50%"><img src="docs/media/pop.jpg" alt="The party pop at the cursor, slowed down"></td>
</tr>
<tr>
<td><b>Click it to go back.</b> Clicking the panel takes you to that session: the exact tab and split in Ghostty, in about 0.2 s. Other terminals come to the front.</td>
<td><b>Pops, from 1.4.</b> When Claude finishes, a little burst from your cursor, in one of three styles: party, glint or streak.</td>
</tr>
</table>

- `confetti -p flurry`: the snow cannon on its own.
- Claude Code hooks: a `question` mode for the `AskUserQuestion` tool. A reply that ends with a question gets the snow and the question instead of a pop. Each session waits on its own.
- `--toast`, `--kind`, `--title`, `--message`, `--on-click`, `--focus-tty` and `--stop-on-reply` for your own scripts.
- Faster and steadier: no more App Nap delay when a hook starts confetti, and no launchd throttling of the click.

Everything is in the [changelog](CHANGELOG.md).

## What you get

### A pop from your cursor

<p align="center">
  <img src="docs/media/hero.webp" alt="Confetti bursting from the mouse cursor in three styles: party, glint and streak" width="100%">
</p>

`confetti -p pop` fires a small burst from the tip of your mouse cursor, on that screen only. It's hard to miss, and much less in the way than full-screen confetti. Each pop aims in a new upward direction, and it rotates through three effects at the tip:

- **party**: a flash, cartoon pop lines and a wisp of smoke
- **glint**: a soft bloom, a hairline ring and twinkling glitter
- **streak**: a bright core with speed lines blasting out

Pick one with `--pop-style party|glint|streak`; the default `rotate` takes turns.

### Snow when Claude needs you

`confetti -p flurry` is the snow counterpart: one soft shot of snow from the cursor that drifts, sways and melts away in a few seconds. The Claude Code hook uses it when Claude asks you something or waits for a permission.

### The menu bar opens up (experimental)

With `--toast`, the menu bar grows down into a small glass panel, out of the notch on a MacBook, with what happened. It's the system's own material (Liquid Glass on macOS 26 and later), so it takes on your wallpaper's colours like the menu bar does: "Claude finished" and the first line of its reply, or the question it's asking you. Click it to jump straight back to that session: the exact tab and split in Ghostty; other terminals come to the front. It never takes keyboard focus. "Done" toasts leave after a few seconds (they stay while you hover); question toasts stay until you answer.

### Or go all out

![Confetti cannons firing on three displays at once](docs/media/displays.jpg)

`confetti` fires cannons from the bottom corners of every connected display at once. The pieces move like paper: air drag, sway, and a flip that shows a darker back as each one turns over. Presets: `subtle`, `intense`, `fireworks`, and `snow` from the top edge. There's also [`blizzard`](docs/blizzard.md), where snow piles up and you sweep it away with your mouse.

All of it runs in Core Animation's render server: the app sets things up and then does no work per frame. [How it works](docs/architecture.md).

## Install

```bash
brew install gradigit/tap/confetti
```

<details>
<summary>Download the binary or build from source</summary>

Universal binary (Apple silicon + Intel) from [Releases](https://github.com/gradigit/confetti/releases/latest):

```bash
curl -fsSL https://github.com/gradigit/confetti/releases/download/v1.5.0/confetti-1.5.0.tar.gz | tar xz
mkdir -p ~/.local/bin
install -S -m 755 confetti ~/.local/bin/confetti
```

From source (needs Xcode or the Command Line Tools):

```bash
git clone https://github.com/gradigit/confetti.git
cd confetti
swift build -c release
install -S -m 755 .build/release/confetti ~/.local/bin/confetti
```

Use `install`, not `cp`: copying over an existing binary in place keeps macOS's cached code signature for that file, and the new binary gets killed at launch.

Make sure `~/.local/bin` is on your `PATH`.
</details>

## Claude Code hooks

[`hooks/confetti_hook.py`](hooks/confetti_hook.py) drives all three hooks. Install it:

```bash
mkdir -p ~/.claude/hooks
curl -fsSL https://raw.githubusercontent.com/gradigit/confetti/main/hooks/confetti_hook.py -o ~/.claude/hooks/confetti_hook.py
chmod +x ~/.claude/hooks/confetti_hook.py
```

Then add to `~/.claude/settings.json` (merge with any hooks you already have):

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "~/.claude/hooks/confetti_hook.py stop pop --toast" }] }
    ],
    "PermissionRequest": [
      { "hooks": [{ "type": "command", "command": "~/.claude/hooks/confetti_hook.py permission --toast" }] }
    ],
    "PreToolUse": [
      { "matcher": "AskUserQuestion",
        "hooks": [{ "type": "command", "command": "~/.claude/hooks/confetti_hook.py question --toast" }] }
    ]
  }
}
```

- **Stop**: a pop at your cursor when Claude finishes a turn that took at least 30 seconds. Quick replies, subagents and headless runs (`claude -p`, SDK scripts, background jobs) are skipped, and only one burst plays at a time across sessions. With `--toast`, a reply that ends with a question gets the snow and the question toast instead.
- **PermissionRequest** and **PreToolUse** (`AskUserQuestion`): a little snow from your cursor, and with `--toast` the question or the command waiting for approval, which stays until you answer (2 minutes at most). Each session gets its own, so answering in one session doesn't end another's.
- `--toast` is experimental: drop it for the effects alone.
- The second argument picks the preset: `stop` alone fires the full cannons; `stop fireworks`, `permission snow` or `permission blizzard` ([shared across sessions](docs/blizzard.md#multi-session-escalation)) work too.
- No sounds of its own: Claude Code's notification is the sound.
- Effects start as launchd jobs, because Claude Code can kill a hook's child processes when the hook exits. Set `CONFETTI_BIN` if confetti isn't in `~/.local/bin`, on `PATH`, or in Homebrew's bin.

How it tells sessions apart: interactive sessions write `"entrypoint": "cli"` into their transcript, headless ones `"sdk-cli"`. The hook reads the transcript's tail and the time of your last prompt (~0.1 s even on large transcripts).

## Usage

```bash
confetti                       # cannons on every display
confetti -p pop                # a pop from the cursor (rotates party / glint / streak)
confetti -p pop --pop-style glint
confetti -p flurry             # a little snow from the cursor
confetti -p intense            # presets: subtle, intense, fireworks, snow, blizzard
confetti -p pop --toast --title "Build done" --message "All 62 tests passed"
confetti --velocity 2000 --gravity -500   # custom physics
confetti -p intense --save-config         # make it your default
confetti --presets             # list presets with their values
```

### Presets

| Preset | What it does |
|--------|-------------|
| `default` | Confetti cannons from the bottom corners of every display |
| `subtle` | Fewer pieces, slower, understated |
| `intense` | More pieces, faster, bigger |
| `fireworks` | Fast burst, heavy gravity |
| `pop` | A small burst from the mouse cursor, on that screen only; `party`, `glint` or `streak` effects at the tip |
| `flurry` | A small, soft shot of snow from the mouse cursor |
| `snow` | Snow falling from the top edge |
| `blizzard` | Snow that piles up; sweep it away with your mouse ([details](docs/blizzard.md)) |

### Options

| Option | Description | Default |
|--------|-------------|---------|
| `-p, --preset` | Use a preset | default |
| `-d, --duration` | Seconds before exit | when the last piece is gone |
| `-i, --intensity` | Particle intensity (0.0–1.0) | 1.0 |
| `-s, --screen` | Screen index (0 = primary) | all |
| `--pop-style` | With `pop`: `party`, `glint`, `streak` or `rotate` | rotate |
| `--toast` | Also show the notch toast (experimental; `--popup` works too) | off |
| `--kind` | Toast kind: `done` (leaves after ~6 s) or `waiting` (stays until stopped, 2 min max) | `waiting` with `flurry`, otherwise `done` |
| `--title`, `--message` | Toast text | "Claude finished" or "Claude needs your input" / none |
| `--on-click` | Shell command to run when the toast is clicked | – |
| `--focus-tty` | Clicking the toast brings back the Ghostty tab/split on this tty (falls back to `--on-click`) | – |
| `--stop-on-modify <file>` | Stop when the file grows | – |
| `--stop-on-reply` | With `--stop-on-modify` on a Claude transcript: stop only when you send a new message | – |
| `--window-level` | `normal`, `floating` or `statusBar` | statusBar |
| `--config <file>`, `--save-config` | Read or write `~/.config/confetti/config.json` | – |
| `-v, --version`, `-h, --help` | | |

### Physics flags

These keep emitter-style units and are mapped onto the drag-based physics (the defaults reproduce the tuned look). Blizzard ignores them.

| Flag | Description | Default |
|------|-------------|---------|
| `--birth-rate` | Particles per second per cell | 40 |
| `--velocity` | Initial velocity | 1500 |
| `--gravity` | Y acceleration (negative = down) | -750 |
| `--spin` | Rotation speed | 12.0 |
| `--scale` | Particle size | 0.8 |
| `--lifetime` | Particle lifetime (seconds) | 4.5 |

### Config file

`confetti --save-config` writes your preset and overrides to `~/.config/confetti/config.json`; every field is optional:

```json
{
  "birthRate": 60,
  "emissionStyle": "curtain",
  "gravity": -900,
  "lifetime": 5.0,
  "scale": 1.0,
  "spin": 16.0,
  "velocity": 2000
}
```

Priority: defaults < config file < preset < CLI flags.

## More

- **[Shell, Raycast, Shortcuts and more](docs/automation.md)**: a pop when a long terminal command finishes (zsh and fish), aliases, a Claude Code skill, AppleScript.
- **[Swift package](docs/swift.md)**: `ConfettiKit` for your own app, including the pop, the snow cannon and the toast.
- **[How it works](docs/architecture.md)**: the emitter engine, performance numbers, project layout.
- **[Blizzard](docs/blizzard.md)**: the interactive snow pile and its multi-session mode.

## Agent install steps

> For AI coding agents installing confetti for a user. Run each step, check its result, and stop to ask if a check fails.

1. **Install the binary.**
   ```bash
   brew install gradigit/tap/confetti
   confetti --version
   ```
   Expect `confetti 1.5.0` or later. Without Homebrew, use the download in [Install](#install).

2. **Show the user what it looks like** (each exits on its own in a few seconds):
   ```bash
   confetti -p pop && confetti -p flurry
   ```

3. **Ask the user**, one question at a time:
   - "When I finish a task: a **pop** at your cursor (recommended), the full **cannons** (`default`, `subtle`, `intense`, `fireworks`), or nothing?"
   - "When I need you (a question or a permission): a little **snow** at your cursor (`flurry`, recommended), `snow` from the top edge, `blizzard` (heavier), or nothing?"
   - "Do you also want the **toast** from the notch that says what happened and takes you back to the session when clicked? It's experimental."

4. **Install the hook script.**
   ```bash
   mkdir -p ~/.claude/hooks
   curl -fsSL https://raw.githubusercontent.com/gradigit/confetti/main/hooks/confetti_hook.py -o ~/.claude/hooks/confetti_hook.py
   chmod +x ~/.claude/hooks/confetti_hook.py
   echo '{}' | ~/.claude/hooks/confetti_hook.py stop; echo "exit $?"
   ```
   Expect `exit 0` and nothing else.

5. **Back up and merge the hooks** into `~/.claude/settings.json`. Set `STOP`, `WAIT` and `TOAST` from the answers (`STOP=""` for the cannons, `TOAST=""` for no toast; leave out a hook the user doesn't want). This adds only missing entries and leaves every existing hook alone:
   ```bash
   cp ~/.claude/settings.json ~/.claude/settings.json.bak 2>/dev/null
   STOP=pop WAIT=flurry TOAST=--toast python3 - <<'EOF'
   import json, os
   p = os.path.expanduser("~/.claude/settings.json")
   s = json.load(open(p)) if os.path.exists(p) else {}
   h = "~/.claude/hooks/confetti_hook.py"
   stop, wait, toast = (os.environ[k] for k in ("STOP", "WAIT", "TOAST"))
   want = {
       "Stop": (None, f"{h} stop {stop} {toast}"),
       "PermissionRequest": (None, f"{h} permission {wait} {toast}"),
       "PreToolUse": ("AskUserQuestion", f"{h} question {wait} {toast}"),
   }
   hooks = s.setdefault("hooks", {})
   for event, (matcher, cmd) in want.items():
       groups = hooks.setdefault(event, [])
       if any("confetti_hook.py" in x.get("command", "") for g in groups for x in g.get("hooks", [])):
           continue
       group = {"hooks": [{"type": "command", "command": " ".join(cmd.split())}]}
       if matcher:
           group["matcher"] = matcher
       groups.append(group)
   json.dump(s, open(p, "w"), indent=2)
   print(json.dumps({k: hooks[k] for k in want}, indent=2))
   EOF
   ```
   Show the user the printed hooks.

6. **Done.** Hooks are read when a session starts, so the effects begin in the next Claude Code session. A turn has to take 30 seconds or more before Stop pops.

Optional extras to offer: [a pop when a long terminal command finishes](docs/automation.md#when-a-long-command-finishes) (zsh or fish).

## Development

```bash
swift build              # debug build
swift build -c release   # release build
swift test               # tests (needs Xcode)
```

Contributions welcome: open an issue or a pull request.

## License

MIT, see [LICENSE](LICENSE).

## Acknowledgments

- Inspired by [Raycast's confetti](https://raycast.com), which only fires on one display, needs Raycast, and is closed source. This is standalone, multi-monitor and MIT licensed.
- Built on Core Animation's `CAEmitterLayer`, with SpriteKit for blizzard.
- [NSHipster's CAEmitterLayer writeup](https://nshipster.com/caemitterlayer/) was a useful reference.
