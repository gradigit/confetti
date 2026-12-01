#!/usr/bin/env python3
"""Confetti and snow for Claude Code hooks.

    confetti_hook.py stop [preset]                  Stop hook: confetti when a turn of real work finishes
    confetti_hook.py permission [preset] [--popup]  PermissionRequest hook: snow while Claude waits for you
    confetti_hook.py question [preset] [--popup]    PreToolUse hook (matcher AskUserQuestion): same,
                                                    the moment Claude asks you something

Presets default to the cannons (`stop`) and `flurry` (`permission`, `question`: snow around the
cursor). `--toast` (experimental; `--popup` also works) adds a toast: the menu bar grows down into a
small glass panel (out of the notch on a MacBook) saying "Claude finished" with the first line of
the reply, or showing the question / the command waiting for permission. Clicking it brings that session back: the exact tab and split in
Ghostty (found by the session's tty, via Ghostty's AppleScript); other terminals are brought to the
front. When a reply ends with a question, Stop shows the waiting toast + snow instead of the pop.
Install:

    mkdir -p ~/.claude/hooks
    curl -fsSL https://raw.githubusercontent.com/gradigit/confetti/main/hooks/confetti_hook.py -o ~/.claude/hooks/confetti_hook.py
    chmod +x ~/.claude/hooks/confetti_hook.py

then point the hooks in ~/.claude/settings.json at it (see the README).

Rules:
- Interactive sessions only. Headless / SDK runs (`claude -p`, classifiers, agent harnesses) write
  `"entrypoint": "sdk-cli"` in their transcript; interactive ones write `"cli"`. Anything else is skipped.
- Stop: skipped for subagents (`agent_id` set), stop-hook continuations, turns shorter than
  MIN_TURN_SECONDS, and while another burst is still on screen (one at a time across sessions).
- Permission / question: one effect per session, so one session's request doesn't end another
  session's, and a question that also triggers a permission request doesn't restart it. It stops
  when the transcript changes (you answered); `flurry` and the popup give up after 2 minutes.
- No sounds of its own: Claude Code's own notification is the sound. (Hooks have no terminal,
  so a `printf '\\a'` bell from a hook never rings.)

Effects are started as launchd jobs: hook child processes can be killed when the hook exits.
"""
import json
import os
import plistlib
import shlex
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone

JOB_DIR = os.path.expanduser("~/.cache/confetti-hooks")
BURST_LABEL = "com.confetti.burst"
SNOW_PREFIX = "com.confetti.snow."
MIN_TURN_SECONDS = 30
TAIL_BYTES = 4 << 20


def confetti_binary():
    """Absolute path to confetti (launchd jobs don't get the shell's PATH)."""
    candidates = [os.environ.get("CONFETTI_BIN"), os.path.expanduser("~/.local/bin/confetti"),
                  shutil.which("confetti"), "/opt/homebrew/bin/confetti", "/usr/local/bin/confetti"]
    for c in candidates:
        if c and os.access(c, os.X_OK):
            return c
    return None


def transcript_rows(path):
    """Rows from the end of the transcript, newest last."""
    try:
        size = os.path.getsize(path)
        with open(path, "rb") as f:
            f.seek(max(0, size - TAIL_BYTES))
            data = f.read()
    except OSError:
        return []
    rows = []
    for line in data.splitlines()[1 if size > TAIL_BYTES else 0:]:   # first line may be cut
        try:
            rows.append(json.loads(line))
        except ValueError:
            pass
    return rows


def entrypoint(rows):
    for r in reversed(rows):
        if r.get("entrypoint"):
            return r["entrypoint"]
    return None


def is_prompt(r):
    """A user message that starts a turn (not a tool result, meta line or subagent line)."""
    if r.get("type") != "user" or r.get("isMeta") or r.get("isSidechain"):
        return False
    content = (r.get("message") or {}).get("content")
    if isinstance(content, str):
        return not content.startswith(("<local-command", "<command-name>"))
    if isinstance(content, list):
        types = {c.get("type") for c in content if isinstance(c, dict)}
        return "tool_result" not in types and bool(types & {"text", "image"})
    return False


def turn_seconds(rows):
    for r in reversed(rows):
        if is_prompt(r) and r.get("timestamp"):
            start = datetime.fromisoformat(r["timestamp"].replace("Z", "+00:00"))
            return (datetime.now(timezone.utc) - start).total_seconds()
    return None


def job_pid(label):
    """PID of a running launchd job, 0 if loaded but finished, None if not loaded."""
    out = subprocess.run(["launchctl", "list", label], capture_output=True, text=True)
    if out.returncode != 0:
        return None
    m = re.search(r'"PID" = (\d+);', out.stdout)
    return int(m.group(1)) if m else 0


def start_job(label, args):
    os.makedirs(JOB_DIR, exist_ok=True)
    path = os.path.join(JOB_DIR, label + ".plist")
    subprocess.run(["launchctl", "remove", label], capture_output=True)
    with open(path, "wb") as f:   # plistlib escapes paths with & or < safely
        # AbandonProcessGroup: launchd would otherwise kill the toast's click command when confetti exits.
        # ProcessType Interactive: by default launchd throttles a job's CPU, and the toast's click-back
        # then took 0.6 to 6+ s to reach the right tab (0.5–0.7 s with Interactive; measured 2026-12-01).
        plistlib.dump({"Label": label, "ProgramArguments": args, "RunAtLoad": True, "KeepAlive": False,
                       "AbandonProcessGroup": True, "ProcessType": "Interactive"}, f)
    subprocess.run(["launchctl", "load", path], capture_output=True)


def clean_finished_snow():
    """Unload per-session jobs that already ended, so labels don't pile up across sessions."""
    out = subprocess.run(["launchctl", "list"], capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) == 3 and parts[2].startswith(SNOW_PREFIX) and parts[0] == "-":
            subprocess.run(["launchctl", "remove", parts[2]], capture_output=True)
            try:
                os.remove(os.path.join(JOB_DIR, parts[2] + ".plist"))
            except OSError:
                pass


TERMINALS = {   # TERM_PROGRAM → bundle id, when the terminal doesn't set __CFBundleIdentifier
    "ghostty": "com.mitchellh.ghostty", "iTerm.app": "com.googlecode.iterm2",
    "Apple_Terminal": "com.apple.Terminal", "WezTerm": "com.github.wez.wezterm",
    "vscode": "com.microsoft.VSCode", "WarpTerminal": "dev.warp.Warp-Stable",
}


def plain(text):
    """Markdown → one line of plain text."""
    text = re.sub(r"```.*?```", " ", text or "", flags=re.S)
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"[*_`#>|]+", "", text)
    return " ".join(text.split())


def summary(text, limit=90):
    """First sentence of Claude's reply, for the done toast."""
    t = plain(text)
    first = re.split(r"(?<=[.!?])\s+(?=[A-Z0-9\"'(])", t, maxsplit=1)[0] if t else ""
    return first if len(first) <= limit else first[:limit - 1].rsplit(" ", 1)[0] + "…"


def project(event):
    cwd = event.get("cwd") or ""
    return os.path.basename(cwd.rstrip("/")) or None


GHOSTTY = "com.mitchellh.ghostty"


def session_tty():
    """Terminal device of the Claude Code session. Hooks have no tty, so walk up the parent
    processes to the first one that has one."""
    pid = os.getppid()
    for _ in range(10):
        if pid <= 1:
            return None
        try:
            out = subprocess.run(["ps", "-o", "ppid=,tty=", "-p", str(pid)],
                                 capture_output=True, text=True, timeout=2).stdout.split()
        except (OSError, subprocess.SubprocessError):
            return None
        if len(out) < 2:
            return None
        if re.fullmatch(r"ttys?\d+", out[1]):
            return "/dev/" + out[1]
        pid = int(out[0])
    return None


def terminal_bundle():
    return os.environ.get("__CFBundleIdentifier") or TERMINALS.get(os.environ.get("TERM_PROGRAM", ""))


def click_args():
    """Toast flags that bring back this exact session when it's clicked. Ghostty: the session's
    tab/split, by its tty. confetti compiles the AppleScript (`focus` + `activate`) while the toast
    shows and runs it on click, ~0.15 s; `open -b` is the fallback. Otherwise a shell command."""
    tty = session_tty() if terminal_bundle() == GHOSTTY else None
    if tty:
        return ["--focus-tty", tty, "--on-click", f"open -b {GHOSTTY}"]
    cmd = click_command()
    return ["--on-click", cmd] if cmd else []


def click_command():
    """Shell command that brings back the session: the cmux workspace + pane when running in cmux
    (untested from launchd), otherwise the terminal app."""
    cmux = os.environ.get("CMUX_BUNDLED_CLI_PATH") or os.environ.get("CMUX_CLAUDE_HOOK_CMUX_BIN")
    ws = os.environ.get("CMUX_WORKSPACE_ID")
    panel = os.environ.get("CMUX_PANEL_ID") or os.environ.get("CMUX_SURFACE_ID")
    bundle = terminal_bundle()
    parts = []
    if cmux and ws:
        q = shlex.quote
        parts.append(f"{q(cmux)} select-workspace --workspace {q(ws)} >/dev/null 2>&1")
        if panel:
            parts.append(f"{q(cmux)} focus-panel --panel {q(panel)} --workspace {q(ws)} >/dev/null 2>&1")
        bundle = bundle or os.environ.get("CMUX_BUNDLE_ID")
    if bundle:
        parts.append(f"open -b {shlex.quote(bundle)}")
    return "; ".join(parts) or None


def toast_args(kind, title, message, event):
    """CLI flags for the toast: --toast --kind … --title … --message "<project> — …" --on-click …"""
    proj = project(event)
    msg = " — ".join(x for x in (proj, message) if x)
    args = ["--toast", "--kind", kind, "--title", title]
    if msg:
        args += ["--message", msg]
    return args + click_args()


def popup_text(mode, event):
    """(title, message) for the toast."""
    tool_input = event.get("tool_input") or {}
    if mode == "question":
        questions = tool_input.get("questions") or []
        q = questions[0].get("question", "") if questions and isinstance(questions[0], dict) else ""
        return "Claude has a question", q
    name = event.get("tool_name") or "a tool"
    detail = tool_input.get("description") or tool_input.get("command") or tool_input.get("file_path") or ""
    return f"Claude wants to use {name}", " ".join(str(detail).split())[:300]


def ending_question(text):
    """The question Claude ends its reply with ("Want me to release it?"), or None.

    Looks only at the final paragraph (skipping code blocks), so a question mid-reply that Claude
    then answered itself doesn't count."""
    if not text:
        return None
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    paragraphs = [p.strip() for p in re.split(r"\n\s*\n", text) if p.strip()]
    if not paragraphs:
        return None
    last = paragraphs[-1]
    plain = re.sub(r"[*_`#>]+", "", last)
    plain = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", plain)          # links → their text
    plain = " ".join(plain.replace("\n- ", " ").split())
    # Sentence ends: . ! ? followed by space and a capital (so "1.3.2" and "e.g. this" don't split)
    sentences = re.split(r"(?<=[.!?])\s+(?=[A-Z0-9\"'(])", plain)
    questions = [x.strip(" -:") for x in sentences if x.rstrip().endswith("?")]
    if not questions or len(questions[-1]) <= 3:
        return None
    q = questions[-1]
    return q if len(q) <= 280 else q[:279].rsplit(" ", 1)[0] + "…"


def main():
    args = sys.argv[1:]
    popup = "--popup" in args or "--toast" in args
    args = [a for a in args if a not in ("--popup", "--toast")]
    mode = args[0] if args else ""
    preset = args[1] if len(args) > 1 else None
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return
    confetti = confetti_binary()
    transcript = event.get("transcript_path") or ""
    rows = transcript_rows(transcript) if transcript else []
    if not confetti or entrypoint(rows) != "cli":
        return

    if mode == "stop":
        if event.get("agent_id") or event.get("stop_hook_active"):
            return
        secs = turn_seconds(rows)
        if secs is None or secs < MIN_TURN_SECONDS:
            return
        question = ending_question(event.get("last_assistant_message")) if popup else None
        if question:
            # Claude finished by asking something: snow + the question, until you reply
            start_waiting(confetti, "question", None, event, transcript, popup=True, text=question)
            return
        if job_pid(BURST_LABEL):
            return                      # a burst is still on screen
        cmd = [confetti] + (["-p", preset] if preset else [])
        if popup:
            cmd += toast_args("done", "Claude finished", summary(event.get("last_assistant_message")), event)
        start_job(BURST_LABEL, cmd)

    elif mode in ("permission", "question"):
        start_waiting(confetti, mode, preset, event, transcript, popup)


def start_waiting(confetti, mode, preset, event, transcript, popup, text=None):
    """Snow (and the popup) while Claude waits on you, one per session."""
    clean_finished_snow()
    session = re.sub(r"[^A-Za-z0-9_-]", "", event.get("session_id") or "") or "unknown"
    label = SNOW_PREFIX + session
    if job_pid(label):
        return                          # already waiting on this session (question + permission)
    # Questions end when you reply (a new user entry). Permission prompts end on any transcript
    # change: approving starts the tool, whose output can take a while to become a user entry.
    watch = "--stop-on-reply" if mode == "question" else "--stop-on-modify"
    cmd = [confetti, "-p", preset or "flurry", watch, transcript]
    if popup:
        title, message = popup_text(mode, event)
        cmd += toast_args("waiting", title, text or message, event)
    start_job(label, cmd)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass                            # never block or fail a Claude Code turn
