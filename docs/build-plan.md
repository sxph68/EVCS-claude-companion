# EVCS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A native macOS desktop-pet app where one voxel "Chibi + visor" robot per Claude Code session wanders the desktop and acts out that session's live status, reported by Claude Code hooks.

**Architecture:** A SwiftPM package with two targets. `EVCSCore` is a pure-logic library with no AppKit: hook event decoding, the per-session state machine, the session registry and colors, the hook installer, voxel geometry, choreography (mood + time → frame), gesture and floor math, and the HTTP request parser. All of it is unit tested. `EVCS` is the AppKit executable: a localhost event server, one transparent click-through panel per robot, the menu bar item, the frontmost-app watcher and the session jumper. `build.sh` assembles `EVCS.app`.

**Tech Stack:** Swift 6.2, SwiftPM, AppKit, Core Graphics, Network.framework, Swift Testing (`import Testing`), macOS 15+.

**Spec:** `docs/design.md`. Visual reference: `docs/mockups/robot-v2.html`. Port its `FACES`, `build()`, `drawRobot()`, `bubble()` and per-state `frame()` faithfully.

## Global Constraints

- macOS 15.0 minimum (`LSMinimumSystemVersion` 15.0). Apple Silicon. No third-party dependencies.
- Listens only on `127.0.0.1:47823`, `POST /event`. No other network access. No AI or token use.
- Hook command, verbatim: `curl -s -m 1 -X POST --data-binary @- http://127.0.0.1:47823/event >/dev/null 2>&1 || true`
- Hook events: `SessionStart, SessionEnd, UserPromptSubmit, PreToolUse, PostToolUse, PostToolUseFailure, PermissionRequest, PermissionDenied, Notification, Stop, StopFailure`. All are confirmed present in the installed Claude app.
- Settings file: `~/.claude/settings.json`. Keep every unrelated key. Back up before every write. Never write duplicate entries.
- Session colors, in order: `#5b8def #ef7a5b #4fbf8b #b07cf2 #f2c14e #ef5b9a`. Neutral (no-session) robot body: `#c9ccd3`.
- Palette: light `#ececef`, dark `#23262d`, mid `#b9bcc4`, blush `#ff9db0`. Eyes: glow `#8ff7ff`, warn `#ffd84a`, bad `#ff5a5a`.
- Shading: top ×1.1, right ×0.78, front ×0.97. Outline `rgba(0,0,0,0.07)` at 0.6 pt. Oblique depth ratio k = 0.45. Voxel size 8 pt.
- Bubble copy: `✋ Need your OK!`, `❓ Question for you!`, `📋 Plan ready!`, `👀 Waiting on you`, `🎉 DONE!!`, `😵 ERROR!`, `💀 ...`, `😬`, `👋`.
- Timings: done 3 s, error 3 s, small fail 1.5 s, tool bubble 2 s, status bubble auto-close 6 s, stale session 6 h, click/drag threshold 4 pt.
- Menu bar only (`LSUIElement` = true). Robot panels never become key or main.
- Resource target: under 50 MB memory, near-zero CPU while idle. One shared 30 fps timer, stopped while robots are hidden.

## Review Focus

1. **EVCS not running:** the hook must still exit 0 within ~1 s, with no output. Covered by a Task 8 verification step.
2. **`settings.json` missing or malformed:** a missing file gets created. Malformed JSON makes install throw and leaves the file byte-identical. Covered by Task 5 tests.
3. **A second EVCS launched while one runs (port taken):** the second shows "EVCS is already running" and quits. The first keeps working. Covered by a Task 10 verification step.
4. **Robot left off-screen** (dragged past an edge, or its monitor unplugged): it snaps back to the floor of the nearest connected screen. Covered by Task 7 `Floor.clamp` tests.
5. **Huge or odd events:** a multi-MB `Write` `tool_input`, a missing `cwd`, an unknown event name. Bodies up to 16 MB are accepted; above that the server answers 413. A missing `cwd` gives project name `Claude`. Unknown events are ignored without crashing. Covered by Task 1 and Task 8 tests.

---

### Task 1: Package scaffold + hook event decoding

**Files:**
- Create: `Package.swift`, `Sources/EVCSCore/HookEvent.swift`, `Sources/EVCS/main.swift` (temporary stub: `print("EVCS")`), `Tests/EVCSCoreTests/HookEventTests.swift`

**Interfaces:**
- Produces:
  - `public enum JSONValue: Decodable, Equatable, Sendable { case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null; public var stringValue: String? }`
  - `public struct HookEvent: Decodable, Equatable, Sendable { public let sessionId: String; public let cwd: String?; public let hookEventName: String; public let toolName: String?; public let toolInput: [String: JSONValue]?; public let notificationType: String?; public let message: String?; public var projectName: String; public static func decode(_ data: Data) throws -> HookEvent; public init(sessionId:cwd:hookEventName:toolName:toolInput:notificationType:message:) }`
  - Snake-case keys: `session_id`, `cwd`, `hook_event_name`, `tool_name`, `tool_input`, `notification_type`, `message`. Unknown keys are ignored.

- [ ] **Step 1:** `git init` in `/Volumes/1TB/Claude/EVCS` (`.gitignore` already exists). Write `Package.swift`: tools 6.0, platform `.macOS(.v15)`, library target `EVCSCore`, executable target `EVCS` depending on it, test target `EVCSCoreTests`.
- [ ] **Step 2: Write failing tests** in `HookEventTests.swift`:
  - `decodesPreToolUse`: JSON `{"session_id":"abc","cwd":"/Users/x/proj/EVCS","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"npm test"},"transcript_path":"/t"}` decodes `toolName == "Bash"`, `toolInput?["command"]?.stringValue == "npm test"`, `projectName == "EVCS"`.
  - `missingCwdGivesClaude`: no `cwd`, so `projectName == "Claude"`.
  - `decodesNotification`: `notification_type: "permission_prompt"` and `message` are decoded.
  - `rejectsMissingSessionId`: `decode` throws.
- [ ] **Step 3:** Run `swift test --filter HookEventTests`. Expected: FAIL (types undefined).
- [ ] **Step 4:** Implement `HookEvent.swift`. `projectName` is the last path component of `cwd`, or `"Claude"` when `cwd` is nil or empty.
- [ ] **Step 5:** Run `swift test --filter HookEventTests`. Expected: PASS.
- [ ] **Step 6:** Commit: `git add -A && git commit -m "feat: package scaffold and hook event decoding"`.

### Task 2: Tool activity (emoji + detail)

**Files:** Create `Sources/EVCSCore/ToolActivity.swift`, `Tests/EVCSCoreTests/ToolActivityTests.swift`

**Interfaces:**
- Consumes: `JSONValue`.
- Produces: `public enum ToolActivity { public static func emoji(toolName: String, input: [String: JSONValue]?) -> String; public static func detail(toolName: String, input: [String: JSONValue]?) -> String }`

- [ ] **Step 1: Failing tests:**
  - `emoji`: `Edit`, `Write`, `MultiEdit`, `NotebookEdit` → `✏️`; `Read`, `Grep`, `Glob`, `LS` → `🔍`; `Bash` with `ls -la` → `⚙️`; `Bash` with `swift test`, `npm test`, `pytest -q`, `go test ./...`, `cargo test`, `npx vitest` → `🧪`; `WebFetch`, `WebSearch` → `🌐`; `Task`, `Agent` → `🤖`; `mcp__x__y` → `🧠`.
  - `detail`:
    - `Edit` with `file_path` `/a/b/main.swift` → `main.swift`.
    - `Bash` with a 60-char command → its first 40 chars + `…`.
    - `Grep` with `pattern` `foo` → `foo`.
    - `WebFetch` with `url` `https://docs.swift.org/x` → `docs.swift.org`.
    - `WebSearch` with `query` → the query, trimmed to 40 chars.
    - An unknown tool → the tool name.
- [ ] **Step 2:** Run `swift test --filter ToolActivityTests`. Expected: FAIL.
- [ ] **Step 3:** Implement. Test-like Bash commands match the regex `(?i)\b(test|tests|pytest|jest|vitest|xctest|rspec)\b`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: tool activity emoji and detail`.

### Task 3: Session state machine

**Files:** Create `Sources/EVCSCore/SessionModel.swift`, `Tests/EVCSCoreTests/SessionModelTests.swift`

**Interfaces:**
- Consumes: `HookEvent`, `ToolActivity`.
- Produces:
  - `public enum NeedReason: Equatable, Sendable { case permission, question, plan, waiting; public var bubble: String }` (copy per Global Constraints)
  - `public enum Mood: Equatable, Sendable { case idle, working, needsYou(NeedReason), done, smallFail, error }`
  - `public enum Reaction: Equatable, Sendable { case toolBubble(String), celebrate, flinch, collapse, leave }`
  - `public struct SessionModel: Equatable, Sendable { public let id: String; public var project: String; public private(set) var mood: Mood; public private(set) var moodSince: Date; public private(set) var lastEventAt: Date; public private(set) var activity: String?; public private(set) var activityEmoji: String?; public init(id: String, project: String, now: Date); public mutating func apply(_ e: HookEvent, now: Date) -> [Reaction]; public mutating func clearNeedsYou(now: Date); public mutating func tick(now: Date) }`

Rules (spec §7.2):

| Event | Result |
|---|---|
| `SessionStart` | mood stays/becomes `.idle`, no reactions |
| `UserPromptSubmit` | `.working`, clears needs |
| `PreToolUse` `AskUserQuestion` | `.needsYou(.question)`, raised-by = tool |
| `PreToolUse` `ExitPlanMode` | `.needsYou(.plan)`, raised-by = tool |
| `PreToolUse` other | if needs-you and the tool ≠ raised-by: clear. If not needs-you: `.working`. Set `activity`/`activityEmoji`, reaction `.toolBubble(emoji)` |
| `PermissionRequest` | `.needsYou(.permission)`, raised-by = `toolName` |
| `Notification` | `notification_type == "permission_prompt"` → `.needsYou(.permission)`. `notification_type == "idle_prompt"` or message contains "waiting for your input" (case-insensitive) → `.needsYou(.waiting)`. Otherwise ignored. Does not downgrade an existing needs-you. |
| `PostToolUse`, `PermissionDenied` | clears needs, `.working` |
| `PostToolUseFailure` | clears needs, `.smallFail`, reaction `.flinch` |
| `Stop` | clears needs, `.done`, reaction `.celebrate` |
| `StopFailure` | clears needs, `.error`, reaction `.collapse` |
| `SessionEnd` | reaction `.leave` |
| unknown | ignored |

`clearNeedsYou` sets `.idle` if the last event was `Stop` or an `idle_prompt` Notification, otherwise `.working`. `tick` settles transient moods: `.done` ≥ 3 s → `.idle`; `.smallFail` ≥ 1.5 s → `.working`; `.error` ≥ 3 s → `.idle`. Every event updates `lastEventAt`. Every mood change updates `moodSince`.

- [ ] **Step 1: Failing tests**, one per row above, plus:
  - `approvedLongCommandClearsOnPostToolUse`: PermissionRequest(Bash) → PreToolUse(Bash) stays needs-you → PostToolUse → `.working`.
  - `clearAfterStopGoesIdle`.
  - `tickSettlesDoneAfter3s`: still `.done` at 2.9 s, `.idle` at 3.0 s.
  - `tickSettlesSmallFailAfter1_5s`.
  - `idleNotificationDoesNotOverridePermission`.
- [ ] **Step 2:** Run `swift test --filter SessionModelTests`. Expected: FAIL.
- [ ] **Step 3:** Implement `SessionModel.swift`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: per-session state machine`.

### Task 4: Session registry + colors

**Files:** Create `Sources/EVCSCore/SessionRegistry.swift`, `Tests/EVCSCoreTests/SessionRegistryTests.swift`

**Interfaces:**
- Consumes: `SessionModel`, `HookEvent`, `Reaction`.
- Produces:
  - `public struct RegistryUpdate: Equatable, Sendable { public let sessionId: String; public let spawned: Bool; public let reactions: [Reaction] }`
  - `public struct SessionRegistry: Sendable { public static let palette: [String]; public static let neutralColor = "#c9ccd3"; public private(set) var sessions: [String: SessionModel]; public private(set) var colors: [String: String]; public init(); public mutating func handle(_ e: HookEvent, now: Date) -> RegistryUpdate; public mutating func remove(_ id: String); public mutating func sweepStale(now: Date, maxAge: TimeInterval = 21600) -> [String]; public mutating func clearAllNeedsYou(now: Date) -> [String]; public mutating func clearNeedsYou(_ id: String, now: Date); public mutating func tick(now: Date); public var firstNeedingYou: String? }`

Behavior:
- The first event from an unknown `session_id` (any event, not only SessionStart) creates the session with `spawned: true`. If that first event isn't SessionStart, it is also applied.
- A `.leave` reaction does **not** remove the session. The app calls `remove` after the walk-off animation finishes.
- Color = the first palette color not held by a live session. If all 6 are taken, use `palette[createdCount % 6]`. `remove` frees the color.
- `sweepStale` returns the ids with `lastEventAt` older than `maxAge` and does not remove them (the app animates them leaving, then calls `remove`).
- `firstNeedingYou` is the needs-you session with the most recent `moodSince`.

- [ ] **Step 1: Failing tests:**
  - `firstEventSpawns`
  - `colorsInOrder` (3 sessions get palette[0..2])
  - `removedColorIsReused`
  - `seventhSessionWraps` (gets palette[0])
  - `sweepReturnsOnlyStale` (5 h59 m kept, 6 h01 m returned)
  - `clearAllNeedsYouReturnsClearedIds`
  - `firstNeedingYouIsMostRecent`
- [ ] **Step 2:** Run `swift test --filter SessionRegistryTests`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: session registry and color pool`.

### Task 5: Hook installer

**Files:** Create `Sources/EVCSCore/HookInstaller.swift`, `Tests/EVCSCoreTests/HookInstallerTests.swift`

**Interfaces:**
- Produces: `public enum HookInstaller { public static let command: String; public static let events: [String]; public static func install(into settings: Data?) throws -> Data; public static func remove(from settings: Data) throws -> Data; public static func isInstalled(_ settings: Data?) -> Bool; public static func installFile(at url: URL, now: Date) throws; public static func removeFile(at url: URL, now: Date) throws }`

Entry added per event: `{"hooks":[{"type":"command","command":<command>,"timeout":2}]}`, appended to `hooks.<Event>` (array created if absent). An EVCS entry is one whose hook `command` contains `127.0.0.1:47823/event`. `remove` drops EVCS entries, then empty event arrays, then an empty `hooks` object. Use `JSONSerialization` with `[.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]`. `installFile`/`removeFile` copy the existing file to `settings.json.evcs-backup-yyyyMMdd-HHmmss` first, then write atomically. A missing file is created, along with the parent directory.

- [ ] **Step 1: Failing tests:**
  - `installIntoNilCreatesAllEvents` (11 events, each with exactly 1 EVCS entry)
  - `installKeepsUnrelatedKeys`: input is the user's real shape `{"enabledPlugins":{"a":true},"outputStyle":"Concise"}`; both keys survive unchanged.
  - `installKeepsOtherHooks`: an existing `PreToolUse` entry with command `echo hi` survives.
  - `installTwiceNoDuplicates`
  - `removeLeavesOtherHooksAndDropsEmpty`
  - `isInstalledTrueOnlyWhenAllEventsPresent`
  - `malformedJSONThrowsAndFileUntouched`: write `{not json` to a temp file; `installFile` throws, and the file bytes are unchanged with no backup created.
  - `installFileWritesBackup`: a temp dir with an existing file → a backup exists with the original bytes.
- [ ] **Step 2:** Run `swift test --filter HookInstallerTests`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: Claude settings hook installer`.

### Task 6: Voxel robot model + painter geometry

**Files:** Create `Sources/EVCSCore/RGB.swift`, `Sources/EVCSCore/VoxelRobot.swift`, `Sources/EVCSCore/VoxelPainter.swift`, `Tests/EVCSCoreTests/VoxelTests.swift`

**Interfaces:**
- Produces:
  - `public struct RGB: Hashable, Sendable { public let r, g, b: Double; public init(hex: String); public func shaded(_ f: Double) -> RGB }` (channels 0…1, clamped)
  - `public enum Face: Hashable, Sendable, CaseIterable { case normal, focus, alarm, happy, dead, sleepy, lookL, lookR }`
  - `public enum ArmPose: Hashable, Sendable { case down, wave, wave2, up, flail }`
  - `public struct RobotPose: Hashable, Sendable { public var face: Face; public var eye: RGB; public var arms: ArmPose; public var antennaTip: RGB; public var body: RGB }`
  - `public struct Voxel: Hashable, Sendable { public let x, y, z: Int; public let color: RGB }`
  - `public enum VoxelRobot { public static func build(_ pose: RobotPose) -> [Voxel] }`. This is an exact port of the mockup's `build()` and `FACES`.
  - `public struct Quad: Sendable { public let points: [CGPoint]; public let color: RGB }`
  - `public enum VoxelPainter { public static func quads(_ voxels: [Voxel], scale: Double) -> [Quad] }`. This ports `drawRobot()`. Origin (0,0) = feet center; y grows downward; projection `P(x,y,z) = ((x-2.5-(y-3)*k)*s, (-z+(y-3)*k)*s)`. Sort by y, then z, then x. Faces are culled exactly as in the mockup.

- [ ] **Step 1: Failing tests:**
  - `normalFaceEyes`: `build` with `.normal` contains eye-colored voxels at (0,3,5), (0,3,4), (4,3,5), (4,3,4) (mockup cols 1 and 5, rows 1–2 → x = col−1, z = 6−row).
  - `headCornersRounded`: no voxel at (−2, y, 8) for any y.
  - `waveArmRaised`: the `.wave` pose has a voxel at (5,1,4).
  - `twoAdjacentVoxelsGiveFiveQuads`: voxels (0,0,0) and (1,0,0) → 5 quads.
  - `quadsOrderedBackToFront`: the first quad's voxel y ≤ the last quad's voxel y.
  - `shadedClamps`: `RGB(hex:"#ffffff").shaded(1.1).r == 1`.
- [ ] **Step 2:** Run `swift test --filter VoxelTests`. Expected: FAIL.
- [ ] **Step 3:** Implement the three files.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: voxel robot model and painter`.

### Task 7: Choreography, gestures, floor math

**Files:** Create `Sources/EVCSCore/Choreography.swift`, `Sources/EVCSCore/PointerTracker.swift`, `Sources/EVCSCore/Floor.swift`, `Tests/EVCSCoreTests/ChoreographyTests.swift`, `Tests/EVCSCoreTests/PointerTrackerTests.swift`, `Tests/EVCSCoreTests/FloorTests.swift`

**Interfaces:**
- Consumes: `Mood`, `NeedReason`, `RobotPose`, `RGB`.
- Produces:
  - `public enum ParticleKind: Sendable { case emoji(String), confetti(RGB), zzz }`
  - `public struct Particle: Sendable { public let kind: ParticleKind; public let dx, dy, size, alpha: Double }` (relative to the feet, y downward)
  - `public struct RobotFrame: Sendable { public var dx, lift, rotation, scaleX, scaleY: Double; public var pose: RobotPose; public var bubble: String?; public var bubbleScale, bubbleShakeX: Double; public var particles: [Particle]; public var walkSpeed: Double }`
  - `public enum Choreography { public static func frame(mood: Mood, t: Double, moodAge: Double, body: RGB) -> RobotFrame; public static func dragFrame(t: Double, body: RGB) -> RobotFrame; public static func landFrame(progress: Double, body: RGB) -> RobotFrame; public static func leaveFrame(t: Double, body: RGB) -> RobotFrame }`
  - `public enum Gesture: Equatable { case click, dragEnd }`
  - `public struct PointerTracker { public init(threshold: Double = 4); public private(set) var isDragging: Bool; public mutating func down(at p: CGPoint); public mutating func moved(to p: CGPoint); public mutating func up(at p: CGPoint) -> Gesture }`
  - `public enum Floor { public static func clamp(feet: CGPoint, screens: [CGRect]) -> CGPoint; public static func screen(containing p: CGPoint, in screens: [CGRect]) -> CGRect? }`. Screens are visible frames in AppKit global coordinates (y up). `clamp` picks the screen containing the point, or else the nearest one. It returns x clamped to `[minX+40, maxX-40]` and y = `minY`.

Choreography ports the mockup's `frame()` per state:
- Working: drop the mockup's in-place `walk` oscillation (the controller moves the robot). `walkSpeed` = 70.
- Needs-you: `walkSpeed` = 0, bubble = `reason.bubble`, face `.alarm`, eye warn.
- Done: `walkSpeed` = 0, face `.happy`, arms `.up`, bubble `🎉 DONE!!`, confetti.
- Small fail: a jolt with `dx = -8 * (1 - moodAge/0.5)` while `moodAge < 0.5`, face `.dead` for the first 0.5 s, bubble `😬`, `walkSpeed` = 0.
- Error: the mockup's shake → keel → lie → rise sequence, compressed to 3 s, driven by `moodAge`.
- Idle: the mockup's look/🎵/❤️/💤 cycle, period 5.5 s. `walkSpeed` = 20, or 0 while sleepy.
- Drag: face `.alarm`, arms `.flail`, small swing rotation.
- Land: squash `scaleY = 1 - 0.25*sin(progress*π)`, scaleX inverse.
- Leave: arms `.wave`/`.wave2` alternating, bubble `👋`, `walkSpeed` = 140.

- [ ] **Step 1: Failing tests:**
  - `needsYouStandsAndShowsReason`: for each `NeedReason`, `walkSpeed == 0` and `bubble == reason.bubble`.
  - `workingFocusEyes`
  - `doneHappyArmsUp`
  - `errorDeadRedEyes`
  - `smallFailFlinchesThenRecovers`: face `.dead` at moodAge 0.2, not `.dead` at 0.6.
  - `pointerClickUnderThreshold` (move 3 pt → `.click`)
  - `pointerDragOverThreshold` (move 5 pt → `.dragEnd`, `isDragging` true mid-way)
  - `floorClampsToContainingScreen`
  - `floorClampsOffscreenToNearest`: point (5000, 500) with screens [(0,0,1440,900)] → (1400, 0).
  - `floorWithUnpluggedScreen`: a point on a removed second screen goes to the main screen.
- [ ] **Step 2:** Run `swift test --filter "ChoreographyTests|PointerTrackerTests|FloorTests"`. Expected: FAIL.
- [ ] **Step 3:** Implement the three files.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Commit: `feat: choreography, pointer tracker, floor math`.

### Task 8: HTTP parser + localhost event server

**Files:** Create `Sources/EVCSCore/HTTPRequestParser.swift`, `Tests/EVCSCoreTests/HTTPRequestParserTests.swift`, `Sources/EVCS/EventServer.swift`

**Interfaces:**
- Produces:
  - `public enum HTTPParseResult: Equatable { case incomplete, request(method: String, path: String, body: Data), invalid, tooLarge }`
  - `public enum HTTPRequestParser { public static let maxBody = 16 * 1024 * 1024; public static func parse(_ data: Data) -> HTTPParseResult }`. This needs the full header block (`\r\n\r\n`) and `Content-Length` bytes of body. A missing Content-Length counts as 0.
  - `final class EventServer { init(port: UInt16 = 47823, onEvent: @escaping @MainActor (HookEvent) -> Void); func start() throws; func stop() }`. It uses `NWListener` with `requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 47823)`, accumulates per connection, and replies `204` (ok), `400` (undecodable JSON), `404` (other path/method) or `413`, then closes. `start()` throws `EventServerError.portInUse` if the listener fails with `EADDRINUSE`.

- [ ] **Step 1: Failing parser tests:**
  - `incompleteHeaders`
  - `incompleteBody`
  - `completePost`
  - `missingContentLengthIsEmptyBody`
  - `garbageIsInvalid`
  - `overLimitIsTooLarge` (Content-Length 16 MB + 1, checked before the body arrives)
- [ ] **Step 2:** Run `swift test --filter HTTPRequestParserTests`. Expected: FAIL.
- [ ] **Step 3:** Implement the parser and `EventServer`. Temporarily make `main.swift` start the server, print each event's name and session to stdout, and run `RunLoop.main.run()`.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5: Live check.**
  - Run `swift run EVCS &`.
  - Then run `echo '{"session_id":"s1","hook_event_name":"Stop","cwd":"/x/demo"}' | sh -c 'curl -s -m 1 -X POST --data-binary @- http://127.0.0.1:47823/event >/dev/null 2>&1 || true'`. Expected: the server prints `Stop s1`.
  - Kill the server. Run the same command with `time`. Expected: exit 0, real time < 1.5 s, no output (Review Focus 1).
- [ ] **Step 6:** Commit: `feat: localhost event server`.

### Task 9: Robot panel, view and controller

**Files:** Create `Sources/EVCS/RobotPanel.swift`, `Sources/EVCS/RobotView.swift`, `Sources/EVCS/RobotController.swift`

**Interfaces:**
- Consumes: `Choreography`, `RobotFrame`, `VoxelPainter`, `VoxelRobot`, `PointerTracker`, `Floor`, `SessionModel`, `Mood`, `RGB`.
- Produces:
  - `final class RobotController { let sessionId: String?; var body: RGB; init(sessionId: String?, body: RGB, startX: CGFloat, dropIn: Bool); func update(session: SessionModel?); func react(_ r: Reaction); func step(dt: Double, now: Date, screens: [CGRect]); func beginLeaving(completion: @escaping () -> Void); var onClick: (() -> Void)?; func setVisible(_ v: Bool); func close() }`. A `nil` `sessionId` is the neutral robot.
  - `RobotPanel: NSPanel` uses style `[.borderless, .nonactivatingPanel]`, clear background, `hasShadow = false`, `level = .statusBar`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]`, and `canBecomeKey`/`canBecomeMain` → false. Size 260×240. The feet sit at (130, 206) in flipped view coordinates, so the panel frame follows the feet position.
  - `RobotView: NSView` (`isFlipped = true`). `draw(_:)` paints the ground shadow, the quads under the frame transform (translate feet + dx, −lift; rotate; scale), particles, the emoji bubble (mockup `bubble()` style), and the **status bubble** when open: 4 lines, `project`, mood name, `activityEmoji activity`, "for 2m 14s".

Controller behavior:
- Cache `VoxelPainter.quads` per `RobotPose` in a dictionary.
- **Wander:** move feet.x by `walkSpeed * dt * direction`. Flip direction at the floor edges (`Floor` bounds) and randomly every 4–12 s.
- **Drop-in and drag release:** gravity of 2400 pt/s² down to `Floor.clamp(...)`.y, then `landFrame` for 0.25 s plus a 💨 particle.
- **Mouse:** a local monitor in the view handles mouseDown/Dragged/Up through `PointerTracker`. While dragging, the feet follow the cursor and `dragFrame` plays. On `.click`: if the mood is needs-you, call `onClick`; otherwise toggle the status bubble (auto-close after 6 s).
- **Click-through:** each `step` tests `NSEvent.mouseLocation` against the robot's drawn bounding box, plus the status bubble when it's open. It sets `panel.ignoresMouseEvents = !inside`, but never while a drag is in progress.
- **Transient reactions:** `.toolBubble(e)` shows `e` for 2 s when the mood is working. `.leave` → `beginLeaving`, which walks to the nearer screen edge with `leaveFrame` and then calls completion.
- **Clamp each step:** if the feet aren't on any screen, run `Floor.clamp` (Review Focus 4).

- [ ] **Step 1:** Implement the three files. This UI is verified visually rather than with unit tests; its logic lives in tested core types.
- [ ] **Step 2: Visual check.**
  - Temporarily have `main.swift` set up an `NSApplication` (`.accessory`) with 5 controllers, one per mood: working, needs-you (`.permission`), done, error, idle. Drive them with a 30 fps `Timer`. Then `swift run EVCS`.
  - Expected: the robots stand on the bottom of the screen, look like the mockup, and animate per state. Clicks on empty panel areas reach the window behind. A drag moves a robot and dropping it makes it fall with a thud. A click on a calm robot shows the status bubble.
  - Screenshot and compare with `robot-v2.html`.
- [ ] **Step 3:** Commit: `feat: robot panels with rendering, wandering, drag and click`.

### Task 10: App shell, menu bar, session jump, build + README

**Files:** Create `Sources/EVCS/AppDelegate.swift`, `Sources/EVCS/StatusMenu.swift`, `Sources/EVCS/SessionJumper.swift`, `Sources/EVCS/EventLog.swift`, `Resources/Info.plist`, `build.sh`, `README.md`. Modify: `Sources/EVCS/main.swift` (final: `NSApplication` + `AppDelegate`).

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `enum SessionJumper { enum Mode { case direct, needsInputList }; static let mode: Mode; static func jump(to sessionId: String) }`. `.direct` opens `claude://code/continue?session=<id>`. `.needsInputList` opens `claude://code/needs-input`. Use `NSWorkspace.shared.open`.
  - `EventLog.append(_ e: HookEvent)` writes `ISO8601 event session tool` lines to `~/Library/Logs/EVCS/events.log`, truncating to empty past 1 MB.

AppDelegate wiring:
- On launch: start `EventServer`. On `.portInUse`, show NSAlert "EVCS is already running" and terminate.
- If `!HookInstaller.isInstalled(~/.claude/settings.json)`, show NSAlert "Install Claude hooks?" with **Install** / **Not now**.
- With no sessions, show one neutral robot. On the first spawn, that controller takes the session id and its color (no new panel). When the last session is removed, a neutral robot drops in again.
- On each event: `EventLog.append`, then `registry.handle`. If spawned, create a controller (drop-in, x spread by index × 120 from the left third of the main screen). Then `controller.update(session:)` and `react` each reaction. A `.leave` reaction → `beginLeaving { registry.remove(id); close }`.
- A 30 fps `Timer` calls `registry.tick` and each controller's `step`. It is invalidated while robots are hidden.
- A 60 s timer calls `sweepStale` → `beginLeaving` for each returned id.
- Frontmost watcher: `NSWorkspace.didActivateApplicationNotification`. If the activated bundle id equals `Bundle(url: URL(fileURLWithPath: "/Applications/Claude.app"))?.bundleIdentifier ?? "com.anthropic.claudefordesktop"`, call `registry.clearAllNeedsYou` and update those controllers.
- A robot `onClick` in needs-you: `registry.clearNeedsYou` for that session, then `SessionJumper.jump(to:)`.
- `StatusMenu`: an `NSStatusItem` whose icon is a 18 pt template image of the robot head rendered with `VoxelPainter`. Menu items: **Hide robots**/**Show robots**, **Install hooks**/**Remove hooks** (by `isInstalled`), **Go to session needing you** (only while `firstNeedingYou != nil`), **Quit EVCS**. While any session needs you, the icon title is `✋` and blinks at 1 Hz. This happens whether or not robots are hidden; hidden robots stay hidden.

- [ ] **Step 1:** Write `Info.plist`:
  - `CFBundleIdentifier` `local.evcs.app`
  - `CFBundleName` `EVCS`
  - `CFBundleExecutable` `EVCS`
  - `CFBundlePackageType` `APPL`
  - `CFBundleShortVersionString` `1.0`
  - `LSUIElement` true
  - `LSMinimumSystemVersion` 15.0

  Write `build.sh` (`set -euo pipefail`):
  - `swift build -c release`
  - recreate `EVCS.app/Contents/{MacOS,Resources}`
  - copy `.build/release/EVCS` and `Resources/Info.plist`
  - `codesign --force -s - EVCS.app`
  - echo "Built EVCS.app — double-click to launch"
- [ ] **Step 2:** Implement `AppDelegate`, `StatusMenu`, `SessionJumper` (temporarily `mode = .direct`) and `EventLog`. Set the final `main.swift`.
- [ ] **Step 3:** Run `./build.sh`. Expected: `Built EVCS.app`. Then `swift test`. Expected: all tests pass.
- [ ] **Step 4: Live check.**
  - `open EVCS.app`, then choose Install hooks. `~/.claude/settings.json` now has the 11 events, plus a backup file, with `enabledPlugins`/`outputStyle`/etc. unchanged.
  - Start a new Claude Code session in the desktop app and ask it to run `ls`. Expected: a blue robot drops in, works (⚙️), then celebrates.
  - `events.log` shows SessionStart … Stop.
- [ ] **Step 5: Verify the deep link** (spec §7.4). Open two Claude Code sessions, A and B, and show B in Claude. Take A's `session_id` from `events.log` and run `open "claude://code/continue?session=<A id>"`. Ask the user whether Claude switched to session A.
  - **Yes:** keep `mode = .direct`.
  - **No:** set `mode = .needsInputList`.
  - Tell the user which mode shipped.
- [ ] **Step 6: Needs-you check.** In a session with default permissions, ask Claude to run `touch /tmp/evcs-test`. Expected: the robot jumps with `✋ Need your OK!` and the menu bar shows a blinking ✋. Clicking the robot opens Claude (per mode) and the alert stops. Repeat, then switch to Claude via Cmd-Tab. Expected: the alert stops.
- [ ] **Step 7: Second instance.** Run `open -n EVCS.app` while one is running. Expected: the "EVCS is already running" alert, the second quits, the first is still responsive (Review Focus 3).
- [ ] **Step 8:** Write `README.md`: what EVCS is (2 lines); 3 steps (`./build.sh`, double-click `EVCS.app`, click **Install hooks**); how to remove (menu → Remove hooks, then Quit); the log location.
- [ ] **Step 9:** Commit: `feat: app shell, menu bar, session jump, build script`.
