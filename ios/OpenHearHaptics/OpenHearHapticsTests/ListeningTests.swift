import XCTest
@testable import OpenHearHaptics

final class ListeningRulesTests: XCTestCase {
    func testEveryRuleUsesAnExistingFirmwarePattern() {
        let expected: [Int: String] = [
            1: "voice", 2: "doorbell", 3: "alarm", 4: "dog", 5: "traffic",
            6: "media", 7: "knock", 8: "baby_cry", 9: "phone",
        ]
        for rule in ListeningRules.all {
            let pattern = PatternLibrary.pattern(id: rule.patternId)
            XCTAssertNotNil(pattern)
            XCTAssertEqual(pattern?.key, expected[rule.patternId])
        }
        XCTAssertEqual(Set(ListeningRules.all.map(\.patternId)), Set(expected.keys))
    }

    func testRequestedSoundsMapToTheRightPatterns() {
        func id(_ label: String) -> Int? { ListeningRules.rule(forLabel: label)?.patternId }
        XCTAssertEqual(id("knock"), 7)
        XCTAssertEqual(id("door_bell"), 2)
        XCTAssertEqual(id("smoke_detector"), 3)
        XCTAssertEqual(id("siren"), 3)
        XCTAssertEqual(id("police_siren"), 3)
        XCTAssertEqual(id("ambulance_siren"), 3)
        XCTAssertEqual(id("fire_engine_siren"), 3)
        XCTAssertEqual(id("civil_defense_siren"), 3)
        XCTAssertEqual(id("baby_crying"), 8)
    }

    func testTheOtherCanonicalClassesAreMapped() {
        func id(_ label: String) -> Int? { ListeningRules.rule(forLabel: label)?.patternId }
        XCTAssertEqual(id("speech"), 1)
        for label in ["dog", "dog_bark", "dog_bow_wow", "dog_howl"] {
            XCTAssertEqual(id(label), 4, label)
        }
        for label in ["car_horn", "air_horn", "reverse_beeps", "vehicle_skidding", "train_horn"] {
            XCTAssertEqual(id(label), 5, label)
        }
        XCTAssertEqual(id("music"), 6)
        XCTAssertEqual(id("telephone_bell_ringing"), 9)
        XCTAssertEqual(id("ringtone"), 9)
    }

    func testOtherSoundsAreIgnored() {
        for label in ["door_slam", "door", "door_sliding", "telephone", "alarm_clock", "silence",
                      "typing", "tap", "engine_knocking", "car_passing_by", "traffic_noise",
                      "engine", "piano", "shout", "dog_growl", "crying_sobbing"] {
            XCTAssertNil(ListeningRules.rule(forLabel: label), label)
        }
    }

    func testNoLabelIsInTwoRules() {
        let labels = ListeningRules.allLabels
        XCTAssertEqual(labels.count, Set(labels).count)
    }

    func testThresholdMatchesFirmwareMinimum() {
        XCTAssertEqual(ListeningRules.minConfidence, 0.6)
        for rule in ListeningRules.all {
            XCTAssertGreaterThanOrEqual(rule.minConfidence, 0.6)
            XCTAssertGreaterThan(rule.cooldownSeconds, 0)
        }
    }

    func testAlarmOutranksEverything() {
        let alarm = ListeningRules.all.first { $0.patternId == 3 }
        XCTAssertEqual(alarm?.priority, ListeningRules.all.map(\.priority).max())
    }
}

final class SoundGateTests: XCTestCase {
    private func scores(_ pairs: (String, Double)...) -> [LabelScore] {
        pairs.map { LabelScore(label: $0.0, confidence: $0.1) }
    }

    func testBelowThresholdIsIgnored() {
        var gate = SoundGate()
        XCTAssertNil(gate.consider(scores(("knock", 0.59)), at: 0))
        XCTAssertNil(gate.consider(scores(("knock", 0.0)), at: 1))
    }

    func testAtThresholdFires() throws {
        var gate = SoundGate()
        let hit = try XCTUnwrap(gate.consider(scores(("knock", 0.6)), at: 0))
        XCTAssertEqual(hit.patternId, 7)
        XCTAssertEqual(hit.label, "knock")
    }

    func testUnmappedLabelsNeverFire() {
        var gate = SoundGate()
        XCTAssertNil(gate.consider(scores(("door_slam", 0.99), ("typing", 0.99), ("silence", 0.99)), at: 0))
    }

    func testRepeatsInsideTheCooldownAreHidden() throws {
        var gate = SoundGate()
        XCTAssertNotNil(gate.consider(scores(("door_bell", 0.9)), at: 100))
        // Overlapping windows about 0.75 s apart see the same bell.
        XCTAssertNil(gate.consider(scores(("door_bell", 0.95)), at: 100.75))
        XCTAssertNil(gate.consider(scores(("door_bell", 0.95)), at: 101.5))
        XCTAssertNil(gate.consider(scores(("door_bell", 0.95)), at: 103.9))
        XCTAssertNotNil(gate.consider(scores(("door_bell", 0.9)), at: 104.0))
    }

    func testACooldownOnlyCountsFromTheLastFire() {
        var gate = SoundGate()
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 0))
        XCTAssertNil(gate.consider(scores(("knock", 0.9)), at: 1.9))
        // The ignored repeat at 1.9 did not push the cooldown back.
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 2.0))
    }

    func testAContinuingAlarmFiresAgainEachCooldown() {
        var gate = SoundGate()
        var fires = 0
        var t = 0.0
        while t <= 12 {
            if gate.consider(scores(("smoke_detector", 0.95)), at: t) != nil { fires += 1 }
            t += 0.75
        }
        // Fires at 0, 3, 6, 9 and 12.
        XCTAssertEqual(fires, 5)
    }

    func testDifferentPatternsHaveSeparateCooldowns() throws {
        var gate = SoundGate()
        XCTAssertEqual(gate.consider(scores(("knock", 0.9)), at: 0)?.patternId, 7)
        XCTAssertEqual(gate.consider(scores(("door_bell", 0.9)), at: 0.5)?.patternId, 2)
        XCTAssertNil(gate.consider(scores(("knock", 0.9)), at: 1.0))
    }

    func testSeveralSirenLabelsShareOneCooldown() {
        var gate = SoundGate()
        XCTAssertEqual(gate.consider(scores(("police_siren", 0.8)), at: 0)?.patternId, 3)
        XCTAssertNil(gate.consider(scores(("siren", 0.9)), at: 0.75))
        XCTAssertNil(gate.consider(scores(("ambulance_siren", 0.9)), at: 1.5))
        XCTAssertNotNil(gate.consider(scores(("siren", 0.9)), at: 3.0))
    }

    func testHigherPriorityWinsWhenTwoSoundsArriveTogether() throws {
        var gate = SoundGate()
        let first = try XCTUnwrap(gate.consider(scores(("knock", 0.99), ("smoke_detector", 0.7), ("door_bell", 0.8)), at: 0))
        XCTAssertEqual(first.patternId, 3)
        // The next window: the alarm is cooling down, so the doorbell comes through, then the knock.
        let second = try XCTUnwrap(gate.consider(scores(("knock", 0.99), ("smoke_detector", 0.9), ("door_bell", 0.8)), at: 0.75))
        XCTAssertEqual(second.patternId, 2)
        let third = try XCTUnwrap(gate.consider(scores(("knock", 0.99), ("smoke_detector", 0.9), ("door_bell", 0.8)), at: 1.5))
        XCTAssertEqual(third.patternId, 7)
    }

    func testStrongestLabelWinsWithinOnePattern() throws {
        var gate = SoundGate()
        let hit = try XCTUnwrap(gate.consider(scores(("siren", 0.65), ("police_siren", 0.92), ("civil_defense_siren", 0.7)), at: 0))
        XCTAssertEqual(hit.label, "police_siren")
        XCTAssertEqual(hit.confidence, 0.92, accuracy: 1e-9)
    }

    func testAColdCooldownDoesNotBlockALowerScoringButValidLabel() throws {
        // A cooling-down alarm must not hide a doorbell in the same answer.
        var gate = SoundGate()
        XCTAssertNotNil(gate.consider(scores(("siren", 0.9)), at: 0))
        let hit = try XCTUnwrap(gate.consider(scores(("siren", 0.95), ("door_bell", 0.7)), at: 1))
        XCTAssertEqual(hit.patternId, 2)
    }

    func testBadNumbersAreIgnored() {
        var gate = SoundGate()
        XCTAssertNil(gate.consider(scores(("knock", .nan)), at: 0))
        XCTAssertNil(gate.consider(scores(("knock", -1)), at: 0))
        XCTAssertNil(gate.consider([], at: 0))
    }

    func testConfidenceIsCappedAtOne() throws {
        var gate = SoundGate()
        let hit = try XCTUnwrap(gate.consider(scores(("knock", 1.7)), at: 0))
        XCTAssertEqual(hit.confidence, 1.0)
    }

    func testClockGoingBackwardsDoesNotSilenceTheGate() {
        var gate = SoundGate()
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 500))
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 10))
    }

    func testResetClearsCooldowns() {
        var gate = SoundGate()
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 0))
        XCTAssertNil(gate.consider(scores(("knock", 0.9)), at: 0.5))
        gate.reset()
        XCTAssertNotNil(gate.consider(scores(("knock", 0.9)), at: 0.6))
    }

    func testDetectionCarriesTheDate() throws {
        var gate = SoundGate()
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        let hit = try XCTUnwrap(gate.consider(scores(("baby_crying", 0.8)), at: 0, date: when))
        XCTAssertEqual(hit.patternId, 8)
        XCTAssertEqual(hit.heardAt, when)
    }
}

final class LastHeardTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func detection(_ patternId: Int, _ confidence: Double) -> Detection {
        Detection(patternId: patternId, label: "x", confidence: confidence, heardAt: t0)
    }

    func testNothingHeard() {
        XCTAssertEqual(LastHeard.line(for: nil, now: t0, isListening: true), "Nothing heard yet.")
        XCTAssertEqual(LastHeard.line(for: nil, now: t0, isListening: false), "Not listening.")
    }

    func testLineNamesTheSoundAndTime() {
        XCTAssertEqual(
            LastHeard.line(for: detection(2, 0.824), now: t0.addingTimeInterval(3), isListening: true),
            "Last heard: Doorbell, just now (82% sure)"
        )
        XCTAssertEqual(
            LastHeard.line(for: detection(7, 0.6), now: t0.addingTimeInterval(42), isListening: true),
            "Last heard: Knock, 42 seconds ago (60% sure)"
        )
    }

    func testAgoWording() {
        func ago(_ s: Double) -> String { LastHeard.ago(from: t0, to: t0.addingTimeInterval(s)) }
        XCTAssertEqual(ago(-10), "just now")
        XCTAssertEqual(ago(4), "just now")
        XCTAssertEqual(ago(5), "5 seconds ago")
        XCTAssertEqual(ago(59), "59 seconds ago")
        XCTAssertEqual(ago(60), "1 minute ago")
        XCTAssertEqual(ago(125), "2 minutes ago")
        XCTAssertEqual(ago(3599), "59 minutes ago")
        XCTAssertEqual(ago(3600), "1 hour ago")
        XCTAssertEqual(ago(7300), "2 hours ago")
    }
}

final class BuzzPlanTests: XCTestCase {
    func testEveryListenedSoundHasADistinctPlan() throws {
        let plans = try ListeningRules.all.map { try XCTUnwrap(BuzzPlan.plan(forPatternId: $0.patternId)) }
        XCTAssertEqual(Set(plans.map { "\($0.count)-\($0.spacingMs)" }).count, plans.count)
    }

    func testAlarmIsLongestAndFastest() throws {
        let alarm = try XCTUnwrap(BuzzPlan.plan(forPatternId: 3))
        for rule in ListeningRules.all where rule.patternId != 3 {
            let other = try XCTUnwrap(BuzzPlan.plan(forPatternId: rule.patternId))
            XCTAssertGreaterThan(alarm.count, other.count)
            XCTAssertLessThan(alarm.spacingMs, other.spacingMs)
        }
    }

    func testUnknownPatternsHaveNoPlan() {
        XCTAssertNil(BuzzPlan.plan(forPatternId: 0))
        XCTAssertNil(BuzzPlan.plan(forPatternId: 99))
    }
}
