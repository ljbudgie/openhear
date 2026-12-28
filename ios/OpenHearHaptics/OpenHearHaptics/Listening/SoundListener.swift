import AVFoundation
import AudioToolbox
import Foundation

/// Always-on listening: the on/off switch, the permission, restarts after a phone
/// call or a change of headphones, and the live "last heard" state.
@MainActor
final class SoundListener: ObservableObject {
    enum State: Equatable {
        case off
        case starting
        case listening
        /// Another app or a call has the microphone. Listening resumes by itself.
        case paused
        case needsPermission
        case failed(String)
    }

    @Published private(set) var state: State = .off
    /// What the person asked for. Kept between launches.
    @Published private(set) var wanted: Bool
    @Published private(set) var lastHeard: Detection?
    /// The last few sounds heard, newest first.
    @Published private(set) var recent: [Detection] = []

    /// Called on the main actor for each sound that passes the threshold and cooldown.
    var onDetection: ((Detection) -> Void)?
    /// Out mode takes the raw answers and levels and makes its own decisions.
    /// While `onScores` is set, `onDetection` is not called.
    var onScores: (([LabelScore], TimeInterval, Date) -> Void)?
    var onLevel: ((Double, TimeInterval) -> Void)?

    private let defaults: UserDefaults
    private static let wantedKey = "listeningWanted"
    private static let maxRecent = 5

    private var gate = SoundGate()
    private var pipeline: ListeningPipeline?
    private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        wanted = defaults.bool(forKey: Self.wantedKey)
        pipeline = ListeningPipeline(onScores: { [weak self] scores in
            // Arrives on the analysis queue. The steady clock is read here, so
            // cooldowns are not affected by hopping to the main actor.
            let uptime = ProcessInfo.processInfo.systemUptime
            let date = Date()
            Task { @MainActor [weak self] in
                self?.handle(scores, uptime: uptime, date: date)
            }
        }, onLevel: { [weak self] level in
            let uptime = ProcessInfo.processInfo.systemUptime
            Task { @MainActor [weak self] in
                guard let self, self.state == .listening else { return }
                self.onLevel?(level, uptime)
            }
        })
    }

    var isListening: Bool { state == .listening }

    /// Call at launch. Starts listening again only if it was on last time.
    func resumeIfWanted() {
        if wanted { start() }
    }

    /// The on switch.
    func start() {
        setWanted(true)
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            begin()
        case .undetermined:
            state = .starting
            Task {
                let granted = await Self.requestMicrophonePermission()
                if granted {
                    begin()
                } else {
                    state = .needsPermission
                }
            }
        default:
            state = .needsPermission
        }
    }

    /// The off switch. Stops the microphone completely.
    func stop() {
        setWanted(false)
        tearDown()
        state = .off
    }

    /// Seconds of sound per answer, from the next start. nil is Apple's default.
    func setWindow(seconds: Double?) { pipeline?.windowSeconds = seconds }

    /// Starts the microphone again after a fault. Does nothing if listening is off.
    func restart() { restartIfWanted() }

    // MARK: - Private

    private func setWanted(_ value: Bool) {
        wanted = value
        defaults.set(value, forKey: Self.wantedKey)
    }

    private func begin() {
        guard wanted else { return }
        gate.reset()
        do {
            try pipeline?.start()
            watchForChanges()
            state = .listening
        } catch {
            tearDown()
            state = .failed("Listening could not start: \(error.localizedDescription)")
        }
    }

    private func tearDown() {
        removeObservers()
        pipeline?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func handle(_ scores: [LabelScore], uptime: TimeInterval, date: Date) {
        guard wanted, state == .listening else { return }
        if let onScores {
            onScores(scores, uptime, date)
            return
        }
        guard let detection = gate.consider(scores, at: uptime, date: date) else { return }
        lastHeard = detection
        recent = Array(([detection] + recent).prefix(Self.maxRecent))
        onDetection?(detection)
    }

    // MARK: Interruptions and changes

    private func watchForChanges() {
        removeObservers()
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            Task { @MainActor [weak self] in self?.interruption(type) }
        })
        observers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.restartIfWanted() }
        })
        if let engine = pipeline?.currentEngine {
            // Headphones plugged in or out, or the sample rate changed.
            observers.append(center.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.restartIfWanted() }
            })
        }
    }

    private func removeObservers() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }

    private func interruption(_ type: AVAudioSession.InterruptionType?) {
        guard wanted else { return }
        switch type {
        case .began:
            state = .paused
        case .ended:
            restartIfWanted()
        default:
            break
        }
    }

    private func restartIfWanted() {
        guard wanted else { return }
        begin()
        if case .failed = state {
            // The microphone is probably still in use (a call). Show it as paused;
            // the end of the interruption tries again.
            state = .paused
        }
    }

    nonisolated private static func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}

/// Plain system buzzes for when the app is not on screen. See BuzzPlan.
@MainActor
final class BackgroundBuzzer {
    private var task: Task<Void, Never>?

    func buzz(_ plan: BuzzPlan) {
        task?.cancel()
        task = Task {
            for index in 0..<plan.count {
                if Task.isCancelled { return }
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                if index < plan.count - 1 {
                    try? await Task.sleep(nanoseconds: UInt64(plan.spacingMs) * 1_000_000)
                }
            }
        }
    }
}
