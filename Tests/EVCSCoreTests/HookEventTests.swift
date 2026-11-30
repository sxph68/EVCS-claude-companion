import Foundation
import Testing
@testable import EVCSCore

@Suite struct HookEventTests {
    @Test func decodesPreToolUse() throws {
        let json = #"{"session_id":"abc","cwd":"/Users/x/proj/EVCS","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"npm test"},"transcript_path":"/t"}"#
        let e = try HookEvent.decode(Data(json.utf8))
        #expect(e.sessionId == "abc")
        #expect(e.hookEventName == "PreToolUse")
        #expect(e.toolName == "Bash")
        #expect(e.toolInput?["command"]?.stringValue == "npm test")
        #expect(e.projectName == "EVCS")
    }

    @Test func missingCwdGivesClaude() throws {
        let json = #"{"session_id":"abc","hook_event_name":"Stop"}"#
        let e = try HookEvent.decode(Data(json.utf8))
        #expect(e.cwd == nil)
        #expect(e.projectName == "Claude")
    }

    @Test func emptyCwdGivesClaude() throws {
        let json = #"{"session_id":"abc","cwd":"","hook_event_name":"Stop"}"#
        #expect(try HookEvent.decode(Data(json.utf8)).projectName == "Claude")
    }

    @Test func decodesNotification() throws {
        let json = #"{"session_id":"abc","cwd":"/a","hook_event_name":"Notification","notification_type":"permission_prompt","message":"Claude needs your permission to use Bash"}"#
        let e = try HookEvent.decode(Data(json.utf8))
        #expect(e.notificationType == "permission_prompt")
        #expect(e.message == "Claude needs your permission to use Bash")
    }

    @Test func rejectsMissingSessionId() {
        let json = #"{"cwd":"/a","hook_event_name":"Stop"}"#
        #expect(throws: (any Error).self) { try HookEvent.decode(Data(json.utf8)) }
    }

    @Test func decodesNestedToolInput() throws {
        let json = #"{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"X","tool_input":{"n":3,"b":true,"a":[1,"x",null],"o":{"k":"v"}}}"#
        let e = try HookEvent.decode(Data(json.utf8))
        #expect(e.toolInput?["n"] == .number(3))
        #expect(e.toolInput?["b"] == .bool(true))
        #expect(e.toolInput?["a"] == .array([.number(1), .string("x"), .null]))
        #expect(e.toolInput?["o"] == .object(["k": .string("v")]))
        #expect(e.toolInput?["n"]?.stringValue == nil)
    }
}
