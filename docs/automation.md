# More ways to trigger confetti

`confetti` exits on its own once the last particle is gone, so you can call it from anything that runs a shell command. Paths below assume Homebrew or `~/.local/bin`; use `$(which confetti)` if yours lives elsewhere.

## Shell

Wrap the binary so it always returns instantly (`.zshrc`):

```bash
confetti() { (command confetti "$@" &) 2>/dev/null }
```

Aliases:

```bash
alias gpush='git push && confetti -p pop'
alias cbuild='swift build && confetti -p pop'
alias deploy='./deploy.sh && confetti -p intense'
```

### When a long command finishes

A pop at the cursor after any command that ran for 30 seconds or more. Interactive programs (editors, `ssh`, `claude`, …) are skipped so quitting them doesn't pop.

zsh (`~/.zshrc`):

```bash
autoload -Uz add-zsh-hook
__confetti_skip() { [[ $1 =~ '^(claude|codex|vim|nvim|vi|nano|less|man|ssh|top|htop|tmux|watch)( |$)' ]] }
__confetti_preexec() { __cmd_start=$EPOCHSECONDS; __cmd_line=$1 }
__confetti_precmd() {
  if [[ -n $__cmd_start ]] && (( EPOCHSECONDS - __cmd_start >= 30 )) && ! __confetti_skip "$__cmd_line"; then
    (command confetti -p pop &) 2>/dev/null
  fi
  unset __cmd_start __cmd_line
}
add-zsh-hook preexec __confetti_preexec
add-zsh-hook precmd __confetti_precmd
```

fish (`~/.config/fish/config.fish`):

```fish
function __confetti_postexec --on-event fish_postexec
    test $CMD_DURATION -ge 30000; or return
    string match -qr '^(claude|codex|vim|nvim|vi|nano|less|man|ssh|top|htop|tmux|watch)( |$)' -- $argv[1]; and return
    command confetti -p pop >/dev/null 2>&1 &
    disown
end
```

## Claude Code skill

A personal skill at `~/.claude/skills/confetti/SKILL.md`:

```markdown
---
name: confetti
description: Fire a confetti celebration on the user's Mac. Use when the user asks to celebrate, or says "confetti" or "party".
---

Run `confetti` for the full cannons, or `confetti -p pop` for a small burst at the mouse cursor.
```

For confetti when Claude finishes a task, use the hooks in the [README](../README.md#claude-code-hooks) instead.

## Raycast / Alfred

A script command or workflow that runs:

```bash
#!/bin/bash
confetti
```

## Shortcuts, AppleScript, Automator

Shortcuts and Automator: a "Run Shell Script" action with `confetti` (any flags work, e.g. `confetti -p intense -d 3`).

AppleScript:

```applescript
do shell script "confetti -p snow &"
```

(`do shell script` runs with a minimal `PATH`: use the full path, e.g. `/opt/homebrew/bin/confetti`.)

## After a script succeeds

```bash
#!/bin/bash
./build.sh && confetti -p pop &
```
