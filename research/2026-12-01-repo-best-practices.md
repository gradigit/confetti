# Repo best practices for the 1.5.0 launch (README, agent install, metadata, video)

Researched 2026-12-01 (KST). Every source below was checked on that date unless a page date is
given. "Unverified" = only one source, or only secondary sources, or the primary page could not be
fetched. "Verified here" = tested in this session against GitHub's own renderer or API.

## Answer first: prioritized recommendations

1. **First screen of the README = pitch, hero video, one install line, the agent prompt.**
   Today the first screen has two videos plus three "New in x.y" paragraphs. Replace them with:
   a title, one sentence ("Confetti for your Mac when Claude Code finishes, snow when it needs you"),
   the 14.6 s launch video, `brew install gradigit/tap/confetti`, then a copy-paste "set it up with
   your agent" block. Move Architecture, Performance/benchmarks, Blizzard internals, Swift config
   reference and the project tree to `docs/` and link them. Aim for a README of ~250–350 lines
   (now 767). GitHub adds an Outline menu built from the headings on its own, so no hand-written
   table of contents is needed.
2. **Ship the hooks as a Claude Code plugin, and keep the manual JSON as a fallback.** Plugins can
   carry `hooks/hooks.json`, and a repo can be its own one-plugin marketplace. Users would run
   `/plugin marketplace add gradigit/confetti`, then `/plugin install confetti@<marketplace-name>`.
   Nobody has to merge JSON by hand, and `userConfig` with `options` can offer the preset picker in
   `/config`. The binary still comes from brew.
3. **Agent install: no standard exists. Use a README prompt block that points at exact, idempotent
   steps.** AGENTS.md is for agents working *on* a repo, and llms.txt is for websites and docs.
   Neither is meant for installing something. Cline's `llms-install.md` is optional, and Cline says
   a good README is usually enough. Make the steps checkable: run `confetti --version`, pipe a fake
   hook event, back up `settings.json` and merge into it without replacing anything.
4. **Fix README facts that are wrong now** (list below). Two of them break installs that an agent
   follows word for word: the versioned `latest/download` URL, and `cp` over an installed binary.
5. **Repo metadata.**
   - Description: the current text is from 1.0. Proposed replacement is below (202 chars; 350 is
     the commonly cited cap, unverified).
   - Topics: add about 12 (GitHub allows at most 20).
   - Homepage: leave it blank until a real page exists.
   - Social preview: upload a custom 1280×640 PNG/JPG under 1 MB. Right now it is GitHub's
     auto-generated card.
6. **Video in the README:** upload the MP4 as a user-attachment and paste the bare
   `https://github.com/user-attachments/assets/<id>` URL on its own line.
   - Size cap: 10 MB on Free plans. The 6.2 MB launch cut fits.
   - It shows as a click-to-play, muted player with no autoplay or loop.
   - Don't commit the MP4 for README display. A repo-file `<video>` is stripped (verified here).
   - For motion that autoplays, use a short animated WebP or GIF. GIF's 256 colours will band the
     glows and smoke.
7. **X:** upload natively. Use MP4 H.264 High, yuv420p, ≤60 fps, 16:9.
   - Resolution: X recommends 1280×720; 1080p plays back only for subscribed accounts.
   - Size and length limits: 512 MB and 140 s for non-subscribers. Both figures come from search
     excerpts of the Help Center, so they are unverified.
   - The 4K PNG stills must be cut down to ≤5 MB each before posting.

## 1. README structure and hero

### What GitHub itself says (primary)
- A README "typically include[s]" five things: what the project does, why it is useful, how to get
  started, where to get help, and who maintains it. It "should only contain information necessary
  for developers to get started using and contributing to your project."
- GitHub truncates a rendered README after 500 KiB. Ours is 27 KB, so this is not a constraint.
- GitHub builds a table of contents from the headings automatically (the Outline menu).
- Relative links resolve against the branch being viewed, and `/` means the repo root. Use relative
  links for files in the repo.
- Source: https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-readmes

### What popular repos do (opened via `gh api`, 2026-12-01)
- **lazygit:** centred block with logo, tagline, badges, then a
  `<video src="https://github.com/user-attachments/assets/…" controls>` hero. Sponsors follow, then
  an "Elevator Pitch" and a TOC. https://github.com/jesseduffield/lazygit
- **zoxide:** centred `<picture>` logo (dark/light), badges, a two-sentence pitch, then a
  link row (Getting started • Installation • Configuration • Integrations). The demo is a
  user-attachment. https://github.com/ajeetdsouza/zoxide
- **vhs:** GIF hero (it is a GIF recorder), install, usage. https://github.com/charmbracelet/vhs
- **obra/superpowers:** a Claude Code plugin with ~331k stars.
  - The README opens with one-paragraph pitch, then TOC, "How it works", then Installation split by
    harness (Claude Code, Codex, Cursor, Gemini CLI …).
  - Claude Code install is two slash commands.
  - https://github.com/obra/superpowers

### Recommended order for confetti
1. `# Confetti`, then a one-line pitch aimed at Claude Code users.
2. Badges, optional. The three static shields add little; a release/version badge is more useful.
3. Hero: the launch video (user-attachment, bare URL on its own line).
   - GitHub shows no poster image, so the browser shows the video's first frame. Make sure frame 1
     already shows the effect, not an empty desktop.
   - The first-frame behaviour is ordinary browser behaviour, not tested here.
4. Install: `brew install gradigit/tap/confetti`, plus the Claude Code hook setup (plugin or
   manual).
5. "Set it up with your agent": one fenced prompt (see §2).
6. What you get: three short items with a still each.
   - The cursor pop (party / glint / streak).
   - The flurry snow cannon while Claude waits.
   - The notch toast, which jumps back to the session on click.
7. Presets and CLI flags table, including the new `flurry`, `--toast`, `--kind`, `--title`,
   `--message`, `--on-click`, `--stop-on-reply`.
8. Other triggers (shell hook, aliases, Raycast, Shortcuts): condensed into one section.
9. Swift package (short), linking to a `docs/` page for the full config reference.
10. How it works / performance: two or three sentences plus a link to `docs/`. The engine story and
    the 3-display numbers are good material, but not first-screen material.
11. License, acknowledgments.

### README facts that are out of date now (checked against `hooks/confetti_hook.py` and the code, 2026-12-01)
- **PermissionRequest default.** README says `snow`, ending after ~12 s. The hook now defaults to
  `flurry`; flurry and the toast give up after 2 minutes.
- **`question` mode is missing.** The PreToolUse hook with matcher `AskUserQuestion` is not in the
  README, and neither is the "reply ends with a question" handling in `stop`.
- **Undocumented features.** `--toast`/`--popup`, `flurry` and `--stop-on-reply` are all absent
  (unreleased, 1.5.0).
- **Other agents.** The "Quick start with an AI agent" section and Step 2 promise
  "Gemini CLI, Copilot … or the equivalent hook system for other agents". The hook script returns
  early unless the transcript says `"entrypoint": "cli"`, which only Claude Code writes. Say
  "Claude Code" for the hooks.
  - Codex now has hooks of its own: `Stop`, `PermissionRequest`, `PreToolUse`, enabled by default,
    with stdin fields `transcript_path`, `last_assistant_message` and `session_id`.
    https://developers.openai.com/codex/hooks (redirects to learn.chatgpt.com/docs/hooks).
  - A Codex port of the hook looks feasible but is untested. Codex transcripts have no
    `entrypoint: cli` line.
- **Download URL.** The README fetches `releases/latest/download/confetti-1.4.0.tar.gz`.
  `release.yml` names the asset `confetti-<version>.tar.gz`, so this URL 404s as soon as 1.5.0 is
  the latest release. Two fixes:
  - also upload an unversioned asset (e.g. `confetti-macos.tar.gz`) and point `latest/download/` at
    it, or
  - pin the tag, `releases/download/v1.5.0/confetti-1.5.0.tar.gz`, and bump it each release.
- **`cp` in "Build from source".** It uses `cp .build/release/confetti ~/.local/bin/`. Copying over
  an existing binary gets it SIGKILLed for "Code Signature Invalid" (CLAUDE.md Known Issues). Use
  `install -S -m 755 .build/release/confetti ~/.local/bin/confetti`.
- **Skill example.** README shows `~/.claude/skills/confetti.md` with `triggers:` frontmatter.
  - Current docs: personal skills live at `~/.claude/skills/<name>/SKILL.md`.
  - There is no `triggers` field, and unknown fields are ignored silently. The closest real field is
    `when_to_use`.
  - So the example as written most likely does nothing.
  - https://code.claude.com/docs/en/skills
- **Project tree.** It lists 8 ConfettiKit files and misses `EmitterBurst`, `BurstParameters`,
  `PopEffect`, `FlurryEffect` and `IslandToast`. Move it to `docs/` or drop it.
- **Internal TODOs.** "Experimental status / TODOs" under Blizzard is an internal TODO list. Move it
  to issues or TODO.md.
- **cmux.** The hook docstring says the toast click works in cmux. HANDOFF/TODO say that is
  untested and probably blocked by `socketControlMode: cmuxOnly`. Don't claim cmux in the README
  until it has been tested.
- **CHANGELOG.** `[1.4.0]` has two `### Added` headings. Merge them.

## 2. Install instructions for AI coding agents

### Conventions, and what each one is for
| Convention | What it is for | Fit for confetti |
|---|---|---|
| **AGENTS.md** (https://agents.md) | "A simple, open format for guiding coding agents"; "a README for agents"; for agents working *on* the repo (build/test/style). README stays "for humans". Now stewarded by the Agentic AI Foundation under the Linux Foundation; supported by Codex, Cursor, Gemini CLI, Copilot coding agent, Jules, Amp, Zed, Warp and others. No page date. | Useful for contributors, as a public version of the local CLAUDE.md. **Not** the place for end-user install steps. |
| **llms.txt** (https://llmstxt.org) | Proposal (Jeremy Howard, 2024-09-03; page v2.1, modified 2026-11-28) for a `/llms.txt` at a *website* root (or subpath) that curates links for LLMs. "used most heavily for software documentation". Does not cover code repos. | Only if confetti gets a docs site. Skip for launch. |
| **llms-install.md** (Cline MCP marketplace) | Optional file that gives Cline extra install guidance for MCP servers. Cline's FAQ: "No. A well-written README with clear installation instructions is usually sufficient." https://github.com/cline/mcp-marketplace (last push 2025-06-24) | Cline/MCP-specific. Low value here. Seen only in Cline's docs; adoption elsewhere unverified. |
| **Prompt block / INSTALL.md addressed to the agent** | Common in Claude Code tool repos (e.g. "Onboarding Prompt (copy and paste this into Claude Code)"). No spec; a web search found several examples and no standard. | Good fit. Keep it short and point at deterministic steps. |
| **Claude Code plugin** (native) | Packages hooks, skills and commands; installed with `/plugin`. https://code.claude.com/docs/en/plugins-reference , https://code.claude.com/docs/en/plugins/install.md | **Best fit for the hooks.** Removes the "merge into settings.json" step. |

### Plugin facts (primary: code.claude.com docs, checked 2026-12-01)
- **Layout:**
  - `.claude-plugin/plugin.json` (optional manifest; `name` is the only required key).
  - `hooks/hooks.json` at the plugin root. It wraps the event map in a top-level `"hooks"` key,
    same shape as settings.json.
  - Hook commands can use `${CLAUDE_PLUGIN_ROOT}`. Quote it in shell-form commands:
    `"\"${CLAUDE_PLUGIN_ROOT}\"/hooks/confetti_hook.py stop pop --toast"`.
- **The repo can be its own marketplace.** obra/superpowers ships `.claude-plugin/marketplace.json`
  with `"plugins": [{"name": "superpowers", "source": "./", …}]` next to `plugin.json` and
  `hooks/hooks.json`. Confetti already has a `hooks/` folder, so `hooks/hooks.json` can sit next to
  `confetti_hook.py`.
- **Install commands:**
  - Add the marketplace: `/plugin marketplace add owner/repo`, then
    `/plugin install <plugin>@<marketplace-name>`.
  - One step: `/plugin install confetti --marketplace gradigit/confetti` (Claude Code v2.1.275+).
  - From the shell: `claude plugin install confetti --marketplace gradigit/confetti`
    (v2.1.292+), which loads on next start or after `/reload-plugins`.
- **`userConfig`.** Declared options with `options: [...]` appear as a picker in `/config`
  (v2.1.271+). Hook processes get them as `CLAUDE_PLUGIN_OPTION_<KEY>`. This could replace the
  "ask three questions" wizard: `stop_preset` ∈ {pop, default, subtle, …}, `toast` boolean. Needs
  a small change so the hook reads those env vars.
- **Name rules.** The plugin name can't start with `claude-` and shouldn't contain `claude` as a
  word (validator warning). `confetti` is fine.
- **Caveats:**
  - The plugin can't install the Swift binary: brew first.
  - Users who already have the manual entries in `settings.json` would get double effects. The
    instructions must say to remove them.
  - Third-party marketplaces have auto-update off by default.
- **Optional:** submitting to Anthropic's directory (claude.com/plugins) gives discoverability. The
  docs mention a submit path (`plugins/publish.md#submit-to-anthropics-directory`); the process
  itself is not checked.

### Hooks facts relevant to the instructions (https://code.claude.com/docs/en/hooks, checked 2026-12-01)
- **Valid events.** `PermissionRequest` is a valid event, and its matcher filters on tool name.
  `Stop` has no matcher support; a matcher there is silently ignored.
- **`last_assistant_message`.** The docs say hooks that need the final text should use it on Stop
  instead of reading the transcript, and the hook already does.
- **No terminal.** "command hooks run in their own session without a controlling terminal". The
  docs now offer a `terminalSequence` output for a bell, desktop notification or window title.
  - This contradicts the README/CHANGELOG line that a hook can't ring the bell. It doesn't change
    the design (Claude Code's own notification is the sound), but the wording should say "use
    `terminalSequence`" instead of "can't".
  - Not tested here.
- **`Notification` event.** It exists, with matchers like `permission_prompt` and `idle_prompt`.
  It is an alternative trigger for the waiting effect, not needed now.

### Proposed README block (draft for Henry to edit)

````markdown
## Set it up with your agent

Paste this into Claude Code (or Codex, Cursor, …) running on your Mac:

```text
Install confetti from https://github.com/gradigit/confetti and set up its Claude Code hooks.
Follow the "Agent install steps" section of its README exactly: install with Homebrew,
verify `confetti --version`, then ask me which effects I want before changing
~/.claude/settings.json. Back up settings.json first and merge, never replace, existing hooks.
```
````

The "Agent install steps" section should be numbered, deterministic shell steps, with a check
after each one:
1. `brew install gradigit/tap/confetti` → `confetti --version` prints `confetti 1.5.0`.
2. Either the plugin route (two slash commands; the user has to type `/plugin` commands, since an
   agent can't run slash commands for them), or the manual route:
   - `curl` the hook script and `chmod +x`.
   - `cp ~/.claude/settings.json ~/.claude/settings.json.bak`.
   - Merge the three hook entries (Stop, PermissionRequest, PreToolUse matcher `AskUserQuestion`)
     idempotently, e.g. a `python3` one-liner or `jq` that only appends missing commands.
3. Smoke test without waiting for a real turn: `confetti -p pop` (visible burst), and
   `echo '{}' | ~/.claude/hooks/confetti_hook.py stop`, which must exit 0 silently.
4. Ask the user the preset questions (keep the current wizard tables, updated for `pop`,
   `flurry`, `--toast`).

Stronger option, a code change: add `confetti setup-hooks [--toast] [--stop pop]`. It would do the
backup and merge itself, so humans and agents run one tested command instead of editing JSON.

## 3. GitHub repo metadata

Current state (`gh repo view`, 2026-12-01):
- description "Lightweight confetti animation for macOS — fire colorful confetti from your screen corners"
- no homepage
- no topics
- `usesCustomOpenGraphImage: false`

### Description
- **Limit:** 350 characters is the figure everyone cites. GitHub's docs and REST reference give no
  number (unverified; secondary sources only, e.g. https://slategit.com/blog/github-repo-description-character-limit-what-fits).
- **Search snippets:** search results reportedly show only about the first 100–130 characters
  (single blog source, unverified). So the first sentence has to carry it.
- **Proposed (202 chars):** "Confetti for your Mac when Claude Code finishes, snow when it needs
  you. A burst at your cursor, a small snow cannon, and a notch toast that jumps back to the
  session. Multi-monitor CLI + Swift library."
- **Short (107 chars):** "Confetti for your Mac when Claude Code finishes, snow when it needs
  you. Multi-monitor CLI + Swift library."
- Don't mention the toast until 1.5.0 ships it.

### Topics
Docs (https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/classifying-your-repository-with-topics):
"Add no more than 20 topics", "lowercase letters, numbers, and hyphens", "50 characters or less".

Repo counts per topic (`gh api search/repositories?q=topic:X`, 2026-12-01). More repos means more
traffic but more competition; small, specific topics are easier to stand out in.

| topic | repos | note |
|---|---|---|
| claude-code | 135,350 | core |
| claude-code-hooks | 1,113 | specific, high intent |
| claude-code-plugin | 18,592 | only once the plugin ships |
| macos | 94,867 | core |
| swift | 83,528 | core |
| confetti | 219 | own the niche |
| notifications | 10,317 | what it is for |
| cli | 171,161 | |
| developer-tools | 99,692 | |
| ai-agents | 355,401 | broad |
| agentic-coding | 3,303 | |
| core-animation | 86 | accurate, niche |
| spritekit | 813 | blizzard |
| homebrew | 9,887 | optional |
| notch / dynamic-island | 1,429 / 1,424 | only if the toast ships |
| codex | 57,688 | **don't**: hooks don't work in Codex yet |

Suggested launch set (14): claude-code, claude-code-hooks, claude-code-plugin (if shipped), macos,
swift, confetti, notifications, cli, developer-tools, ai-agents, agentic-coding, core-animation,
spritekit, notch.

### Homepage
- GitHub gives no guidance. Exemplars use it for a docs/landing site (ccusage → ccusage.com,
  zoxide → crates.io) or leave it blank (lazygit, vhs, superpowers).
- Recommendation: leave it blank. If you want somewhere the video **autoplays and loops** (the
  README can't), a one-page GitHub Pages site with
  `<video autoplay muted loop playsinline>` would be the homepage. Optional.

### Social preview image
Docs (https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/customizing-your-repositorys-social-media-preview):
- PNG, JPG or GIF, "under 1 MB".
- "at least 640 by 320 pixels", "1280 by 640 pixels for best display".
- Transparent PNG is supported, but they recommend a solid background when unsure.

For confetti:
- **What to do:** crop a 2:1 band (3840×1920) out of one 4K still and scale it to 1280×640. Add the
  name and the one-line pitch in large type. Export JPG under 1 MB.
- **Wrong ratio:** `stills-preview.png` is 1920×720 (2.67:1).
- **Why 2:1:** this image is also what X shows when someone posts the repo link. X's large-image
  card is 2:1, min 300×157, max 4096×4096 (legacy dev.twitter.com docs via search excerpt,
  unverified; https://dev.twitter.com/cards/types/summary-large-image).

## 4. Video in a GitHub README, and video on X

### GitHub: what renders (verified here, 2026-12-01)
- **Bare user-attachment URL.** Tested with `gh api repos/gradigit/confetti/readme -H "Accept:
  application/vnd.github.html"`. A bare `https://github.com/user-attachments/assets/<id>` line
  renders as `<video … controls muted class="… width-fit" style="max-height:640px; min-height:
  200px">`. No autoplay, no loop, no poster.
- **Other embed forms**, tested with `POST /markdown` (stateless render, nothing stored):
  - `<video src="assets/launch/confetti-launch.mp4" autoplay loop muted …>` (repo file):
    **stripped entirely**.
  - `<video src="https://github.com/user-attachments/assets/…" autoplay loop>`: replaced by
    GitHub's player inside a collapsible `<details open>` box with the file name. `autoplay`/`loop`
    are **dropped**.
  - `![demo](…/ConfettiPromo.mp4)` (MP4 via image syntax): a broken `<img>`.
  - `![demo](assets/demo.webp)`: a normal `<img>`, so an animated WebP plays like a GIF in the
    browser.
  - `<picture><source media="(prefers-color-scheme: dark)" …>`: kept (wrapped in
    `<themed-picture>`), so light/dark hero stills work.
  - `<details><summary>` is kept, which lets you collapse long sections.

### GitHub: upload limits and formats
Source: https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files
- **Limits:** "10MB for images and gifs"; "10MB for videos uploaded to a repository owned by a user
  or organization on a free GitHub plan"; "100MB … on a paid GitHub plan"; "25MB for all other
  files".
- **Formats:** PNG, GIF, JPEG, SVG, and video .mp4/.mov/.webm. WebP and APNG are not on the
  web-upload list.
- **Codec:** use H.264 for "greatest compatibility".
- **Visibility:** on public repos, uploaded files are accessible without authentication.
- **Uploading from the CLI.** Since 2026-09-01, `gh issue|pr create|edit|comment --attach <file>`
  uploads PNG, JPEG, GIF, **WebP**, SVG, MP4, MOV and WebM with the same limits.
  https://github.blog/changelog/2026-09-01-github-cli-media-in-issues-pull-requests-and-comments
  - It posts to an issue or PR, so it changes state.
  - Whether the resulting URL can be pasted into a README isn't stated (unverified).
  - The usual route is still to drag the file into a comment box or the web editor and copy the
    `user-attachments` URL.

### GitHub: autoplay rules for animated images
Source: https://github.blog/changelog/2022-05-19-option-to-prevent-animated-images-from-playing-automatically/ (2022-05-19)
- GIFs autoplay by default. GitHub "respects your system level preference to reduce motion".
- Users can turn autoplay off in Accessibility settings, which adds play/pause controls.
- Whether this also covers animated WebP is unverified.

### Committing media to the repo
Source: https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github
- Git warns above 50 MiB per file and blocks above 100 MiB. Browser upload is capped at 25 MiB.
  Repos should stay "ideally less than 1 GB".
- `assets/launch/` is ~37 MB of 4K PNGs plus the MP4. Don't commit it as is.
  - Commit only README-sized stills (JPEG or WebP, ~1600–1920 px wide, a few hundred KB each), or
    upload them as attachments.
  - Put 4K masters in a release asset if they should be public at all.
  - The release asset cap isn't given on that page ("smaller than the maximum file size limit for
    Git LFS on your plan"). The often-quoted 2 GiB was not checked this session.

### Recommendation for the hero
- **Primary:** the 14.6 s launch MP4 (1920×1080, 60 fps, H.264 High, yuv420p, 6.2 MB, no audio
  track) as a user-attachment. It is under the 10 MB Free-plan cap.
  - If the cut grows to ~30 s at the same bitrate (~3.4 Mbps) it lands near 12.7 MB, over 10 MB.
    Then lower the bitrate, drop to 1280×720, or use a paid-plan owner.
  - Make sure the first frame is a good frame.
- **Optional:** a 3–6 s looping animated WebP of the pop and toast, above or instead of the player,
  for motion without a click.
  - Keep it under ~5 MB. That is a page-weight judgement, not a GitHub limit.
  - Commit it as a repo file, since WebP isn't on the web-upload list.
  - Avoid GIF for this footage: the 256-colour palette bands soft glows and smoke.
- **Remove** the old ConfettiPromo/Blizzard videos from the first screen. CLAUDE.md notes that
  ConfettiPromo shows old preset names and the install line, so it goes stale.

### X (Twitter): posting a short launch video
- **X API media best practices** (https://docs.x.com/x-api/media/quickstart/best-practices; no page
  date). Primary, but written for API uploads.
  - Requirements: ≤60 fps; 32×32 to 1280×1024; aspect 1:3 to 3:1; 1:1 pixel aspect; YUV 4:2:0;
    progressive; no open GOP; audio, if present, AAC-LC mono/stereo.
  - Recommended: H.264 High Profile; 30 or 60 fps; 1280×720 (16:9), 720×1280 or 720×720; "Minimum
    video bitrate: 5,000 kbps"; AAC LC 128 kbps.
  - "Subscribed users can upload a 1080p video and get 1080p playback."
  - Duration and size: default accounts 0.5 s–20 min and 8 GB; Premium 0.5 s–125 min and 16 GB.
  - Images: "<= 5 MB". Animated GIF: "<= 15 MB", "<= 1280x1080", "<= 350" frames.
- **X Help Center** (help.x.com returns 403 to automated fetches; figures from search excerpts,
  unverified):
  - Non-subscribers: up to 140 s and 512 MB.
  - Premium: up to 4 h at 1080p on web/iOS.
  - These conflict with the API page's 20 min / 8 GB. Plan for the stricter 140 s / 512 MB.
  - Autoplay is a viewer setting (Data usage → Video autoplay), so many viewers see the first frame
    as a still.
  - Captions: an `.srt` can be uploaded on x.com (https://help.x.com/en/using-x/upload-caption-srt-file).
    Not needed here: the video has no speech or audio.
- **For confetti:**
  1. **Format.** Export a 1280×720, 60 fps, H.264 High, yuv420p MP4 at roughly 6–8 Mbps; particle
     footage needs bitrate. That fits every listed constraint, including the API's 1280×1024 cap,
     which matters if the post goes out through the CLI/API (birdy) rather than the web composer.
     If the posting account is Premium, the 1920×1080 file can go up as is.
  2. **Length.** 15 s is fine. There is no need to stretch to 30 s, and anything under 140 s works
     on any account.
  3. **Stills over 5 MB.** The 4K PNG stills are 4.6–5.6 MB each. still-5 (5.52 MB) and still-6
     (5.58 MB) are over 5 MiB, and still-2 and still-4 are over 5,000,000 bytes. Convert to JPEG or
     downscale to 2560 or 1920 px wide before attaching. Up to 4 images per post is the usual
     limit, not checked here.
  4. **Link card.** If the post links the repo, set the custom 1280×640 social preview first;
     otherwise X shows GitHub's auto-generated card.
  - Commonly repeated advice about putting links in a reply for reach is unverifiable, so it is
    not included.

## Sources (all checked 2026-12-01 unless dated)
- About READMEs: https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-readmes
- Attaching files: https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files
- Social preview: https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/customizing-your-repositorys-social-media-preview
- Topics: https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/classifying-your-repository-with-topics
- Large files: https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github
- Animated image autoplay (2022-05-19): https://github.blog/changelog/2022-05-19-option-to-prevent-animated-images-from-playing-automatically/
- gh `--attach` (2026-09-01): https://github.blog/changelog/2026-09-01-github-cli-media-in-issues-pull-requests-and-comments
- GitHub renderer tests: `gh api repos/gradigit/confetti/readme` (HTML) and `gh api -X POST /markdown` (this session)
- AGENTS.md: https://agents.md/
- llms.txt: https://llmstxt.org/
- Cline llms-install.md: https://github.com/cline/mcp-marketplace
- Claude Code plugins reference: https://code.claude.com/docs/en/plugins-reference
- Claude Code plugin install: https://code.claude.com/docs/en/plugins/install.md
- Claude Code hooks: https://code.claude.com/docs/en/hooks
- Claude Code skills: https://code.claude.com/docs/en/skills
- Codex hooks: https://developers.openai.com/codex/hooks (→ https://learn.chatgpt.com/docs/hooks.md)
- X API media best practices: https://docs.x.com/x-api/media/quickstart/best-practices
- X Help Center videos (403 to fetch; search excerpts only): https://help.x.com/en/using-x/x-videos
- X large-image card (legacy, search excerpt): https://dev.twitter.com/cards/types/summary-large-image
- Exemplars (READMEs via `gh api`): jesseduffield/lazygit, ajeetdsouza/zoxide, charmbracelet/vhs, obra/superpowers, upstash/context7, ryoppippi/ccusage
- Description-limit (secondary): https://slategit.com/blog/github-repo-description-character-limit-what-fits

## Not verified in this session
- The 350-character description cap (no GitHub doc states it).
- X Help Center limits (140 s / 512 MB, Premium 4 h), autoplay settings and the 2:1 card spec:
  the pages refused automated fetches, so these come from search excerpts.
- Whether GitHub's reduced-motion autoplay control applies to animated WebP.
- Whether a `gh … --attach` upload URL can be reused in a README.
- That the plugin route works end to end for confetti: no plugin was built or installed.
- Release asset size cap (2 GiB).
