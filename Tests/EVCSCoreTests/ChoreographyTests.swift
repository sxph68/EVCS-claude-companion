import Foundation
import Testing
@testable import EVCSCore

@Suite struct ChoreographyTests {
    let body = RGB(hex: "#5b8def")

    @Test(arguments: [NeedReason.permission, .question, .plan, .waiting])
    func needsYouStandsAndShowsReason(_ r: NeedReason) {
        for t in stride(from: 0.0, to: 3.0, by: 0.37) {
            let f = Choreography.frame(mood: .needsYou(r), t: t, moodAge: t, body: body)
            #expect(f.walkSpeed == 0)
            #expect(f.bubble == r.bubble)
            #expect(f.pose.face == .alarm)
            #expect(f.pose.eye == .eyeWarn)
        }
    }

    @Test func workingFocusEyes() {
        let f = Choreography.frame(mood: .working, t: 1.3, moodAge: 1, body: body)
        #expect(f.pose.face == .focus)
        #expect(f.pose.eye == .eyeGlow)
        #expect(f.walkSpeed == 70)
        #expect(f.dx == 0)
        #expect(f.pose.body == body)
    }

    @Test func doneHappyArmsUp() {
        let f = Choreography.frame(mood: .done, t: 0.4, moodAge: 0.4, body: body)
        #expect(f.pose.face == .happy)
        #expect(f.pose.arms == .up)
        #expect(f.bubble == "🎉 DONE!!")
        #expect(f.walkSpeed == 0)
        #expect(f.particles.contains { if case .confetti = $0.kind { true } else { false } })
    }

    @Test func errorDeadRedEyes() {
        for age in [0.1, 1.2, 2.0, 2.9] {
            let f = Choreography.frame(mood: .error, t: age, moodAge: age, body: body)
            #expect(f.pose.face == .dead)
            #expect(f.pose.eye == .eyeBad)
            #expect(f.walkSpeed == 0)
        }
    }

    @Test func errorKeelsOverThenRises() {
        let shaking = Choreography.frame(mood: .error, t: 0.5, moodAge: 0.5, body: body)
        let lying = Choreography.frame(mood: .error, t: 2.0, moodAge: 2.0, body: body)
        let risen = Choreography.frame(mood: .error, t: 3.0, moodAge: 3.0, body: body)
        #expect(shaking.rotation == 0)
        #expect(shaking.bubble == "😵 ERROR!")
        #expect(abs(lying.rotation - 1.45) < 1e-9)
        #expect(lying.bubble == "💀 ...")
        #expect(abs(risen.rotation) < 1e-9)
    }

    @Test func smallFailFlinchesThenRecovers() {
        let early = Choreography.frame(mood: .smallFail, t: 0.2, moodAge: 0.2, body: body)
        let late = Choreography.frame(mood: .smallFail, t: 0.6, moodAge: 0.6, body: body)
        #expect(early.pose.face == .dead)
        #expect(late.pose.face != .dead)
        #expect(abs(early.dx - (-8 * (1 - 0.2 / 0.5))) < 1e-9)
        #expect(late.dx == 0)
        #expect(early.bubble == "😬")
        #expect(early.walkSpeed == 0)
    }

    @Test func idleWandersSlowlyAndSleepsStill() {
        let looking = Choreography.frame(mood: .idle, t: 0.5, moodAge: 0.5, body: body)
        #expect(looking.walkSpeed == 20)
        #expect(looking.bubble == nil)
        let asleep = Choreography.frame(mood: .idle, t: 4.0, moodAge: 4.0, body: body)
        #expect(asleep.walkSpeed == 0)
        #expect(asleep.bubble == "💤")
        #expect(asleep.particles.contains { if case .zzz = $0.kind { true } else { false } })
    }

    @Test func idleCycleRepeatsEvery5_5s() {
        let a = Choreography.frame(mood: .idle, t: 1.9, moodAge: 0, body: body)
        let b = Choreography.frame(mood: .idle, t: 1.9 + 5.5, moodAge: 0, body: body)
        #expect(a.bubble == b.bubble)
    }

    @Test func dragFlails() {
        let f = Choreography.dragFrame(t: 0.3, body: body)
        #expect(f.pose.face == .alarm)
        #expect(f.pose.arms == .flail)
    }

    @Test func landSquashes() {
        let f = Choreography.landFrame(progress: 0.5, body: body)
        #expect(abs(f.scaleY - 0.75) < 1e-9)
        #expect(abs(f.scaleX - 1 / 0.75) < 1e-9)
        let end = Choreography.landFrame(progress: 1, body: body)
        #expect(abs(end.scaleY - 1) < 1e-9)
    }

    @Test func leaveWavesAndWalksFast() {
        let a = Choreography.leaveFrame(t: 0.0, body: body)
        let b = Choreography.leaveFrame(t: 0.13, body: body)
        #expect(a.bubble == "👋")
        #expect(a.walkSpeed == 140)
        #expect(Set([a.pose.arms, b.pose.arms]) == [.wave, .wave2])
    }
}
