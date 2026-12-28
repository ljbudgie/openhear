import Foundation
import UIKit

/// Out mode: no hearing aids, just the phone. Listens, decides, vibrates, and
/// checks on itself.
@MainActor
final class OutSession: ObservableObject {
    /// The latest thing felt, for the big word on screen.
    struct Moment: Equatable {
        let cue: OutCue
        let date: Date
        let confidence: Double?
        /// The log entry, so it can be marked right or wrong.
        let logId: UUID?
    }

    @Published private(set) var isRunning = false
    @Published private(set) var problem: String?
    @Published private(set) var latest: Moment?
    /// Microphone loudness, 0 (quiet) to 1 (loud), for the check before you go.
    @Published private(set) var level = 0.0
    /// True once a clear jump in loudness was seen during the check.
    @Published private(set) var micHeardYou = false
    @Published private(set) var log: FieldLog { didSet { save(log, Keys.log) } }

    @Published var enabled: Set<Int> {
        didSet { save(enabled, Keys.enabled); gate.enabled = enabled }
    }
    /// Off by default: cloth rubbing on the microphone in a pocket sounds loud.
    @Published var feelSudden: Bool { didSet { defaults.set(feelSudden, forKey: Keys.sudden) } }
    /// Two tiny ticks after this many quiet minutes. 0 is never.
    @Published var tickMinutes: Int { didSet { defaults.set(tickMinutes, forKey: Keys.tick) } }
    @Published private(set) var practice: PracticeStats { didSet { save(practice, Keys.practice) } }

    /// Passes the sound class id to the wristband, if one is in use.
    var sendToWristband: ((Int) -> Void)?

    private let listener: SoundListener
    private let haptics: HapticPlayer
    private let buzzer: BackgroundBuzzer
    private let defaults: UserDefaults

    private var gate: OutGate
    private var sudden = SuddenSoundDetector()
    private var health = ListeningHealth(startedAt: 0)
    private var inForeground = true
    private var wasListeningBefore = false
    private var isChecking = false
    private var quietestInCheck = 0.0
    private var lastBuzz: TimeInterval = 0
    private var lastWarning: TimeInterval = -.infinity
    private var watch: Task<Void, Never>?

    private enum Keys {
        static let enabled = "out.enabled", sudden = "out.sudden", tick = "out.tickMinutes"
        static let log = "out.log", practice = "out.practice"
    }

    /// A stopped microphone is announced again this often until it is fixed.
    static let warnEvery: TimeInterval = 10

    init(listener: SoundListener, haptics: HapticPlayer, buzzer: BackgroundBuzzer, defaults: UserDefaults) {
        self.listener = listener
        self.haptics = haptics
        self.buzzer = buzzer
        self.defaults = defaults
        let enabled: Set<Int> = Self.load(Keys.enabled, defaults) ?? OutCues.outside
        self.enabled = enabled
        gate = OutGate(enabled: enabled)
        feelSudden = defaults.bool(forKey: Keys.sudden)
        tickMinutes = defaults.object(forKey: Keys.tick) == nil ? 5 : defaults.integer(forKey: Keys.tick)
        log = Self.load(Keys.log, defaults) ?? FieldLog()
        practice = Self.load(Keys.practice, defaults) ?? PracticeStats()
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: Start and stop

    /// Turns the microphone on for the check. No alerts yet.
    func beginCheck() {
        guard !isRunning, !isChecking else { return }
        wasListeningBefore = listener.wanted
        isChecking = true
        micHeardYou = false
        quietestInCheck = 0
        health = ListeningHealth(startedAt: now)
        listener.onScores = { [weak self] scores, time, date in self?.heard(scores, at: time, date: date) }
        listener.onLevel = { [weak self] db, time in self?.measured(db, at: time) }
        listener.setWindow(seconds: OutRules.windowSeconds)
        listener.start()
        haptics.keepAwake(true)
        // The screen must stay on: locked, iOS allows only plain buzzes.
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func go() {
        guard isChecking else { return }
        isChecking = false
        isRunning = true
        latest = nil
        problem = nil
        gate = OutGate(enabled: enabled)
        sudden = SuddenSoundDetector()
        health = ListeningHealth(startedAt: now)
        lastWarning = -.infinity
        lastBuzz = now
        buzz(OutCues.stillHere)
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                self.lookAfterItself()
            }
        }
    }

    func stop() {
        guard isRunning || isChecking else { return }
        watch?.cancel()
        watch = nil
        isRunning = false
        isChecking = false
        problem = nil
        listener.onScores = nil
        listener.onLevel = nil
        haptics.stop()
        haptics.keepAwake(false)
        UIApplication.shared.isIdleTimerDisabled = false
        listener.setWindow(seconds: nil)
        if wasListeningBefore { listener.restart() } else { listener.stop() }
    }

    /// Lock button, a call, or another app. Said by touch, because the cues change.
    func foregroundChanged(_ active: Bool) {
        inForeground = active
        guard isRunning else { return }
        if active {
            haptics.keepAwake(true)
            buzz(OutCues.stillHere)
        } else {
            buzzer.buzz(BuzzPlan(count: OutBackground.statusCount, spacingMs: 900))
            lastBuzz = now
        }
    }

    // MARK: What the microphone brings

    private func measured(_ db: Double, at time: TimeInterval) {
        health.heardLevel(db, at: time)
        level = db.isFinite ? min(1, max(0, (db + 70) / 60)) : 0
        if isChecking, db.isFinite {
            quietestInCheck = min(quietestInCheck, db)
            if !micHeardYou, db - quietestInCheck > 20, db > -40, !gate.isPlaying(at: time) {
                micHeardYou = true
                buzz(OutCues.stillHere)
            }
        }
        guard isRunning else { return }
        let hit = sudden.consider(levelDb: db, at: time, ignore: gate.isPlaying(at: time - 0.4))
        if hit && feelSudden { announce(OutCues.sudden, confidence: nil, date: Date()) }
    }

    private func heard(_ scores: [LabelScore], at time: TimeInterval, date: Date) {
        health.gotAnswer(at: time)
        guard isRunning, let detection = gate.consider(scores, at: time, date: date),
              let cue = OutCues.cue(id: detection.patternId)
        else { return }
        announce(cue, confidence: detection.confidence, date: date)
        sendToWristband?(cue.id)
    }

    private func announce(_ cue: OutCue, confidence: Double?, date: Date) {
        let entry = log.add(.felt, sound: cue.name, confidence: confidence, date: date)
        latest = Moment(cue: cue, date: date, confidence: confidence, logId: entry)
        if inForeground {
            haptics.play(cue)
        } else {
            buzzer.buzz(OutBackground.plan(forPatternId: cue.id))
        }
        lastBuzz = now
        if cue.id >= 100 { gate.notePlaying(until: now + Double(cue.totalMs) / 1000) }
    }

    private func buzz(_ cue: OutCue) {
        if inForeground { haptics.play(cue) }
        lastBuzz = now
        gate.notePlaying(until: now + Double(cue.totalMs) / 1000)
    }

    // MARK: Looking after itself

    private func lookAfterItself() {
        let time = now
        let found: String?
        switch listener.state {
        case .listening: found = health.problem(at: time)?.words
        case .paused: found = "A call or another app has the microphone."
        case .needsPermission: found = "The microphone is not allowed. Turn it on in Settings."
        case .failed(let message): found = message
        case .off: found = "The microphone is off."
        case .starting: found = nil
        }
        guard let found else {
            if problem != nil {
                problem = nil
                buzz(OutCues.stillHere)
            } else if tickMinutes > 0, time - lastBuzz >= Double(tickMinutes) * 60, inForeground {
                buzz(OutCues.stillHere)
            }
            return
        }
        if problem == nil { log.add(.problem, sound: found) }
        problem = found
        guard time - lastWarning >= Self.warnEvery else { return }
        lastWarning = time
        if inForeground {
            buzz(OutCues.stopped)
        } else {
            buzzer.buzz(BuzzPlan(count: OutBackground.statusCount, spacingMs: 900))
        }
        if listener.state != .needsPermission {
            let cause = health.problem(at: time) ?? .noSound
            listener.restart()
            health.restarted(at: time, after: cause)
        }
    }

    // MARK: Trying cues, practice and the log

    func tryCue(_ cue: OutCue) { buzz(cue) }

    func use(preset: Set<Int>) { enabled = preset }

    func judgeLatest(_ verdict: FieldLog.Verdict) {
        guard let id = latest?.logId else { return }
        log.judge(id, verdict)
    }

    func verdictForLatest() -> FieldLog.Verdict? {
        guard let id = latest?.logId else { return nil }
        return log.entries.first { $0.id == id }?.verdict
    }

    func missedSomething(_ what: String) { log.add(.missed, sound: what) }
    func clearLog() { log.clear() }

    @discardableResult
    func answer(actual: Int, guess: Int) -> Bool { practice.recordAnswer(actual: actual, guess: guess) }
    func resetPractice() { practice.reset() }

    #if DEBUG
    /// Fills the live screen for screenshots in the Simulator, which cannot feel or hear.
    func showExample() {
        isRunning = true
        let id = log.add(.felt, sound: OutCues.vehicle.name, confidence: 0.84)
        latest = Moment(cue: OutCues.vehicle, date: Date().addingTimeInterval(-7), confidence: 0.84, logId: id)
    }
    #endif

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
