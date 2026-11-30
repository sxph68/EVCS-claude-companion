# EVCS — Emotional Vibe Coding Support

A little 3D-pixel robot for every Claude Code session in the Claude desktop app.
It wanders your desktop and acts out what that session is doing, so you don't have to keep watching Claude.

## Get started

1. Build it: `./build.sh`
2. Double-click **EVCS.app**.
3. Click **Install hooks** when it asks.

EVCS starts by itself when you log in (turn this off with **Open at Login** in its menu).

Start a Claude Code session and a robot drops in. Each session gets its own color.

- **Working:** the robot hustles around with the current tool's emoji.
- **Needs you** (permission, question, plan, or waiting): it jumps and waves, and the menu bar blinks ✋. Click the robot to jump straight to that session.
- **Done:** victory leap. **Error:** it keels over.
- Click a calm robot to see its project, state and what it's doing.
- Right-click a robot → **Send home 👋** to make it wave and walk off. It comes back when that session starts working or needs you again. (Robots also leave on their own when a session closes, or after 6 hours of silence.) Drag robots anywhere; let go and they drop to the floor.

No tokens are used. EVCS only listens on `127.0.0.1:47823` for the hook messages.

## Remove it

Menu bar robot head → **Remove hooks**, then **Quit EVCS**. A backup of your settings is saved next to `~/.claude/settings.json` every time EVCS changes it.

## What's in this folder

| Path | What it is |
|---|---|
| `build.sh` | Builds `EVCS.app` (with its robot-face icon) |
| `Sources/EVCSCore/` | The logic: hook events, session states, colors, robot voxels, animations, settings installer |
| `Sources/EVCS/` | The Mac app: menu bar, robot windows, event listener, login item |
| `Tests/EVCSCoreTests/` | Tests for all of the logic (`swift test`) |
| `Resources/Info.plist` | App settings (name, menu-bar-only, macOS 15+) |
| `docs/design.md` | The approved design |
| `docs/build-plan.md` | The step-by-step build plan |
| `docs/mockups/robot-v2.html` | The approved robot look — open it in a browser |

## Logs

Every event EVCS receives is written to `~/Library/Logs/EVCS/events.log` (cleared when it passes 1 MB).
