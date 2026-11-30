# EVCS — Emotional Vibe Coding Support

Design doc · 2026-11-30 · Approved look: `.superpowers/brainstorm/11390-1796014719/content/robot-v2.html`

## 1. Intent and why

EVCS is a macOS desktop pet: small 3D-pixel (voxel) robots that live on the desktop and report what Claude Code is doing. The user runs Claude Code inside the **Claude desktop app** and doesn't want to keep its window in view all the time. The robots are a **live status buddy**: you can always see from how they act what each session is doing. They get loud only when Claude **needs your OK**, and they're cute when nothing is happening.

Success: the user works in other apps, glances at the desktop, and knows the state of every Claude Code session. When one needs approval, they notice right away, click the robot, and land in that session.

## 2. Goals

1. **One robot per Claude Code session.** All robots look the same and differ only by body color.
2. **Live status through behavior.** Each robot shows its session's state (working / needs you / done / small fail / error / idle) through animation, eye expression and small emoji bubbles.
3. **Needs-you alert.** Loud and persistent until the user has seen it (permission prompts, questions, plan approvals, "waiting for input"). Clicking the robot takes the user to that Claude session.
4. **Click shows status.** A click (not a drag) on a calm robot opens a status bubble.
5. **Moves around and can be dragged.** Robots wander, the user can drag them anywhere, including onto other monitors.
6. **Cute while idle.** Idle routines on a timer.
7. **Dramatic always.** Every reaction is played big (user's words: "make the reactions dramatic always").
8. **Zero-friction to run.** Double-click `EVCS.app`. One-click hook install from inside the app. No manual settings editing.

## 3. Non-goals

- Tracking **Claude chat** (claude.ai conversations). It has no hooks or events, so it can't be done.
- Tracking `claude` run in a Terminal. The user only uses the desktop app. (Hook events from a Terminal session would still create a robot, which is harmless, but "take me there" is only designed for the desktop app.)
- Approving or denying permissions from the robot. The robot sends you to Claude, and Claude stays where you decide.
- Any network access beyond `127.0.0.1`. No accounts, no analytics, **no token use** (EVCS never calls an AI).
- Settings window, themes, custom colors. (Possible later.)
- App Store distribution or code signing. It's built and run locally.

## 4. Anti-goals (failure even if it "works")

- **Slowing down or breaking Claude Code.** The hook must never block, error, or add noticeable delay, including when EVCS isn't running.
- **Missing or delaying "needs your OK".** That's the core job.
- **Getting in the way.** Robot windows must not steal focus or keyboard input, and must not block clicks outside the robot's own pixels.
- **Heavy resource use.** It runs all day. Target < 50 MB of memory and near-zero CPU when robots are idle.
- **Cluttered, noisy look.** The style is clean and minimal: calm neutral palette, small bubbles that go away on their own.

## 5. Constraints and facts found

- **Platform:** macOS 15+ (user is on Darwin 24.6 / macOS 15, Apple Silicon). Swift 6.2 toolchain and `xcodebuild` are installed.
- **Claude Code hooks run in the desktop app's Code tab.** Confirmed: this session receives SessionStart and PostToolUse hook output from user plugins. User-level hooks go in `~/.claude/settings.json` under `"hooks"`. That file currently has **no `hooks` key**, but it has other keys (`enabledPlugins`, `outputStyle`, etc.) that must be kept.
- **Hook input** (JSON on stdin) includes `session_id`, `cwd`, `transcript_path`, `hook_event_name`, and for tool events `tool_name` / `tool_input`. The project name is `basename(cwd)`.
- **Claude desktop deep links** (found in `/Applications/Claude.app`, URL scheme `claude://`):
  - `claude://code/needs-input` opens "Sessions Waiting for You". Official (used by the Dock menu).
  - `claude://code/continue?session=last` continues the last session. Whether `session=<id>` accepts a specific session ID is **unverified**. The hook's `session_id` is the CLI session UUID. The desktop app's own IDs look like `local_<uuid>` and may differ.
- `curl` ships with macOS, so the hook needs no extra install.

## 6. Approaches considered

| | Approach | Trade-off | Verdict |
|---|---|---|---|
| **A** | **Native Swift app (AppKit) + Claude Code hooks posting to a localhost endpoint** | Light (~20–40 MB), clean transparent click-through windows, instant events. Means redrawing the mockup's voxel painter in Swift. | **Chosen by user** |
| B | Electron wrapping the web mockup | Fastest port, but 150–300 MB+ and more battery for an always-on pet. Click-through is fussier. | Rejected: too heavy to run all day |
| C | Swift app reading Claude's transcript files in `~/.claude/projects` | Zero setup, but "needs your OK" isn't cleanly visible there, so the core alert would lag or be missed. | Rejected: fails the main job |

## 7. Decided design

### 7.1 Look (approved in the mockup, `robot-v2.html`)

- **Chibi voxel robot:** big rounded head (9 wide × 5 deep × 6 tall voxels), tiny body (3×3×2) in the **session color**, stub arms, 2 dark feet, antenna with a colored tip, pink blush voxels on the cheeks.
- **Visor face:** a dark 7×3 visor band. Eyes are lit visor pixels whose **shape** changes per emotion:
  - `normal`: two tall dots
  - `focus`: `> <`
  - `alarm`: big square eyes
  - `happy`: `^ ^`
  - `dead`: `X X`
  - `sleepy`: `- -`
  - `lookL` / `lookR`: eyes shifted left or right
- **Eye colors:** cyan glow `#8ff7ff` normally, yellow `#ffd84a` for alarm, red `#ff5a5a` for error.
- **Rendering:** front-facing 3/4 oblique projection, the same as the mockup. Depth goes up and to the right at 0.45 ratio. Visible faces are front, top and right, with top ×1.1 and right ×0.78 shading and a faint 7% outline. A soft ellipse shadow sits on the ground. The mockup's JS painter is the reference implementation to port.
- **Neutral palette:** light `#ececef`, dark `#23262d`, mid `#b9bcc4`, blush `#ff9db0`.
- **Session colors** (assigned in order, wrapping after 6): blue `#5b8def`, coral `#ef7a5b`, green `#4fbf8b`, purple `#b07cf2`, yellow `#f2c14e`, pink `#ef5b9a`.
- **Bubbles:** white rounded rect, 10 px radius, hairline border, a tail pointing at the robot, 15 px semibold system font, dark text. Emoji use the system emoji font.

### 7.2 States and reactions (dramatic, as in the mockup)

| State | Triggered by | Robot does | Bubble |
|---|---|---|---|
| **Working** | `UserPromptSubmit`, `PreToolUse`, `PostToolUse` | Hustles back and forth, fast bob, `focus` eyes, sweat 💦 particles, blinking antenna | Emoji for the current tool, refreshed per tool: ✏️ Edit/Write, 🔍 Read/Grep/Glob, ⚙️ Bash, 🌐 Web*, 🧪 test-like Bash commands, 🤖 Task/agents, 🧠 others. Short-lived (~2 s). |
| **Needs you** | Anything where Claude is blocked waiting on the user (user decision): `PermissionRequest`; `PreToolUse` for `AskUserQuestion` or `ExitPlanMode`; `Notification` that is a permission prompt or the "waiting for your input" (`idle_prompt`) notice | Stops, faces front, big repeated jumps, alternating wave, slight shake, yellow `alarm` eyes, red/yellow flashing antenna, pulsing ❗ on both sides | Matches the reason: `✋ Need your OK!` (permission), `❓ Question for you!` (AskUserQuestion), `📋 Plan ready!` (ExitPlanMode), `👀 Waiting on you` (idle prompt). Shaking and pulsing, **persistent** until cleared |
| **Done** | `Stop` | Victory leap with squash and stretch, both arms up, `happy` eyes, confetti burst | `🎉 DONE!!` (~3 s), then settles to Idle |
| **Small fail** | A single failed tool call: `PostToolUseFailure` (or a tool response marked as error in `PostToolUse`). Routine (failing tests, empty grep), so kept small (user decision) | Quick flinch: a short jolt back, `dead` eyes for ~0.5 s, then back to Working | `😬` (~1.5 s) |
| **Error** | The whole job fails: `StopFailure` (if this Claude Code version emits it) | Violent shake, red `X X` eyes, keels over, smoke 💨, gets back up | `😵 ERROR!` then `💀 ...` (~3 s), then Idle |
| **Idle** | no activity | Breathing, looks left/right, hums 🎵, drops ❤️, dozes with floating z's, occasional blink. Random routine roughly every 10–30 s | Occasional small emoji, short-lived |

**Clearing "Needs you"** (user decision): no hook reports "approved", and after a denial or Esc there may be no event at all. So the alert clears as soon as **any** of these happens:
- the user clicks that robot (which also opens the session, see 7.4);
- the Claude desktop app becomes the frontmost app (`NSWorkspace.didActivateApplicationNotification`, bundle id of `/Applications/Claude.app`). This clears **all** robots in Needs-you, since the user is now looking at Claude;
- a later event arrives for that session (`PostToolUse`, `UserPromptSubmit`, `Stop`, `StopFailure`, `SessionEnd`; or `PreToolUse` for a tool other than the one that raised it).

After clearing, the robot goes to Working, or to Idle if the last event was `Stop`. A Needs-you raised while Claude is **already frontmost** still plays (Claude's own window may be showing a different session). It clears on the next app switch to Claude or on the next event.

### 7.3 Sessions → robots

- `SessionStart` (or the first event from an unknown `session_id`) spawns a robot. It **drops in from the top of the screen and lands with a thud** (squash, dust puff).
- `SessionEnd`: the robot waves 👋 and walks off the nearest screen edge, then is removed. Its color goes back to the pool.
- Each robot keeps its color for the life of its session. Robots spawn at different x positions so they don't stack.

### 7.4 Movement and input

- Robots float **above all windows**, on all Spaces, including over full-screen apps. They never take focus or keyboard input.
- **Only the robot's own pixels take clicks.** Everything else in its window passes clicks through to whatever is underneath.
- **Wandering:** while idle and working, robots walk along the bottom of the screen they're on, just above the Dock (the screen's visible frame). Working = faster hustle. Needs-OK = stands still.
- **Drag:** press and move more than ~4 pt = drag. The robot follows the cursor with a dangling/surprised look, works across monitors, and on release **falls to the floor of that screen with a thud** (my call: gravity fits "dramatic").
- **Click** (press and release with < 4 pt movement):
  - Calm robot: toggles a **status bubble** showing the project name (`basename(cwd)`), state, current activity (tool + short detail: file name, or the command trimmed to ~40 chars), and time in the current state ("for 2m 14s"). Click again, or wait 6 s, to close.
  - **Needs-OK robot: takes the user to that Claude session.** Try `claude://code/continue?session=<session_id>` first. If that doesn't land on the right session, fall back to `claude://code/needs-input`. The first implementation step verifies which one works; the app then uses the one that works.

### 7.5 Talking to Claude Code (hooks)

- The app listens on **`127.0.0.1:47823`** (localhost only) for `POST /event` with the raw hook JSON.
- The hook command, for every event, is:
  `curl -s -m 1 -X POST --data-binary @- http://127.0.0.1:47823/event >/dev/null 2>&1 || true`
  It always exits 0, adds no output, and takes at most 1 s even if EVCS is down (normally a few ms).
- Hook events used: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `Notification`, `Stop`, `StopFailure`. Any event name this Claude Code version rejects is left out.
- **Install hooks** is a menu bar item. It merges these entries into `~/.claude/settings.json`, keeps all existing keys, writes a timestamped backup next to it first, and doesn't add duplicates. **Remove hooks** takes out only EVCS's entries (recognized by the URL). On first launch, if the hooks aren't installed, the app offers to install them.

### 7.6 App shell

- Menu bar icon only, no Dock icon (`LSUIElement`). Menu items: **Show/Hide robots**, **Install hooks / Remove hooks** (whichever applies), **Quit EVCS**.
- **Hidden robots stay hidden** even when a session needs the user (my call: hiding is for screen shares). Instead, the menu bar icon switches to an alert state (✋ badge, blinking) while any session is in Needs-you. Clicking the alerted icon shows the menu with an extra **"Go to session needing you"** item that runs the same jump as clicking the robot.
- **No sessions yet:** one neutral robot (white/gray body) idles on the main screen, so the pet is always there (my call). The first session to start takes over this robot and gives it a color.
- **Stale sessions:** a robot that hasn't received an event in 6 hours leaves like `SessionEnd` (my call). The desktop app doesn't always send `SessionEnd`, for example when a session is just left open or archived.

### 7.7 Build and launch

- A Swift Package plus a `build.sh` that runs `swift build -c release` and assembles **`EVCS.app`** in the project folder, with an `Info.plist` setting `LSUIElement`. The user double-clicks `EVCS.app`. No Xcode project required.
- `README.md` with three steps: run `./build.sh`, double-click `EVCS.app`, click **Install hooks**.

## 8. Left to the builder

- How the 3D-pixel painter is implemented (Core Graphics vs SpriteKit vs Metal), as long as it matches the mockup and meets the resource targets. For example, cache pre-rendered frames per (expression, arm pose, color), and pause the timer when hidden.
- Window mechanics for per-pixel click-through (for example, per-robot `NSPanel` with `ignoresMouseEvents` toggled by hit-testing the robot's shape).
- Exact animation timings and particle details, using the mockup as the reference.
- The HTTP listener implementation (`Network.framework` is fine). How JSON is parsed. How robots avoid overlapping.
- Tests: the event→state mapping, click-vs-drag detection, tool→emoji mapping, and the settings.json merge/remove (including keeping unrelated keys and not duplicating) should have unit tests (`swift test`).
