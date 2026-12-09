import AVFoundation
import Foundation
import SoundAnalysis

/// The microphone to classifier chain. Not tied to the main actor, because the
/// audio tap runs on a real-time audio thread.
///
/// AVAudioEngine input tap -> SNAudioStreamAnalyzer -> SNClassifySoundRequest
/// (Apple's built-in classifier, version1). Everything runs on the device. The
/// audio buffers are handed to the analyzer and dropped. Nothing is recorded,
/// written to disk or sent anywhere.
final class ListeningPipeline: @unchecked Sendable {
    enum PipelineError: LocalizedError {
        case noMicrophone

        var errorDescription: String? {
            switch self {
            case .noMicrophone:
                return "No microphone input is available right now."
            }
        }
    }

    /// Called on a background queue with the labels and confidences of one window.
    private let onScores: @Sendable ([LabelScore]) -> Void
    private let analysisQueue = DispatchQueue(label: "uk.co.theburgessprinciple.openhear.haptics.analysis")
    private var engine: AVAudioEngine?
    private var analyzer: SNAudioStreamAnalyzer?
    // The analyzer may not keep its observer alive, so the pipeline does.
    private var observer: ResultsObserver?

    init(onScores: @escaping @Sendable ([LabelScore]) -> Void) {
        self.onScores = onScores
    }

    /// The engine behind the tap, so the caller can watch for configuration changes.
    var currentEngine: AVAudioEngine? { engine }

    /// Starts the microphone and the classifier. Throws if either cannot start.
    func start() throws {
        stop()

        let session = AVAudioSession.sharedInstance()
        // Play and record, mixing with other audio so music and calls are not cut off.
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers])
        // Without this, iOS mutes vibrations while the microphone is in use.
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw PipelineError.noMicrophone
        }

        let analyzer = SNAudioStreamAnalyzer(format: format)
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        let observer = ResultsObserver(onScores: onScores)
        try analyzer.add(request, withObserver: observer)

        let queue = analysisQueue
        input.installTap(onBus: 0, bufferSize: 8192, format: format) { buffer, when in
            queue.async {
                analyzer.analyze(buffer, atAudioFramePosition: when.sampleTime)
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
        self.analyzer = analyzer
        self.observer = observer
    }

    func stop() {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        // Drain anything queued, then drop the analyzer.
        let analyzer = self.analyzer
        let observer = self.observer
        self.analyzer = nil
        self.observer = nil
        analysisQueue.async {
            analyzer?.removeAllRequests()
            _ = observer
        }
    }

    /// The labels Apple's classifier can give. Used to check the app's own labels.
    static func knownLabels() -> [String] {
        (try? SNClassifySoundRequest(classifierIdentifier: .version1))?.knownClassifications ?? []
    }
}

/// Turns SoundAnalysis results into plain label and confidence pairs.
final class ResultsObserver: NSObject, SNResultsObserving {
    private let onScores: @Sendable ([LabelScore]) -> Void

    init(onScores: @escaping @Sendable ([LabelScore]) -> Void) {
        self.onScores = onScores
        super.init()
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        // Only the labels the app uses are passed on. The rest are dropped here.
        let wanted = Set(ListeningRules.allLabels)
        let scores = result.classifications
            .filter { wanted.contains($0.identifier) }
            .map { LabelScore(label: $0.identifier, confidence: $0.confidence) }
        onScores(scores)
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        // A failed window is skipped. The next one is tried as normal.
    }

    func requestDidComplete(_ request: SNRequest) {}
}
