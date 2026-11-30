import Testing
@testable import EVCSCore

@Suite struct ToolActivityTests {
    private func bash(_ cmd: String) -> [String: JSONValue] { ["command": .string(cmd)] }

    @Test(arguments: ["Edit", "Write", "MultiEdit", "NotebookEdit"])
    func editToolsArePencil(_ name: String) {
        #expect(ToolActivity.emoji(toolName: name, input: nil) == "✏️")
    }

    @Test(arguments: ["Read", "Grep", "Glob", "LS"])
    func readToolsAreMagnifier(_ name: String) {
        #expect(ToolActivity.emoji(toolName: name, input: nil) == "🔍")
    }

    @Test func plainBashIsGear() {
        #expect(ToolActivity.emoji(toolName: "Bash", input: bash("ls -la")) == "⚙️")
        #expect(ToolActivity.emoji(toolName: "Bash", input: nil) == "⚙️")
    }

    @Test(arguments: ["swift test", "npm test", "pytest -q", "go test ./...", "cargo test", "npx vitest"])
    func testBashIsTestTube(_ cmd: String) {
        #expect(ToolActivity.emoji(toolName: "Bash", input: bash(cmd)) == "🧪")
    }

    @Test func latestIsNotATest() {
        #expect(ToolActivity.emoji(toolName: "Bash", input: bash("echo latest")) == "⚙️")
    }

    @Test(arguments: ["WebFetch", "WebSearch"])
    func webToolsAreGlobe(_ name: String) {
        #expect(ToolActivity.emoji(toolName: name, input: nil) == "🌐")
    }

    @Test(arguments: ["Task", "Agent"])
    func agentToolsAreRobot(_ name: String) {
        #expect(ToolActivity.emoji(toolName: name, input: nil) == "🤖")
    }

    @Test func otherToolsAreBrain() {
        #expect(ToolActivity.emoji(toolName: "mcp__x__y", input: nil) == "🧠")
    }

    @Test func editDetailIsFileName() {
        #expect(ToolActivity.detail(toolName: "Edit", input: ["file_path": .string("/a/b/main.swift")]) == "main.swift")
    }

    @Test func longBashDetailIsTruncated() {
        let cmd = String(repeating: "a", count: 60)
        #expect(ToolActivity.detail(toolName: "Bash", input: bash(cmd)) == String(repeating: "a", count: 40) + "…")
    }

    @Test func shortBashDetailIsWhole() {
        #expect(ToolActivity.detail(toolName: "Bash", input: bash("ls -la")) == "ls -la")
    }

    @Test func grepDetailIsPattern() {
        #expect(ToolActivity.detail(toolName: "Grep", input: ["pattern": .string("foo")]) == "foo")
    }

    @Test func webFetchDetailIsHost() {
        #expect(ToolActivity.detail(toolName: "WebFetch", input: ["url": .string("https://docs.swift.org/x")]) == "docs.swift.org")
    }

    @Test func webSearchDetailIsTrimmedQuery() {
        #expect(ToolActivity.detail(toolName: "WebSearch", input: ["query": .string("swift actors")]) == "swift actors")
        let long = String(repeating: "q", count: 50)
        #expect(ToolActivity.detail(toolName: "WebSearch", input: ["query": .string(long)]) == String(repeating: "q", count: 40) + "…")
    }

    @Test func unknownToolDetailIsName() {
        #expect(ToolActivity.detail(toolName: "mcp__x__y", input: nil) == "mcp__x__y")
    }

    @Test func missingInputFallsBackToName() {
        #expect(ToolActivity.detail(toolName: "Edit", input: nil) == "Edit")
    }
}
