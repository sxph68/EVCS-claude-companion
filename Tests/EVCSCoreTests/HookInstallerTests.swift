import Foundation
import Testing
@testable import EVCSCore

@Suite struct HookInstallerTests {
    func obj(_ d: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: d) as? [String: Any])
    }

    func entries(_ root: [String: Any], _ event: String) -> [[String: Any]] {
        ((root["hooks"] as? [String: Any])?[event] as? [[String: Any]]) ?? []
    }

    func commands(_ entry: [String: Any]) -> [String] {
        ((entry["hooks"] as? [[String: Any]]) ?? []).compactMap { $0["command"] as? String }
    }

    func evcsCount(_ root: [String: Any], _ event: String) -> Int {
        entries(root, event).filter { commands($0).contains(HookInstaller.command) }.count
    }

    func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("evcs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func commandAndEventsMatchSpec() {
        #expect(HookInstaller.command == "curl -s -m 1 -X POST --data-binary @- http://127.0.0.1:47823/event >/dev/null 2>&1 || true")
        #expect(HookInstaller.events == ["SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse",
                                         "PostToolUseFailure", "PermissionRequest", "PermissionDenied", "Notification",
                                         "Stop", "StopFailure"])
    }

    @Test func installIntoNilCreatesAllEvents() throws {
        let root = try obj(try HookInstaller.install(into: nil))
        #expect((root["hooks"] as? [String: Any])?.count == 11)
        for e in HookInstaller.events {
            #expect(entries(root, e).count == 1)
            #expect(evcsCount(root, e) == 1)
            let hook = (entries(root, e).first?["hooks"] as? [[String: Any]])?.first
            #expect(hook?["type"] as? String == "command")
            #expect(hook?["timeout"] as? Int == 2)
        }
    }

    @Test func installKeepsUnrelatedKeys() throws {
        let input = Data(#"{"enabledPlugins":{"a":true},"outputStyle":"Concise"}"#.utf8)
        let root = try obj(try HookInstaller.install(into: input))
        #expect((root["enabledPlugins"] as? [String: Bool]) == ["a": true])
        #expect(root["outputStyle"] as? String == "Concise")
    }

    @Test func installKeepsOtherHooks() throws {
        let input = Data(#"{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"echo hi"}]}]}}"#.utf8)
        let root = try obj(try HookInstaller.install(into: input))
        let pre = entries(root, "PreToolUse")
        #expect(pre.count == 2)
        #expect(commands(pre[0]) == ["echo hi"])
        #expect(pre[0]["matcher"] as? String == "Bash")
        #expect(evcsCount(root, "PreToolUse") == 1)
    }

    @Test func installTwiceNoDuplicates() throws {
        let once = try HookInstaller.install(into: nil)
        let root = try obj(try HookInstaller.install(into: once))
        for e in HookInstaller.events { #expect(evcsCount(root, e) == 1) }
    }

    @Test func removeLeavesOtherHooksAndDropsEmpty() throws {
        let input = Data(#"{"theme":"dark","hooks":{"PreToolUse":[{"hooks":[{"type":"command","command":"echo hi"}]}]}}"#.utf8)
        let installed = try HookInstaller.install(into: input)
        let root = try obj(try HookInstaller.remove(from: installed))
        #expect(root["theme"] as? String == "dark")
        let hooks = try #require(root["hooks"] as? [String: Any])
        #expect(Array(hooks.keys) == ["PreToolUse"])
        #expect(commands(entries(root, "PreToolUse")[0]) == ["echo hi"])
    }

    @Test func removeDropsEmptyHooksObject() throws {
        let installed = try HookInstaller.install(into: Data(#"{"theme":"dark"}"#.utf8))
        let root = try obj(try HookInstaller.remove(from: installed))
        #expect(root["hooks"] == nil)
        #expect(root["theme"] as? String == "dark")
    }

    @Test func isInstalledTrueOnlyWhenAllEventsPresent() throws {
        #expect(!HookInstaller.isInstalled(nil))
        #expect(!HookInstaller.isInstalled(Data("{not json".utf8)))
        let full = try HookInstaller.install(into: nil)
        #expect(HookInstaller.isInstalled(full))
        var root = try obj(full)
        var hooks = root["hooks"] as! [String: Any]
        hooks["Stop"] = nil
        root["hooks"] = hooks
        #expect(!HookInstaller.isInstalled(try JSONSerialization.data(withJSONObject: root)))
    }

    @Test func malformedJSONThrowsAndFileUntouched() throws {
        let dir = try tempDir()
        let file = dir.appendingPathComponent("settings.json")
        let bytes = Data("{not json".utf8)
        try bytes.write(to: file)
        #expect(throws: (any Error).self) { try HookInstaller.installFile(at: file, now: Date()) }
        #expect(try Data(contentsOf: file) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["settings.json"])
    }

    @Test func nonObjectJSONThrows() {
        #expect(throws: (any Error).self) { try HookInstaller.install(into: Data("[1,2]".utf8)) }
    }

    @Test func installFileWritesBackup() throws {
        let dir = try tempDir()
        let file = dir.appendingPathComponent("settings.json")
        let original = Data(#"{"outputStyle":"Concise"}"#.utf8)
        try original.write(to: file)
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        try HookInstaller.installFile(at: file, now: now)
        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("settings.json.evcs-backup-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: dir.appendingPathComponent(backups[0])) == original)
        #expect(HookInstaller.isInstalled(try Data(contentsOf: file)))
    }

    @Test func secondBackupInSameSecondKeepsFirst() throws {
        let dir = try tempDir()
        let file = dir.appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: file)
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        try HookInstaller.installFile(at: file, now: now)
        try HookInstaller.removeFile(at: file, now: now)
        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("settings.json.evcs-backup-") }
        #expect(backups.count == 2)
    }

    @Test func installFileCreatesMissingFileAndFolder() throws {
        let file = try tempDir().appendingPathComponent("sub/.claude/settings.json")
        try HookInstaller.installFile(at: file, now: Date())
        #expect(HookInstaller.isInstalled(try Data(contentsOf: file)))
    }

    @Test func installThroughSymlinkKeepsLink() throws {
        let dir = try tempDir()
        let real = dir.appendingPathComponent("dotfiles/settings.json")
        try FileManager.default.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"theme":"dark"}"#.utf8).write(to: real)
        let link = dir.appendingPathComponent("settings.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try HookInstaller.installFile(at: link, now: Date())
        let attrs = try FileManager.default.attributesOfItem(atPath: link.path)
        #expect(attrs[.type] as? FileAttributeType == .typeSymbolicLink)
        #expect(HookInstaller.isInstalled(try Data(contentsOf: real)))
    }

    @Test func installKeepsFilePermissions() throws {
        let file = try tempDir().appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try HookInstaller.installFile(at: file, now: Date())
        let perms = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(perms == 0o600)
    }
}
