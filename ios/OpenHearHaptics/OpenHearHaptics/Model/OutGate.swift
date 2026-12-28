import Foundation

// Out mode's decisions. Pure Foundation: no microphone, no clock of its own.

/// How sure the classifier must be in Out mode, sound by sound.
///
/// Set from the bench in Scripts/bench on ESC-50 clips, with a 1.5 second window.
/// Horns are hard to catch, so they need less certainty. Dogs, knocks and babies
/// are still caught at a higher bar, which removes false alerts. ESC-50 has no
/// speech, doorbell or phone clips, so voice is a judgement and the others keep 0.6.
enum OutRules {
    /// Half Apple's default window, so a cue comes sooner.
    static let windowSeconds = 1.5
    static let thresholds: [Int: Double] = [3: 0.6, 5: 0.5, 8: 0.8, 7: 0.8, 4: 0.8, 1: 0.7, 6: 0.8]

    static let all: [ListenRule] = ListeningRules.all.map { rule in
        ListenRule(
            patternId: rule.patternId, labels: rule.labels,
            minConfidence: thresholds[rule.patternId] ?? rule.minConfidence,
            cooldownSeconds: rule.cooldownSeconds,
            // Outdoors a horn comes straight after an alarm.
            priority: rule.patternId == 5 ? 90 : rule.priority
        )
    }
}

/// Turns classifier answers into cues for someone who can hear nothing.
///
/// Different from SoundGate in three ways:
/// 1. A sound that carries on (a street full of talking) buzzes once when it
///    starts, then stays quiet until it has been gone for a while. Alarms, horns
///    and a crying baby are the exception: they keep repeating.
/// 2. A new cue waits for the one playing to finish, unless it is more urgent.
///    Two cues on top of each other cannot be read.
/// 3. The phone's own buzz can reach the microphone and look like knocking, so
///    "knock" is ignored just after a buzz.
struct OutGate {
    /// Seconds between repeats, for sounds that must not be missed.
    static let repeatEvery: [Int: TimeInterval] = [3: 3, 5: 3, 8: 8]
    /// Other sounds buzz again only after this many seconds without them.
    static let quietNeeded: TimeInterval = 15
    /// How long after a buzz "knock" is ignored. Covers one classifier window.
    static let selfNoiseSeconds: TimeInterval = 1.8
    /// A sound counts as still going at this share of its threshold.
    static let stillGoingShare = 0.5

    var enabled: Set<Int>
    private let rules: [ListenRule]
    private var lastFired: [Int: TimeInterval] = [:]
    private var lastPresent: [Int: TimeInterval] = [:]
    private var playingUntil: TimeInterval = -.infinity
    private var playingPriority = 0

    init(enabled: Set<Int>, rules: [ListenRule] = OutRules.all) {
        self.enabled = enabled
        self.rules = rules
    }

    mutating func consider(_ scores: [LabelScore], at time: TimeInterval, date: Date = Date()) -> Detection? {
        var candidates: [(rule: ListenRule, score: LabelScore)] = []
        for rule in rules where enabled.contains(rule.patternId) {
            guard let best = scores
                .filter({ rule.labels.contains($0.label) && $0.confidence.isFinite })
                .max(by: { $0.confidence < $1.confidence })
            else { continue }
            let isHit = best.confidence >= rule.minConfidence
            let ready = isHit && isReady(rule.patternId, at: time)
            if ready {
                candidates.append((rule, best))
            } else if best.confidence >= rule.minConfidence * Self.stillGoingShare, lastFired[rule.patternId] != nil {
                lastPresent[rule.patternId] = time
            }
        }
        guard let winner = candidates.max(by: { $0.rule.priority < $1.rule.priority }) else { return nil }
        let id = winner.rule.patternId
        // Not marked as fired, so it is tried again on the next answer.
        if time < playingUntil && winner.rule.priority <= playingPriority { return nil }
        if id == 7 && time < playingUntil + Self.selfNoiseSeconds { return nil }

        lastFired[id] = time
        lastPresent[id] = time
        let length = Double(OutCues.cue(id: id)?.totalMs ?? 0) / 1000
        notePlaying(until: time + length, priority: winner.rule.priority)
        return Detection(
            patternId: id, label: winner.score.label,
            confidence: min(1, winner.score.confidence), heardAt: date
        )
    }

    /// Tell the gate about a buzz it did not choose itself.
    mutating func notePlaying(until end: TimeInterval, priority: Int = 0) {
        playingUntil = end
        playingPriority = priority
    }

    func isPlaying(at time: TimeInterval) -> Bool { time < playingUntil }

    private func isReady(_ id: Int, at time: TimeInterval) -> Bool {
        guard let fired = lastFired[id] else { return true }
        // A clock that went backwards is not a reason to stay quiet.
        if time < fired { return true }
        if let every = Self.repeatEvery[id] { return time - fired >= every }
        return time - (lastPresent[id] ?? fired) >= Self.quietNeeded
    }
}

/// Spots a sudden loud sound from the microphone level alone, in about a tenth
/// of a second. It does not know what the sound was.
struct SuddenSoundDetector {
    /// Louder than the recent background by this much.
    static let jumpDb = 20.0
    /// And at least this loud, so a dropped pen in a silent room does not count.
    static let floorDb = -38.0
    static let restSeconds: TimeInterval = 5

    private var background: Double?
    private var restUntil: TimeInterval = -.infinity
    private var samples = 0

    /// - Parameter ignore: true while the phone itself is buzzing.
    mutating func consider(levelDb: Double, at time: TimeInterval, ignore: Bool = false) -> Bool {
        guard levelDb.isFinite, !ignore else { return false }
        guard let current = background else {
            background = levelDb
            return false
        }
        samples += 1
        // Follows a quieter place quickly and a louder one slowly.
        background = current + (levelDb - current) * (levelDb < current ? 0.2 : 0.02)
        guard samples > 10, time >= restUntil,
              levelDb >= Self.floorDb, levelDb - current >= Self.jumpDb
        else { return false }
        restUntil = time + Self.restSeconds
        return true
    }
}

/// Knows whether OpenHear can still hear.
///
/// With no hearing aids, a dead microphone feels exactly like a quiet street. So
/// the app has to notice for you, and tell you by touch.
struct ListeningHealth {
    enum Problem: Equatable {
        case noSound        // the microphone stopped sending anything
        case flatSignal     // it sends pure silence, so it is muted or blocked
        case noAnswers      // the classifier stopped answering

        var words: String {
            switch self {
            case .noSound: return "The microphone has stopped."
            case .flatSignal: return "The microphone is sending silence. Another app or a call may have it."
            case .noAnswers: return "Sound is coming in but is not being checked."
            }
        }
    }

    static let noSoundAfter: TimeInterval = 3
    static let flatAfter: TimeInterval = 6
    static let noAnswersAfter: TimeInterval = 8
    /// A working microphone is never this quiet, even in a silent room.
    static let flatDb = -100.0

    private var lastBuffer: TimeInterval
    private var lastRealSound: TimeInterval
    private var lastAnswer: TimeInterval
    /// Set after a restart. The old problem stands until real sound and an answer arrive.
    private var unproven: (problem: Problem, since: TimeInterval)?

    init(startedAt time: TimeInterval) {
        lastBuffer = time
        lastRealSound = time
        lastAnswer = time
    }

    mutating func heardLevel(_ db: Double, at time: TimeInterval) {
        lastBuffer = time
        if db.isFinite && db > Self.flatDb { lastRealSound = time }
    }

    mutating func gotAnswer(at time: TimeInterval) { lastAnswer = time }

    /// The microphone was started again. That is not proof that it works.
    mutating func restarted(at time: TimeInterval, after problem: Problem) {
        lastBuffer = time
        lastRealSound = time
        lastAnswer = time
        unproven = (problem, time)
    }

    func problem(at time: TimeInterval) -> Problem? {
        if let unproven, lastRealSound <= unproven.since || lastAnswer <= unproven.since {
            return unproven.problem
        }
        if time - lastBuffer >= Self.noSoundAfter { return .noSound }
        if time - lastRealSound >= Self.flatAfter { return .flatSignal }
        if time - lastAnswer >= Self.noAnswersAfter { return .noAnswers }
        return nil
    }
}

/// Plain system buzzes for when another app is in front or the phone is locked.
/// iOS allows only one fixed buzz there, so Out mode sorts sounds into three
/// groups you can count. It does not pretend nine cues survive.
enum OutBackground {
    static let statusCount = 2

    static func plan(forPatternId id: Int) -> BuzzPlan {
        switch id {
        case 3, 5, 8: return BuzzPlan(count: 5, spacingMs: 900)   // urgent
        case 2, 7, 9: return BuzzPlan(count: 3, spacingMs: 900)   // someone wants you
        default: return BuzzPlan(count: 1, spacingMs: 900)        // something is there
        }
    }
}
