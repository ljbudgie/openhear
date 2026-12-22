import Foundation

// Which sounds the always-on listening mode reacts to, and when.
//
// Pure Foundation, so it builds and is tested on Linux. Nothing here touches the
// microphone. Listening/SoundListener.swift turns Apple's SoundAnalysis results
// into plain (label, confidence) pairs and hands them to SoundGate.
//
// The labels are the identifiers of Apple's built-in classifier
// (SNClassifierIdentifier.version1). The pattern ids are the same as the
// firmware: 1 voice, 2 doorbell, 3 alarm, 4 dog, 5 traffic, 6 media,
// 7 knock, 8 baby crying, 9 phone. The firmware's own keyword table is in
// stream/sound_classifier.py, and its 0.6 minimum confidence is in
// stream/haptic_policy.py.
//
// The new classes follow the Mac mapping where Apple's classifier has a
// matching label:
//   voice   <- speech                        (Mac: "speech" and similar)
//   dog     <- dog, dog_bark, dog_bow_wow, dog_howl
//   traffic <- car_horn, air_horn, reverse_beeps, vehicle_skidding, train_horn
//              (the Mac traffic allowlist is horns, reversing beeps, skidding,
//              tyre squeal and train horn; Apple has no "tyre squeal" label)
//   media   <- music                         (Apple has no television or radio label)
//   phone   <- telephone_bell_ringing, ringtone
// Apple's plain "telephone" label is left out because it may cover dialling
// and other telephone sounds, which the Mac mapping excludes for DTMF.

/// One thing the phone listens for.
struct ListenRule: Hashable {
    /// The wristband pattern to play. Same number as the firmware.
    let patternId: Int
    /// SoundAnalysis version1 labels that mean this sound.
    let labels: [String]
    /// The least confidence (0 to 1) that counts as a hit.
    let minConfidence: Double
    /// After a hit, this many seconds must pass before the same pattern can fire again.
    let cooldownSeconds: TimeInterval
    /// Higher wins when two sounds are heard in the same moment.
    let priority: Int
}

enum ListeningRules {
    /// The firmware's minimum confidence.
    static let minConfidence = 0.6

    /// Apple's classifier has no label called "fire alarm" or "door knock".
    /// "smoke_detector" is its label for smoke and fire alarms, and "knock" is
    /// its label for knocking.
    static let all: [ListenRule] = [
        ListenRule(
            patternId: 3,
            labels: ["smoke_detector", "siren", "civil_defense_siren",
                     "police_siren", "ambulance_siren", "fire_engine_siren"],
            minConfidence: minConfidence,
            // An alarm that keeps going keeps buzzing, about every 3 seconds.
            cooldownSeconds: 3,
            priority: 100
        ),
        ListenRule(
            patternId: 2,
            labels: ["door_bell"],
            minConfidence: minConfidence,
            cooldownSeconds: 4,
            priority: 70
        ),
        ListenRule(
            patternId: 8,
            labels: ["baby_crying"],
            minConfidence: minConfidence,
            cooldownSeconds: 6,
            priority: 60
        ),
        ListenRule(
            patternId: 7,
            labels: ["knock"],
            minConfidence: minConfidence,
            cooldownSeconds: 2,
            priority: 50
        ),
        ListenRule(
            patternId: 9,
            labels: ["telephone_bell_ringing", "ringtone"],
            minConfidence: minConfidence,
            cooldownSeconds: 2,
            priority: 45
        ),
        ListenRule(
            patternId: 4,
            labels: ["dog", "dog_bark", "dog_bow_wow", "dog_howl"],
            minConfidence: minConfidence,
            cooldownSeconds: 1.5,
            priority: 40
        ),
        ListenRule(
            patternId: 1,
            labels: ["speech"],
            minConfidence: minConfidence,
            // Speech carries on, so it is spaced out more than a knock.
            cooldownSeconds: 3,
            priority: 35
        ),
        ListenRule(
            patternId: 5,
            labels: ["car_horn", "air_horn", "reverse_beeps", "vehicle_skidding", "train_horn"],
            minConfidence: minConfidence,
            cooldownSeconds: 2,
            priority: 30
        ),
        ListenRule(
            patternId: 6,
            labels: ["music"],
            minConfidence: minConfidence,
            cooldownSeconds: 3,
            priority: 20
        ),
    ]

    /// Every label the app uses, to check against the classifier on a real device.
    static var allLabels: [String] { all.flatMap(\.labels) }

    /// The rule for a label, or nil if the app ignores it.
    static func rule(forLabel label: String, in rules: [ListenRule] = all) -> ListenRule? {
        rules.first { $0.labels.contains(label) }
    }
}

/// One classifier answer: a label and how sure it is.
struct LabelScore: Equatable {
    let label: String
    let confidence: Double
}

/// A sound the phone should tell you about.
struct Detection: Equatable, Identifiable {
    let id = UUID()
    let patternId: Int
    let label: String
    let confidence: Double
    /// When it was heard.
    let heardAt: Date

    static func == (lhs: Detection, rhs: Detection) -> Bool {
        lhs.patternId == rhs.patternId && lhs.label == rhs.label
            && lhs.confidence == rhs.confidence && lhs.heardAt == rhs.heardAt
    }
}

/// Decides which classifier answers become vibrations: confidence threshold
/// first, then a per-pattern cooldown so one doorbell does not buzz ten times.
///
/// The classifier answers about every 0.75 seconds, and each answer overlaps the
/// last, so one knock is usually seen two or three times. The cooldown hides the
/// repeats. A sound that carries on (an alarm) fires again each time its
/// cooldown ends.
struct SoundGate {
    private(set) var rules: [ListenRule]
    private var lastFired: [Int: TimeInterval] = [:]

    init(rules: [ListenRule] = ListeningRules.all) {
        self.rules = rules
    }

    /// Looks at one classifier answer.
    /// - Parameters:
    ///   - scores: label and confidence pairs, in any order.
    ///   - time: seconds on a steady clock (not the wall clock), for the cooldowns.
    ///   - date: the wall clock time, only used to stamp the result.
    /// - Returns: the one detection to act on, or nil for nothing.
    mutating func consider(_ scores: [LabelScore], at time: TimeInterval, date: Date = Date()) -> Detection? {
        var best: (rule: ListenRule, score: LabelScore)?
        for score in scores {
            guard score.confidence.isFinite,
                  let rule = ListeningRules.rule(forLabel: score.label, in: rules),
                  score.confidence >= rule.minConfidence,
                  !isCoolingDown(rule, at: time)
            else { continue }
            if let current = best {
                let beats = rule.priority > current.rule.priority
                    || (rule.priority == current.rule.priority && score.confidence > current.score.confidence)
                if !beats { continue }
            }
            best = (rule, score)
        }
        guard let winner = best else { return nil }
        lastFired[winner.rule.patternId] = time
        return Detection(
            patternId: winner.rule.patternId,
            label: winner.score.label,
            confidence: min(1, winner.score.confidence),
            heardAt: date
        )
    }

    /// Forget every cooldown, for example when listening is switched on again.
    mutating func reset() {
        lastFired.removeAll()
    }

    private func isCoolingDown(_ rule: ListenRule, at time: TimeInterval) -> Bool {
        guard let last = lastFired[rule.patternId] else { return false }
        let elapsed = time - last
        // A clock that went backwards is not a reason to stay quiet.
        return elapsed >= 0 && elapsed < rule.cooldownSeconds
    }
}

/// Words for the "last heard" line.
enum LastHeard {
    static func line(for detection: Detection?, now: Date, isListening: Bool) -> String {
        guard let detection else {
            return isListening ? "Nothing heard yet." : "Not listening."
        }
        let name = PatternLibrary.pattern(id: detection.patternId)?.name ?? "Sound"
        let percent = Int((detection.confidence * 100).rounded())
        return "Last heard: \(name), \(ago(from: detection.heardAt, to: now)) (\(percent)% sure)"
    }

    static func ago(from then: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(then)))
        switch seconds {
        case 0..<5: return "just now"
        case 5..<60: return "\(seconds) seconds ago"
        case 60..<120: return "1 minute ago"
        case 120..<3600: return "\(seconds / 60) minutes ago"
        case 3600..<7200: return "1 hour ago"
        default: return "\(seconds / 3600) hours ago"
        }
    }
}

/// A plain run of system buzzes, used only when the app is not on screen.
///
/// Core Haptics patterns can play only while the app is in the foreground, so
/// when OpenHear is in the background the app falls back to the system vibration,
/// which is one fixed-length buzz. The sound is told apart by how many buzzes and
/// how fast. This is a design to test, not part of the wristband firmware.
struct BuzzPlan: Equatable {
    let count: Int
    /// Time from the start of one buzz to the start of the next.
    let spacingMs: Int

    static func plan(forPatternId id: Int) -> BuzzPlan? {
        switch id {
        case 1: return BuzzPlan(count: 1, spacingMs: 700)  // someone speaking: one buzz
        case 7: return BuzzPlan(count: 2, spacingMs: 700)  // knock
        case 2: return BuzzPlan(count: 3, spacingMs: 700)  // doorbell
        case 8: return BuzzPlan(count: 4, spacingMs: 700)  // baby crying
        case 9: return BuzzPlan(count: 5, spacingMs: 700)  // phone ringing
        case 3: return BuzzPlan(count: 6, spacingMs: 500)  // alarm: longest and fastest
        case 4: return BuzzPlan(count: 2, spacingMs: 900)  // dog barking: two slower buzzes
        case 5: return BuzzPlan(count: 1, spacingMs: 900)  // vehicle warning: one buzz, longer gap
        case 6: return BuzzPlan(count: 2, spacingMs: 1000) // music or TV: two slow buzzes
        default: return nil
        }
    }
}
