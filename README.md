# deck

A single browser app for driving Claude Code sessions and tmux terminals on one machine. One flat, recency-sorted list of every session, a structured chat view for Claude, and a polled terminal view for shells. Built to replace the aoe + gmux split. Light, dark, and e-ink themes (e-ink kills all motion and shadows).

It runs headless Claude Code under your normal subscription auth, so there's no API key to manage, and it installs as a PWA on a phone so you can drive sessions from anywhere on your tailnet.

## Screenshots

A structured chat view for Claude sessions, with inline diffs and collapsible tool output:

![Claude chat view](docs/screenshots/claude-chat.png)

One flat, recency-sorted list of every session across Claude, pi, Codex, OpenCode, and shells:

![Session list](docs/screenshots/sessions-list.png)

A polled terminal view for tmux shells:

![Terminal view](docs/screenshots/terminal.png)

An inbox of everything waiting on you, answered in place:

![Inbox](docs/screenshots/inbox.png)

Server-wide settings on one page:

![Settings](docs/screenshots/settings.png)

Light, dark, and e-ink themes (e-ink drops all motion and shadows for a flat, monochrome render):

![Light, dark, and e-ink themes](docs/screenshots/themes.png)

## Requirements

- Node 20 or newer
- [pnpm](https://pnpm.io) (the repo pins a version via `packageManager`)
- The `claude` CLI (Claude Code) on your `PATH`, already logged in
- `tmux` and `git`
- `tailscale` (optional, for remote/phone access over HTTPS)

## Platform support

deck runs on **macOS** and **Linux**. It drives external CLIs (`claude`, `tmux`, `git`) over your shell and depends on `tmux` for the shell sessions, so it needs a POSIX environment. The one native dependency (`@napi-rs/keyring`, for [issue-source API keys](#issue-source-api-keys)) ships prebuilt binaries, so there's no compiler or `node-gyp` step.

On **Windows** there are two paths. The supported one is [WSL2](https://learn.microsoft.com/windows/wsl/install): run deck inside it and treat it as Linux. There's also an **experimental native-Windows path** using [psmux](https://github.com/psmux/psmux), a tmux-compatible multiplexer, in place of `tmux` (see below).

**macOS** (Homebrew):

```sh
brew install node pnpm tmux git
```

**Linux** (Debian/Ubuntu):

```sh
sudo apt install tmux git
corepack enable          # provides pnpm at the version the repo pins
# Node 20+: use nvm, NodeSource, or your distro if it ships 20+
```

**Windows, via WSL2** (supported): install a distro (`wsl --install`), open it, then follow the Linux steps inside WSL. Run deck from the WSL shell and open the printed URL in a Windows browser. Keep the repo on the Linux filesystem (`~/...`, not `/mnt/c/...`) for sane performance.

**Windows, native** (experimental, unverified): deck shells out to `tmux`, `git`, and the agent CLIs, none of which ship with Windows. The native route is:

```powershell
winget install psmux        # provides a tmux-compatible `tmux` on PATH
winget install Git.Git
# Node 20+: winget install OpenJS.NodeJS, then `corepack enable` for pnpm
```

Then install the [`claude` CLI](https://docs.claude.com/en/docs/claude-code) and log in. Caveats on native Windows:

- deck resolves agent CLIs installed as `.cmd`/`.bat` shims (via `cross-spawn`), but an agent launched through such a shim runs under a `cmd.exe` wrapper that an interrupt may not fully tear down. Prefer native `.exe` installs of `claude`/`pi`/`codex`/`opencode` so teardown stays clean.
- psmux needs **PowerShell 7+** for Claude Code integration, and deck leans on tmux's `=name` exact-target syntax and `capture-pane -e` colour output, which haven't been verified against psmux. If shell sessions misbehave, fall back to WSL2.

The [`claude` CLI](https://docs.claude.com/en/docs/claude-code) is the same install everywhere (log in once). The rest of setup is identical on every platform:

## Setup

```sh
pnpm install
pnpm build
PORT=4818 BODY_SIZE_LIMIT=4M node --env-file=.env server.js
```

deck stores its access token in `~/.deck/token` and, on first request, prints its address and that file's path (never the token). Open `http://localhost:4818/login` and paste the token once: the browser gets its own sign-in, a year-long cookie you can revoke under **Settings > Devices**, where you can also rotate the token. To reach deck from another device, put Tailscale or a tunnel in front (below), or set `HOST=0.0.0.0` for the LAN.

Dev server: `pnpm dev`.

### Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `PORT` | `3000` | HTTP port (the examples use `4818`) |
| `HOST` | `127.0.0.1` | Bind address. Set `0.0.0.0` to accept connections from the LAN |
| `BODY_SIZE_LIMIT` | `512K` | Largest request body the production server accepts. Voice takes upload as 16 kHz WAV (32 KB a second), so 512K holds about 16 seconds of speech; the start commands above set `4M`, enough for the full two-minute take. For file attachments, allow for base64 expansion and any inline images. Set `BODY_SIZE_LIMIT=40M` for one 25 MiB file or `BODY_SIZE_LIMIT=350M` for ten, with extra room as needed for images. `vite dev` has no limit. |
| `DECK_DATA` | `~/.deck` | Data directory (state, transcripts, keys) |
| `DECK_TOKEN` | random | Override the generated access token |
| `DECK_NO_AUTH` | unset | Set to `1` to skip the token gate entirely. **Only safe when the network path is genuinely private** (Tailscale with Funnel off, loopback, or a LAN), never on a raw public tunnel. If the resolved host (`DECK_BASE_URL`) isn't obviously private, deck ignores this flag and keeps the gate on. Requests are answered only on `localhost`, a private IP address or a full `.ts.net` name. |
| `DECK_NO_AUTH_PUBLIC` | unset | Set to `1` to force `DECK_NO_AUTH` even when the host looks public, acknowledging the app is served unauthenticated to anyone with the URL. Don't use this with a raw public tunnel; carry the token instead. |
| `DECK_BASE_URL` | `http://localhost:<PORT>` | The URL deck is reached at. Set it to the public URL when a proxy in front rewrites `Host`, or deck refuses the browser's writes as cross-origin. Used in sign-in QR codes, push links, `/llms.txt` and the `DECK_BASE_URL` given to spawned agents, and as the signal for whether `DECK_NO_AUTH` is safe. |
| `DECK_TAILSCALE` | unset | Set to `1` to have `vite dev` register a node-level `tailscale serve --https=<port>` for its lifetime. Off by default; a Tailscale Service in front of the production build is the better way to reach deck over the tailnet (see [Remote access](#remote-access-tailscale)). |
| `DECK_DEMO` | unset | Set to `1` to serve a fixed, sanitized demo dataset instead of `~/.deck` (used for the README screenshots). Skips auth and the host tmux scan, so it never shows real sessions or paths. |
| `DECK_PUSH_SUBJECT` | `mailto:info@moravec.tech` | VAPID contact for web push (Apple rejects a localhost mailto) |
| `DECK_TURN_SILENCE_MS` | `1800000` | How long a pi/codex/opencode turn may produce no output on either stdout or stderr before deck kills it and marks the session errored. These agents emit on completed items rather than streaming deltas, so a slow tool call is legitimately silent; raise this if a healthy turn is being cut off. |
| `DECK_MORABOT_STATUS` | unset | Absolute path to morabot's `status.json` (enables the morabot integration, review verdicts, and notifications). |
| `DECK_WATCH_MAX_DELAY` | `24h` | How far ahead an agent may set a watch (`mcp__deck__watch`), as a delay like `72h` or `7d`. Capped at `30d`; an unreadable value keeps the default. |
| `DECK_SECRETS_FILE` | unset | Set to `1` to store issue-source API keys in `~/.deck/secrets.json` (**plaintext**, mode `0600`) instead of the OS keyring. See [Issue-source API keys](#issue-source-api-keys). |

**Configuration**: Variables are loaded from a `.env` file in the repo root by `vite dev` (dev server) and via `node --env-file=.env server.js` (production). Explicit environment variables (set inline or exported) always take precedence over `.env` values.

## Native apps

The iPhone, iPad, Apple Watch and Mac clients live in [`apps/ios`](apps/ios/README.md): SwiftUI over deck's agent API, with Siri, Live Activities, a share extension and the voice operator. The phone and iPad app does what the web does: chat and terminal sessions (the terminal renders the same colour snapshot, with a key bar for Enter, Ctrl-C, Esc, the arrows, Tab and Ctrl-D), starting sessions from issues or PRs, the inbox, projects, issue sources, dev servers, and the deck server's settings. The native Mac app (macOS 26 and later) runs the same session views in a Mac window, with the dev browser and push-to-talk voice, and signs in by pairing with a device that is already signed in. The watch is deliberately smaller: it shows each session's latest reply, answers questions and starts quick sessions. They build with XcodeGen and ship to TestFlight with fastlane; see that README.

## Inbox and settings

The nav at the top (a bottom bar on a phone) reaches every page: Sessions, Inbox, Runs, Schedules, Projects and Settings.

- **Inbox** collects everything waiting on you: questions sessions have asked, and workflow runs blocked on a decision. Answer each one in place, with the same option buttons as the session view; the nav shows how many are waiting.
- **Settings** holds what applies to the whole deck server rather than to one project: the theme (saved per browser), the voice servers, the watch operator's model, auto-compact, installing deck's skill into each coding agent, signing in another device (the QR code and access requests) and the SSH target for **Open in Zed** and **Open in VS Code**. **Projects** keeps per-project setup: paths, templates, issue sources, dev servers and automation.

## Remote hosts and the deck agent

A project can run its claude sessions on another host over SSH (set **Remote** on the project). With nothing but `claude`, `git` and `tmux` on the host, sessions run in bare mode: a dropped connection stops the turn, and questions and watches are off. Install the optional deck agent on the host and deck uses it instead: the turn keeps running through a dropped connection and deck replays what it missed, questions and watches work, and Stop ends claude on the host directly. The session banner says which mode is on.

The agent is one binary with no runtime needed on the host, built from deck's own TypeScript with [bun](https://bun.sh) (only a build tool here; deck itself runs on Node):

```sh
pnpm build:agent    # dist/deck-agent-linux-x64 and dist/deck-agent-linux-arm64
```

Then use **Install deck agent** on a remote session's banner, which copies the build for the host's machine to `~/.local/bin/deck-agent` (Linux with glibc, x86_64 or arm64). The agent never listens on the network: deck reaches it through `ssh <host> deck-agent serve`. When its protocol doesn't match this deck's, sessions fall back to bare mode and the banner offers **Update deck agent**.

## Remote access (Tailscale)

Bind loopback and front it with a Tailscale Service, so the tailnet is the access boundary and deck gets its own name (`https://deck.<tailnet>.ts.net`):

```sh
tailscale serve --service=svc:deck --https=443 http://127.0.0.1:4818
HOST=127.0.0.1 PORT=4818 DECK_NO_AUTH=1 DECK_BASE_URL=https://deck.<tailnet>.ts.net BODY_SIZE_LIMIT=4M node --env-file=.env server.js
```

Define the `deck` service in the Tailscale admin console first. Its serve config persists across reboots, and because a service has its own address it never holds port 4818 on the machine, so deck always gets the port it asks for. Set `DECK_BASE_URL` to the service's URL so sign-in QR codes, push links and `/llms.txt` point at it.

`DECK_NO_AUTH=1` drops the token gate, which is redundant once only the tailnet can reach it. Leave it unset to keep token auth.

**Public tunnels: keep the token on.** `DECK_NO_AUTH` is safe only when the network path itself is private (Tailscale with Funnel off, loopback, a LAN, or an authenticating proxy like Cloudflare Access in front). deck can't see the network path, so it treats the resolved host (`DECK_BASE_URL`) as the signal: if no-auth is set but the host isn't obviously private (not loopback, not a `.ts.net` / `100.64.0.0/10` Tailscale address, not RFC1918), deck ignores the flag, keeps the gate on, and logs a warning rather than exposing every route to the open internet. If you reach deck over a raw public tunnel (a Cloudflare/ngrok-style hostname), don't set `DECK_NO_AUTH` at all: sign the browser in once at `/login` or with the QR/pairing flow, and have native/programmatic clients send the bearer token per request. (`DECK_NO_AUTH_PUBLIC=1` overrides the guardrail if you really are behind an authenticating proxy, but a plain tunnel is not that.)

`vite dev` leaves tailscale alone unless you set `DECK_TAILSCALE=1`. Then a small plugin (see `vite.config.ts`) registers a node-level `tailscale serve --https=<port>` for the life of the process. Prefer the service above: the node-level entry outlives a reboot, tailscaled then holds the port before the dev server starts, and vite quietly moves to the next one.

**Expose the production build, not the dev server.** vite's dev server answers its own requests before deck's sign-in check runs, so anyone who can reach it can read deck's client source, and its error pages show local paths. Use `vite dev` on this machine for development; anything another device reaches, your everyday deck included, should be `node server.js` from `pnpm build`. `DECK_TAILSCALE=1` warns about this when it starts.

## Install on a phone (PWA)

deck ships a web manifest, icons, and a service worker, so Chrome on Android installs it as a WebAPK (its own icon, standalone window, no browser chrome). This needs a real HTTPS origin, which the Tailscale setup above provides.

1. On the phone, open the tailnet URL in **Chrome** (e.g. `https://<host>.ts.net:4818`). It must be the `https://` address, not a bare IP.
2. Tap the **Install** button in the top bar, or use the Chrome menu → **Install app**. (The same works from desktop Chrome/Edge.)
3. Launch from the new icon; it opens standalone.

The service worker caches the static app shell plus an offline fallback, so deck meets Chrome's "works offline" install criterion. All `/api/*` traffic, including the SSE transcript stream, always goes straight to the network, so live sessions are never stale.

**If no Install option shows:** a true WebAPK needs Google Play Services. On de-Googled Android, Chrome offers only **Add to Home screen**, which still creates a standalone launcher. On iOS, Safari → Share → **Add to Home Screen** does the same (no WebAPK, but the manifest and apple-touch-icon are honoured).

## Notifications

deck can push notifications to the installed PWA so you don't have to babysit a session. Tap the bell in the top bar to enable it (needs an HTTPS origin and notification permission). You get notified when:

- Claude asks a question
- a turn finishes (turns under 12s are skipped, since you're probably watching those)
- a Claude process crashes
- a shell exits

VAPID keys are generated on first run and stored in `~/.deck/vapid.json`; subscriptions live in `~/.deck/push-subscriptions.json`. Override the VAPID contact with `DECK_PUSH_SUBJECT`.

Prefer your agent harness's own notifications? deck stamps `DECK_SESSION_ID` into every agent it spawns, so a claude/pi/codex/opencode stop hook can push a notification that deep-links straight back to the session. See [docs/hooks.md](docs/hooks.md).

## Voice mode

Turn on the waveform toggle in a session's composer and deck reads each new reply aloud and lets you talk back. It needs a speech server that speaks the OpenAI audio shapes: `POST /v1/audio/speech` for reading and `POST /v1/audio/transcriptions` for push-to-talk. Point deck at yours under **Settings > Voice** (or the `speech` block in `~/.deck/settings.json`); **Detect local server** fills the fields when one is running on `127.0.0.1:17496`. deck proxies both, caches synthesised sentences in `~/.deck/speech/`, and hides the feature when nothing is configured.

What it does:

- reads every assistant text block as it lands (or only the final reply, per the bar's settings), skipping code blocks and tables with a short spoken marker
- reads blocking questions with numbered options; say an option, its number, or a free-text reply
- hold the button (or the space bar on desktop) to talk; release sends, drag off cancels; Stop halts reading and interrupts the turn
- hands-free (experimental): an open mic with an energy detector, sensitivity adjustable, that can interrupt a reply mid-sentence

## Operator

Voice control of every session, rather than one at a time: say what you want and
a model works out which of deck's functions to call. It can say what is going
on, read or summarise a session's latest reply, send an instruction, answer the
question a session is waiting on, stop a turn, and start a new session in a
project on its own branch (it asks first, since that creates a worktree). It
knows the skills in `~/.claude/skills`, each project's `.claude/skills` and the
enabled Claude Code plugins, and runs one as `/skill-name arguments`.

**It lives in the iOS app, not here.** The browser has no operator: there is no
on-device model in a browser, and running one beside deck to serve one tab cost
more than it was worth. On the phone the thinking is done by Apple's on-device
model (iOS 26+), so nothing runs on the deck machine and the conversation never
leaves the device. Siri covers the same ground for one-shot commands; see the
[iOS app README](apps/ios/README.md).

An Apple Watch still asks deck to think for it: watchOS ships Apple's model
framework but marks the model itself unavailable. That is the only thing left
needing the `operator` block in `~/.deck/settings.json` (**Settings > Watch
operator**): `url`, `model`, an optional `provider` (`openai` or `anthropic`,
otherwise read from the URL), and for a hosted model either `apiKeyFile` (a
path, so the key lives in `~/.secrets`) or `apiKey`. Pointing it at Claude costs
nothing on the deck machine; a local `mlx_lm.server` costs 5.3 GB resident for
Qwen3.5-9B. Leave it unset if you do not use the watch.

The endpoints behind it: `POST /api/operator { text }` returns `{ text, actions }`,
`GET /api/operator/events` streams what it says on its own, and
`GET /api/operator/history` / `POST /api/operator/reset` manage the thread.
A client with its own model uses the agent API directly instead, including
`GET /api/agent/skills` and `skills: true` on a message.

## Issue-source API keys

Linear and ClickUp sources need an API key (GitHub rides on `gh`'s own auth). deck keeps those keys in the **OS keyring**, not in a file: macOS **Keychain**, Windows **Credential Manager**, and the **Secret Service** (GNOME Keyring, KWallet) on Linux, under the service name `deck`, one entry per saved key. macOS and Windows work out of the box; on Linux it needs a running Secret Service, which a headless box, a container, or a bare tty session usually doesn't have.

If the keyring can't be used, deck **fails to start** rather than quietly falling back to a plaintext file. Setting `DECK_SECRETS_FILE=1` opts in to the old behaviour: keys are stored in `~/.deck/secrets.json` as **plaintext**, readable by anything running as you, with the file mode set to `0600`. deck logs that choice once at boot. On Linux without a keyring daemon, this flag is the expected setup.

Upgrading with an existing `~/.deck/secrets.json` migrates automatically on the first boot: each key is written to the keyring and read back, and only then is the file deleted. If anything fails, the file is left exactly as it was and deck stops with an error, so no key is ever lost half-way. Nothing to re-enter either way.

**Reusing a key across projects.** A key belongs to an account, not to a project, so adding Linear or ClickUp to a second project offers the keys you have already saved instead of asking again. Pick one and the setup cascade (team, then states, or space/list/statuses) runs server-side against the stored key, so on that path the key never reaches the browser at all. Entered once, rotated once: every project pointing at a saved key follows it. *Use a different key* is still there for a second account. Removing a source, or a whole project, keeps a key another project still points at and forgets one that nothing uses any more.

## How it works

- **Claude sessions** run headless Claude Code (`claude -p --input-format stream-json --output-format stream-json --resume`) under your normal subscription auth. Each active session is one long-lived process; events are appended to a JSONL transcript in `~/.deck/transcripts/` and streamed to the browser over SSE. A message sent mid-turn is queued and runs next; **Interrupt** ends the current turn (via a `control_request`) without ending the session. Idle processes are torn down after 20 minutes and respawned with `--resume` on the next message. A process whose turn ended while background work it started (subagents, backgrounded shells) is still running is kept alive until that work finishes, up to 4 hours, since the work would die with it.
- **Shell sessions** are plain tmux sessions. Every live tmux session on the box shows up (aoe/gmux sessions included, marked *adhoc*); the detail view is a polled `capture-pane -e` snapshot with a send box and key shortcuts. You can still `tmux attach` from any terminal. Output renders in a self-hosted single-width **Hack Nerd Font Mono** so captured grids stay aligned; ANSI colours are parsed and drawn over the current theme (e-ink forces them monochrome). Untitled shells are auto-named after a starship.
- **Worktrees**: new sessions can run in a `git worktree` at `<repo>-worktrees/<branch>`. The picker has three modes: *None* (run in the project root), *Existing* (pick a worktree that already exists), and *New* (branch off and create one). Shells default to *None*; Claude sessions default to *New*.
- **Projects** are registered paths in `~/.deck/projects.json` that populate the new-session picker. Each can carry a template first-prompt with `[title]`, `[branch]`, `[cwd]` placeholders. The home list groups sessions by project (worktrees fold under their repo); each group has a quick-add button.
- **Path inputs** autocomplete directories as you type and resolve a leading `~/` to your home directory.
- **Session sidebar**: the session view has a project-grouped switcher (sticky on desktop, a hamburger drawer on mobile) for jumping between sessions, quick-adding a session to a project, or opening a shell straight into a Claude worktree.
- **Context window**: the bar above the composer shows how full the session's context is, next to the running cost. The figure comes from the stream itself (the last assistant message's token usage, against the `contextWindow` the model reports), so a 200k and a 1M session are each measured against their own limit. **Compact** there summarises the history and frees the window on demand. Claude compacts on its own too, but only once the window is genuinely full: measured across this machine's transcripts it fires at 999k to 1003k of 1M and takes 50 to 75 seconds, all of it landing at the end of a turn you were waiting on. Turn on **Settings > Auto-compact** and deck compacts earlier, at a percentage you pick (50 to 95, default 80). What it keeps is what a handoff keeps: goal, what is done and in progress, next steps, blockers, key files, decisions, and git state. Claude sessions only.
- **Renaming**: click a session's name in its header and type. Enter or clicking away saves, Escape puts the old name back; the iOS app has the same thing under the session menu and on a row swipe. An unregistered tmux terminal has no deck record, so renaming it renames the tmux session itself: its `t_<name>` id moves with it (deck follows the redirect), a `:` becomes `-` because tmux could not target the session otherwise, and a name another terminal already holds is refused.
- **Questions**: when Claude asks a multiple-choice question it goes through deck's own blocking MCP `ask` tool, not the built-in `AskUserQuestion` (which the headless CLI can only auto-dismiss). deck renders the options as buttons; your pick resolves the still-open tool call and the same turn carries on. The chosen options stay on the card after reload.
- **Tool calls** render structured: Bash shows the command, Edit/MultiEdit a red/green line diff, Write its content as an added-line diff, TodoWrite the checklist. Bash output and the diffs collapse behind a single shared toggle (collapsed by default); flip one and they all flip. Each result is paired back to its call. A subagent's work (its text, thinking, and tool calls) folds into the Agent call that launched it, behind a step count, instead of mixing into the main thread; parallel subagents each get their own card. Each card shows what its agent is doing now, how long it has run, and its final report (a background agent's answer only arrives after its call returns), and a bar above the composer lists the agents still running.
- **Images and files**: paste into the composer, pick with the paperclip, or drag-and-drop onto the conversation. Images (PNG, JPEG, GIF, WebP) are sent as base64 blocks and shown inline. Anything else (a PDF, a log, a recording) is shared as a file: deck stores it under `~/.deck/uploads/`, never in the worktree, and sends the session a message naming its path for the agent to read. Up to 10 files a message, 25 MB each; a session's uploads are deleted with it.
- **Skills**: the composer's skills button, or a `/` at the start of a message, lists the skills installed on this machine (`~/.claude/skills`, the project's `.claude/skills`, and the skills and commands of enabled Claude Code plugins, as `plugin:name`) with their descriptions; picking one fills in `/skill-name` ready for its arguments.
- **Schedules**: a prompt that runs on a clock, for the recurring jobs that want an agent rather than a cron entry ("what changed across these repos this week, and does any of it need me"). Each schedule holds a five-field cron expression read in local time and either a project, where every run starts a fresh session, or one existing session, where every run sends into it so the context carries over. The **Schedules** page adds and edits them, and previews the next three runs so an expression explains itself. The command palette has *Repeat a prompt on a schedule*, which is how a session you are already in becomes one. Due times are stored rather than matched, so a window missed while deck was down fires once instead of once a minute, and a window missed by over an hour is recorded as skipped rather than caught up. A run is skipped while the previous one is still going.
- **Files a message mentions**: when a bubble names a local file by absolute path, `~/`, `file://`, or `./` (a screenshot the agent took, a report it wrote), it shows under the text: images as previews that open full size, with the message's other images a swipe or arrow key away; anything else as a chip that opens or downloads it. Only files inside a registered project or its worktrees are served (`/api/sessions/<id>/files`); a mention of anything else stays plain text. Claude sessions are told (in the system prompt deck appends) to save such files under `.deck/out/` in their working directory, self-ignored from git, and to reply with the absolute path. Other agent kinds get no system prompt from deck, so put the same instruction in the project's `AGENTS.md` for them.

## Notes

- Permission modes: new Claude sessions default to YOLO (`--dangerously-skip-permissions`); untick for `acceptEdits`. Headless turns can't answer permission prompts, so `default`/`plan` will stall on gated tools. The `ask` tool is allow-listed so it works in either mode.
- A server restart drops live processes. Transcripts and resume state survive, so the next message respawns and resumes.
- http(s) links in session output are clickable. The transcript auto-scrolls only when you're already near the bottom; a jump-to-latest button appears otherwise.
- State lives in `~/.deck/`: `sessions.json`, `projects.json`, `schedules.json`, `token`, `devices.json`, `vapid.json`, `push-subscriptions.json`, and `transcripts/`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © Jin Chan
