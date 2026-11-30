import Foundation
import Testing
@testable import EVCSCore

@Suite struct BleepTests {
    @Test func needsYouBleepsOnEveryReason() {
        for r in [NeedReason.permission, .question, .plan, .waiting] {
            #expect(Bleep.forChange(from: .working, to: .needsYou(r)) == .needsYou)
        }
    }

    @Test func doneAndErrorBleep() {
        #expect(Bleep.forChange(from: .working, to: .done) == .done)
        #expect(Bleep.forChange(from: .working, to: .error) == .error)
    }

    @Test func quietMoodsDoNotBleep() {
        #expect(Bleep.forChange(from: .done, to: .idle) == nil)
        #expect(Bleep.forChange(from: .idle, to: .working) == nil)
        #expect(Bleep.forChange(from: .working, to: .smallFail) == nil)
    }

    @Test func sameMoodAgainDoesNotBleep() {
        #expect(Bleep.forChange(from: .needsYou(.permission), to: .needsYou(.permission)) == nil)
        #expect(Bleep.forChange(from: .done, to: .done) == nil)
    }

    @Test func switchingNeedReasonBleepsAgain() {
        #expect(Bleep.forChange(from: .needsYou(.waiting), to: .needsYou(.permission)) == .needsYou)
    }

    @Test func brandNewSessionBleepsOnlyForLoudMoods() {
        #expect(Bleep.forChange(from: nil, to: .idle) == nil)
        #expect(Bleep.forChange(from: nil, to: .needsYou(.question)) == .needsYou)
    }

    @Test func wavIsValidAndShort() {
        for b in [Bleep.needsYou, .done, .error] {
            let wav = b.wavData()
            #expect(String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
            #expect(String(decoding: wav[8..<12], as: UTF8.self) == "WAVE")
            let dataSize = wav[40..<44].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            #expect(Int(dataSize) == wav.count - 44)
            let seconds = Double(dataSize) / Double(Bleep.sampleRate * 2)
            #expect(seconds > 0.1 && seconds < 0.8)
        }
    }

    @Test func eachBleepSoundsDifferent() {
        #expect(Bleep.needsYou.wavData() != Bleep.done.wavData())
        #expect(Bleep.done.wavData() != Bleep.error.wavData())
    }

    @Test func samplesStartAndEndSilentSoNoClicks() {
        let s = Bleep.done.samples()
        #expect(abs(s.first ?? 1) < 0.01)
        #expect(abs(s.last ?? 1) < 0.01)
        #expect(s.allSatisfy { abs($0) <= 1 })
    }
}
