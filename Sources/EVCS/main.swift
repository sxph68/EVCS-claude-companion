import EVCSCore
import Foundation

// Temporary (Task 8): print each event so the server can be checked from the shell.
setvbuf(stdout, nil, _IOLBF, 0)
let server = EventServer { event in
    print("\(event.hookEventName) \(event.sessionId)")
}
do {
    try server.start()
    print("EVCS listening on 127.0.0.1:47823")
} catch {
    print("EVCS could not start: \(error)")
    exit(1)
}
RunLoop.main.run()
