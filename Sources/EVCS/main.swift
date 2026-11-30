import AppKit

// Build-time helper: `EVCS --make-icon <folder.iconset>` writes the app icon images and exits.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--make-icon" {
    do {
        try AppIcon.writeIconset(to: URL(fileURLWithPath: CommandLine.arguments[2]))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Could not make the icon: \(error)\n".utf8))
        exit(1)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
