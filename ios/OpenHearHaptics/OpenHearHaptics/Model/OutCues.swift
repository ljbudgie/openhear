import Foundation

// The vibrations used by Out mode, when the phone is the only thing telling you
// about sound.
//
// These are NOT the wristband patterns. The wristband patterns were made for two
// motors on a wrist. On an iPhone, which has one motor, their left and right
// parts blur together: "doorbell" and "knock" become almost the same rhythm, and
// "dog" is a single 150 ms pulse that is easy to miss through a pocket.
//
// Out mode uses rhythm only, because that is what people tell apart best
// (Brown, Brewster and Purchase 2005: 93% recognition for rhythm). Every cue is
// at full phone strength. OutCuesTests checks that no two are too alike.
//
// If a wristband is connected it still gets its own three-byte packet.

struct CuePulse: Hashable {
    let startMs: Int
    let durationMs: Int
    var intensity: Float = 1
    var sharpness: Float = 0.6
}

struct OutCue: Identifiable, Hashable {
    /// 1 to 9 are the OpenHear sound classes. 100 and up are Out mode's own.
    let id: Int
    let name: String
    /// One or two words, shown very large.
    let bigWord: String
    /// How it feels, in words.
    let feel: String
    let pulses: [CuePulse]
    /// True when the strength falls away to almost nothing over the cue.
    var fadesOut = false

    var totalMs: Int { pulses.map { $0.startMs + $0.durationMs }.max() ?? 0 }

    /// The cue as events for HapticPlayer.
    var plannedEvents: [PlannedHapticEvent] {
        pulses.map {
            PlannedHapticEvent(
                relativeTime: Double($0.startMs) / 1000,
                duration: Double($0.durationMs) / 1000,
                intensity: $0.intensity,
                sharpness: $0.sharpness,
                motors: .both
            )
        }
    }
}

enum OutCues {
    /// Built from (start, length) pairs in milliseconds.
    private static func beats(_ pairs: [(Int, Int)], sharpness: Float = 0.6) -> [CuePulse] {
        pairs.map { CuePulse(startMs: $0.0, durationMs: $0.1, sharpness: sharpness) }
    }

    static let alarm = OutCue(
        id: 3, name: "Alarm or siren", bigWord: "ALARM",
        feel: "Fast hammering that does not let up. Eight beats, and it keeps coming back.",
        pulses: beats((0..<8).map { ($0 * 200, 120) }, sharpness: 0.9)
    )
    static let vehicle = OutCue(
        id: 5, name: "Horn or reversing beep", bigWord: "HORN",
        feel: "One long solid press, like a held car horn.",
        pulses: beats([(0, 1000)], sharpness: 0.3)
    )
    static let voice = OutCue(
        id: 1, name: "Someone speaking", bigWord: "VOICE",
        feel: "Two even, medium pulses. Hel-lo.",
        pulses: beats([(0, 280), (560, 280)], sharpness: 0.4)
    )
    static let doorbell = OutCue(
        id: 2, name: "Doorbell", bigWord: "DOORBELL",
        feel: "One short, one long. Ding, dooong.",
        pulses: beats([(0, 100), (450, 450)])
    )
    static let knock = OutCue(
        id: 7, name: "Knock", bigWord: "KNOCK",
        feel: "Three quick raps, like knuckles on a door.",
        pulses: beats([(0, 70), (200, 70), (400, 70)], sharpness: 1)
    )
    static let dog = OutCue(
        id: 4, name: "Dog barking", bigWord: "DOG",
        feel: "Three short barks with a wide gap. Woof. Woof. Woof.",
        pulses: beats([(0, 100), (600, 100), (1200, 100)], sharpness: 0.8)
    )
    static let baby = OutCue(
        id: 8, name: "Baby crying", bigWord: "BABY",
        feel: "Three long, slow wails.",
        pulses: beats([(0, 450), (800, 450), (1600, 450)], sharpness: 0.3)
    )
    static let phone = OutCue(
        id: 9, name: "Phone ringing", bigWord: "PHONE",
        feel: "A rattle, a gap, and a rattle. Ring-ring.",
        pulses: beats(
            (0..<4).map { ($0 * 100, 50) } + (0..<4).map { (900 + $0 * 100, 50) },
            sharpness: 1
        )
    )
    static let music = OutCue(
        id: 6, name: "Music", bigWord: "MUSIC",
        feel: "A slow waltz. One long, two short.",
        pulses: beats([(0, 350), (700, 100), (1050, 100)], sharpness: 0.2)
    )

    /// Something suddenly loud, before anything has worked out what it was.
    static let sudden = OutCue(
        id: 100, name: "Sudden loud sound", bigWord: "LOUD",
        feel: "One sharp thump. Look around.",
        pulses: beats([(0, 90)], sharpness: 1)
    )
    /// OpenHear can no longer hear for you.
    static let stopped = OutCue(
        id: 101, name: "Listening has stopped", bigWord: "NOT LISTENING",
        feel: "One very long buzz that dies away. It repeats until listening is back.",
        pulses: beats([(0, 2500)], sharpness: 0.1),
        fadesOut: true
    )
    /// The small "still here" tick.
    static let stillHere = OutCue(
        id: 102, name: "Still listening", bigWord: "LISTENING",
        feel: "Two tiny ticks. All is well.",
        pulses: [
            CuePulse(startMs: 0, durationMs: 30, intensity: 0.6, sharpness: 1),
            CuePulse(startMs: 120, durationMs: 30, intensity: 0.6, sharpness: 1),
        ]
    )

    /// The sounds you can choose, most urgent first.
    static let sounds: [OutCue] = [alarm, vehicle, baby, doorbell, knock, voice, dog, phone, music]
    static let messages: [OutCue] = [sudden, stopped, stillHere]

    static func cue(id: Int) -> OutCue? { (sounds + messages).first { $0.id == id } }

    /// Few cues are easier to learn than many, so each preset is short.
    static let outside: Set<Int> = [3, 5, 1, 4]
    static let home: Set<Int> = [3, 2, 7, 8, 9]
}

/// Measures how alike two rhythms feel. 0 is the same, 1 is nothing in common.
///
/// Both are turned into on/off curves in 10 ms steps, blurred over about 90 ms
/// (skin blurs quick pulses together), slid up to 100 ms either way to find the
/// best match, and compared. It is a design check, not a model of touch. Only a
/// person feeling them in a pocket can say whether they work.
enum RhythmDistance {
    static func between(_ first: [CuePulse], _ second: [CuePulse]) -> Double {
        let base = curve(first, shiftMs: 100)
        return stride(from: 0, through: 200, by: 10).map { shift in
            let other = curve(second, shiftMs: shift)
            let difference = zip(base, other).reduce(0) { $0 + abs($1.0 - $1.1) }
            let total = base.reduce(0, +) + other.reduce(0, +)
            return total > 0 ? difference / total : 0
        }.min() ?? 0
    }

    private static func curve(_ pulses: [CuePulse], shiftMs: Int) -> [Double] {
        let count = 320
        var on = [Double](repeating: 0, count: count)
        for pulse in pulses {
            let start = (pulse.startMs + shiftMs) / 10
            let end = min(count, start + pulse.durationMs / 10)
            if start < end { for index in start..<end { on[index] = 1 } }
        }
        return (0..<count).map { index in
            let window = on[max(0, index - 4)..<min(count, index + 5)]
            return window.reduce(0, +) / 9
        }
    }
}
