import XCTest
@testable import OpenHearHaptics

final class OutCuesTests: XCTestCase {
    func testNoTwoCuesAreTooAlike() {
        let cues = OutCues.sounds + [OutCues.sudden]
        for (index, first) in cues.enumerated() {
            for second in cues[(index + 1)...] {
                let distance = RhythmDistance.between(first.pulses, second.pulses)
                XCTAssertGreaterThan(distance, 0.25, "\(first.name) and \(second.name): \(distance)")
            }
        }
    }

    func testDistanceOfACueToItselfIsZero() {
        for cue in OutCues.sounds {
            XCTAssertEqual(RhythmDistance.between(cue.pulses, cue.pulses), 0, accuracy: 0.0001)
        }
    }

    /// Why Out mode has its own set: on one motor the wristband's doorbell and knock nearly match.
    func testWristbandRhythmsAreTooAlikeOnOneMotor() throws {
        func pulses(_ id: Int) throws -> [CuePulse] {
            let pattern = try XCTUnwrap(PatternLibrary.pattern(id: id))
            return HapticPlan.events(for: pattern, intensity: 180, tuning: .defaults).map {
                CuePulse(startMs: Int(($0.relativeTime * 1000).rounded()), durationMs: Int(($0.duration * 1000).rounded()))
            }
        }
        XCTAssertLessThan(RhythmDistance.between(try pulses(2), try pulses(7)), 0.2)
    }

    func testCuesAreFullStrengthAndShort() {
        for cue in OutCues.sounds {
            XCTAssertTrue(cue.pulses.allSatisfy { $0.intensity == 1 }, cue.name)
            XCTAssertLessThanOrEqual(cue.totalMs, 2100, cue.name)
        }
    }

    func testCueIdsMatchTheSoundClasses() {
        XCTAssertEqual(Set(OutCues.sounds.map(\.id)), Set(PatternLibrary.all.map(\.id)))
        XCTAssertTrue(OutCues.outside.union(OutCues.home).isSubset(of: Set(OutCues.sounds.map(\.id))))
    }
}

final class OutGateTests: XCTestCase {
    private func hit(_ label: String, _ confidence: Double = 0.9) -> [LabelScore] {
        [LabelScore(label: label, confidence: confidence)]
    }
    private let all = Set(1...9)

    func testSteadyTalkingBuzzesOnce() {
        var gate = OutGate(enabled: all)
        let fired = (0..<120).filter { gate.consider(hit("speech"), at: Double($0)) != nil }
        XCTAssertEqual(fired, [0])
    }

    func testTalkingBuzzesAgainAfterAQuietSpell() {
        var gate = OutGate(enabled: all)
        XCTAssertNotNil(gate.consider(hit("speech"), at: 0))
        XCTAssertNil(gate.consider(hit("speech"), at: 14))
        XCTAssertNil(gate.consider(hit("speech"), at: 20))
        XCTAssertNotNil(gate.consider(hit("speech"), at: 36))
    }

    func testAlarmKeepsRepeating() {
        var gate = OutGate(enabled: all)
        let fired = (0..<10).filter { gate.consider(hit("siren"), at: Double($0)) != nil }
        XCTAssertEqual(fired, [0, 3, 6, 9])
    }

    func testALessUrgentCueWaitsAndIsNotLost() {
        var gate = OutGate(enabled: all)
        XCTAssertEqual(gate.consider(hit("siren"), at: 0)?.patternId, 3)
        XCTAssertNil(gate.consider(hit("dog_bark"), at: 0.75))
        XCTAssertEqual(gate.consider(hit("dog_bark"), at: 1.75)?.patternId, 4)
    }

    func testAnAlarmInterruptsALessUrgentCue() {
        var gate = OutGate(enabled: all)
        XCTAssertNotNil(gate.consider(hit("baby_crying"), at: 0))
        XCTAssertEqual(gate.consider(hit("siren"), at: 0.5)?.patternId, 3)
    }

    func testAlarmWinsWhenTwoSoundsArriveTogether() {
        var gate = OutGate(enabled: all)
        let both = hit("speech", 0.99) + hit("smoke_detector", 0.7)
        XCTAssertEqual(gate.consider(both, at: 0)?.patternId, 3)
    }

    func testThePhonesOwnBuzzIsNotAKnock() {
        var gate = OutGate(enabled: all)
        gate.notePlaying(until: 1)
        XCTAssertNil(gate.consider(hit("knock"), at: 2))
        XCTAssertNotNil(gate.consider(hit("knock"), at: 3))
    }

    func testSwitchedOffAndUnsureSoundsAreIgnored() {
        var gate = OutGate(enabled: [3])
        XCTAssertNil(gate.consider(hit("speech"), at: 0))
        XCTAssertNil(gate.consider(hit("siren", 0.59), at: 1))
        XCTAssertNil(gate.consider(hit("siren", .nan), at: 2))
        XCTAssertNotNil(gate.consider(hit("siren", 0.6), at: 3))
    }
}

final class SuddenSoundTests: XCTestCase {
    func testABangInAQuietPlaceIsNoticedOnce() {
        var detector = SuddenSoundDetector()
        for step in 0..<50 { XCTAssertFalse(detector.consider(levelDb: -60, at: Double(step) / 10)) }
        XCTAssertTrue(detector.consider(levelDb: -20, at: 5))
        XCTAssertFalse(detector.consider(levelDb: -20, at: 5.1))
    }

    func testASteadyLoudStreetIsNotSudden() {
        var detector = SuddenSoundDetector()
        for step in 0..<300 { XCTAssertFalse(detector.consider(levelDb: -25, at: Double(step) / 10)) }
    }

    func testItsOwnBuzzAndQuietSoundsDoNotCount() {
        var detector = SuddenSoundDetector()
        for step in 0..<50 { _ = detector.consider(levelDb: -80, at: Double(step) / 10) }
        XCTAssertFalse(detector.consider(levelDb: -20, at: 5, ignore: true))
        XCTAssertFalse(detector.consider(levelDb: -50, at: 5.1))
        XCTAssertFalse(detector.consider(levelDb: -.infinity, at: 5.2))
    }
}

final class ListeningHealthTests: XCTestCase {
    func testHealthyWhileSoundAndAnswersArrive() {
        var health = ListeningHealth(startedAt: 0)
        for second in 1...60 {
            health.heardLevel(-60, at: Double(second))
            health.gotAnswer(at: Double(second))
            XCTAssertNil(health.problem(at: Double(second)))
        }
    }

    func testADeadMicrophoneIsNoticedInThreeSeconds() {
        let health = ListeningHealth(startedAt: 0)
        XCTAssertNil(health.problem(at: 2.9))
        XCTAssertEqual(health.problem(at: 3), .noSound)
    }

    func testAMutedMicrophoneIsNoticed() {
        var health = ListeningHealth(startedAt: 0)
        for second in 1...6 {
            health.heardLevel(-.infinity, at: Double(second))
            health.gotAnswer(at: Double(second))
        }
        XCTAssertEqual(health.problem(at: 6), .flatSignal)
    }

    func testAStuckClassifierIsNoticed() {
        var health = ListeningHealth(startedAt: 0)
        for second in 1...8 { health.heardLevel(-50, at: Double(second)) }
        XCTAssertEqual(health.problem(at: 8), .noAnswers)
    }

    /// Restarting must never feel like "all is well" before there is proof.
    func testARestartIsNotProof() {
        var health = ListeningHealth(startedAt: 0)
        health.restarted(at: 10, after: .noSound)
        XCTAssertEqual(health.problem(at: 11), .noSound)
        health.heardLevel(-50, at: 11)
        XCTAssertEqual(health.problem(at: 11), .noSound)
        health.gotAnswer(at: 12)
        XCTAssertNil(health.problem(at: 12))
    }
}

final class FieldLogTests: XCTestCase {
    func testLogCountsAndCSV() throws {
        var log = FieldLog()
        let first = log.add(.felt, sound: "Dog barking", confidence: 0.81, date: Date(timeIntervalSince1970: 0))
        log.add(.missed, sound: "Knock, \"front\" door", date: Date(timeIntervalSince1970: 60))
        log.judge(first, .right)
        XCTAssertEqual(log.rightCount, 1)
        XCTAssertEqual(log.missedCount, 1)
        XCTAssertEqual(log.csv, """
        time,what,sound,confidence,verdict
        1970-01-01T00:00:00Z,felt,"Dog barking",0.81,right
        1970-01-01T00:01:00Z,missed,"Knock, ""front"" door",,

        """)
        XCTAssertEqual(try JSONDecoder().decode(FieldLog.self, from: JSONEncoder().encode(log)).entries.count, 2)
    }

    func testBackgroundBuzzesFallIntoThreeGroups() {
        let counts = Set((1...9).map { OutBackground.plan(forPatternId: $0).count })
        XCTAssertEqual(counts, [1, 3, 5])
        XCTAssertFalse(counts.contains(OutBackground.statusCount))
    }
}
