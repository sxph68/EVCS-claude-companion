import AppKit
import EVCSCore

/// Plays the robot bleeps. Sounds are built once; bleeps that pile up within a moment are skipped
/// so several robots changing at once make one sound, not a racket.
@MainActor
final class BleepPlayer {
    private var sounds: [Bleep: NSSound] = [:]
    private var lastPlayed = Date.distantPast
    private let gap: TimeInterval = 0.4

    func play(_ bleep: Bleep) {
        let now = Date()
        guard now.timeIntervalSince(lastPlayed) >= gap else { return }
        lastPlayed = now
        let sound = sounds[bleep] ?? NSSound(data: bleep.wavData())
        sounds[bleep] = sound
        sound?.stop()
        sound?.play()
    }
}
