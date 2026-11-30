import Foundation

public enum ParticleKind: Sendable {
    case emoji(String), confetti(RGB), zzz
}

/// A little effect drawn around the robot. dx/dy are relative to the drawn feet (y grows downward).
public struct Particle: Sendable {
    public let kind: ParticleKind
    public let dx, dy, size, alpha: Double

    public init(kind: ParticleKind, dx: Double, dy: Double, size: Double, alpha: Double) {
        self.kind = kind
        self.dx = dx
        self.dy = dy
        self.size = size
        self.alpha = alpha
    }
}

/// Everything needed to draw one robot for one instant.
public struct RobotFrame: Sendable {
    public var dx, lift, rotation, scaleX, scaleY: Double
    public var pose: RobotPose
    public var bubble: String?
    public var bubbleScale, bubbleShakeX: Double
    public var particles: [Particle]
    /// How fast the controller should walk the robot along the floor, in pt/s.
    public var walkSpeed: Double

    public init(pose: RobotPose, dx: Double = 0, lift: Double = 0, rotation: Double = 0,
                scaleX: Double = 1, scaleY: Double = 1, bubble: String? = nil,
                bubbleScale: Double = 1, bubbleShakeX: Double = 0, particles: [Particle] = [],
                walkSpeed: Double = 0) {
        self.pose = pose
        self.dx = dx
        self.lift = lift
        self.rotation = rotation
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.bubble = bubble
        self.bubbleScale = bubbleScale
        self.bubbleShakeX = bubbleShakeX
        self.particles = particles
        self.walkSpeed = walkSpeed
    }
}

/// Mood + time → frame. Ported from the approved mockup's per-state `frame()`.
public enum Choreography {
    private static let red = RGB(hex: "#ff3b3b")
    private static let confettiColors = ["#ff5a5a", "#ffd84a", "#5b8def", "#4fbf8b", "#b07cf2"].map { RGB(hex: $0) }

    public static func frame(mood: Mood, t: Double, moodAge: Double, body: RGB) -> RobotFrame {
        switch mood {
        case .working: working(t, body)
        case .needsYou(let r): needsYou(r, t, body)
        case .done: done(t, moodAge, body)
        case .smallFail: smallFail(t, moodAge, body)
        case .error: error(t, moodAge, body)
        case .idle: idle(t, body)
        }
    }

    public static func dragFrame(t: Double, body: RGB) -> RobotFrame {
        RobotFrame(
            pose: RobotPose(face: .alarm, eye: .eyeWarn, arms: .flail,
                            antennaTip: Int(floor(t * 8)) % 2 == 0 ? red : .eyeWarn, body: body),
            rotation: sin(t * 9) * 0.15,
            particles: [Particle(kind: .emoji("💦"), dx: 34, dy: -86 + sin(t * 9) * 4, size: 13, alpha: 0.9)])
    }

    public static func landFrame(progress: Double, body: RGB) -> RobotFrame {
        let p = min(1, max(0, progress))
        let sy = 1 - 0.25 * sin(p * .pi)
        let puff = 1 - p
        return RobotFrame(
            pose: RobotPose(face: .dead, eye: .eyeGlow, arms: .flail, antennaTip: .white, body: body),
            scaleX: 1 / sy, scaleY: sy,
            particles: [
                Particle(kind: .emoji("💨"), dx: -34 - p * 18, dy: -4, size: 16, alpha: puff),
                Particle(kind: .emoji("💨"), dx: 34 + p * 18, dy: -4, size: 16, alpha: puff),
            ])
    }

    public static func leaveFrame(t: Double, body: RGB) -> RobotFrame {
        RobotFrame(
            pose: RobotPose(face: .happy, eye: .eyeGlow, arms: Int(floor(t * 8)) % 2 == 1 ? .wave : .wave2,
                            antennaTip: body, body: body),
            lift: abs(sin(t * 10)) * 3,
            rotation: sin(t * 10) * 0.05,
            bubble: "👋",
            walkSpeed: 140)
    }

    // MARK: - States

    private static func working(_ t: Double, _ body: RGB) -> RobotFrame {
        let sweat = (0..<3).map { i -> Particle in
            let p = (t * 1.8 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            return Particle(kind: .emoji("💦"), dx: 40 + p * 20, dy: -90 + p * 30, size: 13, alpha: 1 - p)
        }
        return RobotFrame(
            pose: RobotPose(face: .focus, eye: .eyeGlow, arms: sin(t * 10) > 0 ? .down : .flail,
                            antennaTip: sin(t * 12) > 0 ? .white : body, body: body),
            lift: abs(sin(t * 10)) * 4,
            rotation: sin(t * 10) * 0.06,
            particles: sweat,
            walkSpeed: 70)
    }

    private static func needsYou(_ r: NeedReason, _ t: Double, _ body: RGB) -> RobotFrame {
        RobotFrame(
            pose: RobotPose(face: .alarm, eye: .eyeWarn, arms: Int(floor(t * 8)) % 2 == 1 ? .wave : .wave2,
                            antennaTip: Int(floor(t * 6)) % 2 == 1 ? red : .eyeWarn, body: body),
            dx: sin(t * 40) * 1.5,
            lift: abs(sin(t * 6)) * 22,
            bubble: r.bubble,
            bubbleScale: 1 + sin(t * 12) * 0.08,
            bubbleShakeX: sin(t * 50) * 2,
            particles: [
                Particle(kind: .emoji("❗"), dx: -58, dy: -70, size: 26 + sin(t * 12) * 4, alpha: 1),
                Particle(kind: .emoji("❗"), dx: 58, dy: -70, size: 26 + cos(t * 12) * 4, alpha: 1),
            ])
    }

    private static func done(_ t: Double, _ age: Double, _ body: RGB) -> RobotFrame {
        let ph = (age * 0.9).truncatingRemainder(dividingBy: 1)
        let up = max(0, sin(ph * .pi * 2))
        let squash = ph > 0.5 ? 1 + sin((ph - 0.5) * .pi * 2) * 0.18 : 1
        let confetti = (0..<18).map { i -> Particle in
            let a = Double(i) * 2.1
            let p = (age * 0.9 + Double(i) * 0.05).truncatingRemainder(dividingBy: 1)
            return Particle(kind: .confetti(confettiColors[i % 5]),
                            dx: cos(a) * p * 110, dy: -70 + sin(a) * p * 60 + p * p * 90, size: 5, alpha: 1 - p)
        }
        return RobotFrame(
            pose: RobotPose(face: .happy, eye: .eyeGlow, arms: .up, antennaTip: .white, body: body),
            lift: up * 45,
            scaleX: squash, scaleY: 1 / squash,
            bubble: "🎉 DONE!!",
            bubbleScale: 1 + up * 0.25,
            particles: confetti)
    }

    private static func smallFail(_ t: Double, _ age: Double, _ body: RGB) -> RobotFrame {
        let flinching = age < 0.5
        return RobotFrame(
            pose: RobotPose(face: flinching ? .dead : .normal, eye: flinching ? .eyeWarn : .eyeGlow,
                            arms: flinching ? .flail : .down, antennaTip: body, body: body),
            dx: flinching ? -8 * (1 - age / 0.5) : 0,
            rotation: flinching ? -0.12 * (1 - age / 0.5) : 0,
            bubble: "😬",
            bubbleShakeX: flinching ? sin(t * 60) * 2 : 0)
    }

    private static func error(_ t: Double, _ age: Double, _ body: RGB) -> RobotFrame {
        let ph = min(max(age, 0), 3) / 3
        var rot = 0.0, shake = 0.0
        if ph < 0.35 { shake = sin(t * 70) * 5 }
        else if ph < 0.5 { rot = ((ph - 0.35) / 0.15) * 1.45 }
        else if ph < 0.85 { rot = 1.45 }
        else { rot = 1.45 * (1 - (ph - 0.85) / 0.15) }
        var smoke: [Particle] = []
        if ph > 0.45 && ph < 0.9 {
            smoke = (0..<3).map { i in
                let p = (t * 1.2 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                return Particle(kind: .emoji("💨"), dx: 30 + Double(i) * 12, dy: -30 - p * 50, size: 16, alpha: 1 - p)
            }
        }
        return RobotFrame(
            pose: RobotPose(face: .dead, eye: .eyeBad, arms: .flail,
                            antennaTip: Int(floor(t * 10)) % 2 == 1 ? red : .dark, body: body),
            dx: shake,
            rotation: rot,
            bubble: ph < 0.5 ? "😵 ERROR!" : "💀 ...",
            bubbleShakeX: ph < 0.35 ? sin(t * 60) * 3 : 0,
            particles: smoke)
    }

    private static func idle(_ t: Double, _ body: RGB) -> RobotFrame {
        let ph = (t / 5.5).truncatingRemainder(dividingBy: 1)
        let breathe = sin(t * 2) * 0.04
        var face = Face.normal
        var bubble: String?
        var sleeping = false
        if ph < 0.25 {
            face = Int(floor(t * 1.2)) % 2 == 1 ? .lookL : .lookR
        } else if ph < 0.35 {
            face = .happy; bubble = "🎵"
        } else if ph < 0.45 {
            face = .normal; bubble = "❤️"
        } else {
            face = Int(floor(t * 3)) % 7 == 0 ? .normal : .sleepy
            bubble = "💤"
            sleeping = true
        }
        let zzz: [Particle] = sleeping ? (0..<3).map { i in
            let p = (t * 0.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            return Particle(kind: .zzz, dx: 36 + p * 30, dy: -80 - p * 40, size: 10 + p * 12, alpha: 1 - p)
        } : []
        return RobotFrame(
            pose: RobotPose(face: face, eye: .eyeGlow, arms: .down, antennaTip: body, body: body),
            rotation: sin(t * 0.8) * 0.04,
            scaleX: 1 + breathe, scaleY: 1 - breathe,
            bubble: bubble,
            particles: zzz,
            walkSpeed: sleeping ? 0 : 20)
    }
}
