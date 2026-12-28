import CoreHaptics
import Foundation

/// Plays OpenHear patterns on the iPhone's Taptic Engine with Core Haptics.
///
/// One CHHapticPattern is built per sound from HapticPlan, and played with a
/// pattern player. If the engine stops or resets, it is restarted, and a
/// pattern that was cut off part way is played again from the start.
@MainActor
final class HapticPlayer: ObservableObject {
    /// False on devices without custom haptics (older iPhones, the Simulator).
    @Published private(set) var supportsHaptics: Bool
    /// A plain-English problem to show, or nil when all is well.
    @Published private(set) var problem: String?

    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    private struct Playing {
        let events: [PlannedHapticEvent]
        let fadesOut: Bool
        let endsAt: Date
    }
    private var current: Playing?
    private var staysAwake = false

    init() {
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        if supportsHaptics {
            do {
                try prepareEngine().start()
            } catch {
                problem = "The vibration engine did not start: \(error.localizedDescription)"
            }
        }
    }

    func play(_ pattern: SoundPattern, intensity: Int, tuning: HapticTuning) {
        play(
            HapticPlan.events(for: pattern, intensity: intensity, tuning: tuning),
            totalMs: pattern.totalMs, fadesOut: false
        )
    }

    /// Plays an Out mode cue at full strength.
    func play(_ cue: OutCue) {
        play(cue.plannedEvents, totalMs: cue.totalMs, fadesOut: cue.fadesOut)
    }

    /// Keeps the vibration engine warm, so a cue starts without delay. Uses more battery.
    func keepAwake(_ on: Bool) {
        staysAwake = on
        engine?.isAutoShutdownEnabled = !on
        if on, supportsHaptics { try? engine?.start() }
    }

    func stop() {
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
        current = nil
    }

    /// Call when the app comes back to the foreground.
    func appBecameActive() {
        guard supportsHaptics else { return }
        try? engine?.start()
    }

    // MARK: - Private

    private func play(_ events: [PlannedHapticEvent], totalMs: Int, fadesOut: Bool) {
        guard supportsHaptics else { return }
        let playing = Playing(
            events: events, fadesOut: fadesOut,
            endsAt: Date().addingTimeInterval(Double(totalMs) / 1000)
        )
        current = playing
        start(playing)
    }

    private func start(_ playing: Playing) {
        do {
            let engine = try prepareEngine()
            try engine.start()
            let events = playing.events.map { planned in
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: planned.intensity),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: planned.sharpness),
                    ],
                    relativeTime: planned.relativeTime,
                    duration: planned.duration
                )
            }
            var curves: [CHHapticParameterCurve] = []
            if playing.fadesOut, let end = playing.events.map({ $0.relativeTime + $0.duration }).max() {
                curves.append(CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: [
                        .init(relativeTime: 0, value: 1),
                        .init(relativeTime: end * 0.4, value: 0.8),
                        .init(relativeTime: end, value: 0.1),
                    ],
                    relativeTime: 0
                ))
            }
            let hapticPattern = try CHHapticPattern(events: events, parameterCurves: curves)
            try? player?.stop(atTime: CHHapticTimeImmediate)
            let newPlayer = try engine.makePlayer(with: hapticPattern)
            try newPlayer.start(atTime: CHHapticTimeImmediate)
            player = newPlayer
            problem = nil
        } catch {
            problem = "The vibration could not play: \(error.localizedDescription)"
        }
    }

    private func prepareEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let newEngine = try CHHapticEngine()
        newEngine.playsHapticsOnly = true
        newEngine.isAutoShutdownEnabled = !staysAwake
        // Core Haptics calls these on its own queue, so hop to the main actor.
        newEngine.stoppedHandler = { @Sendable [weak self] reason in
            guard let self else { return }
            Task { @MainActor in self.engineStopped(reason) }
        }
        newEngine.resetHandler = { @Sendable [weak self] in
            guard let self else { return }
            Task { @MainActor in self.engineReset() }
        }
        engine = newEngine
        return newEngine
    }

    private func engineStopped(_ reason: CHHapticEngine.StoppedReason) {
        player = nil
        switch reason {
        case .idleTimeout, .applicationSuspended:
            // Normal. The engine is started again on the next play or when
            // the app comes back to the foreground.
            return
        default:
            resumeOrRestart()
        }
    }

    private func engineReset() {
        // After a reset every player is invalid. Restart and carry on.
        player = nil
        resumeOrRestart()
    }

    private func resumeOrRestart() {
        if let current, Date() < current.endsAt {
            start(current)
        } else {
            do {
                try engine?.start()
            } catch {
                problem = "The vibration engine stopped and did not restart: \(error.localizedDescription)"
            }
        }
    }
}
