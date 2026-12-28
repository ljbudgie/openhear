// Measures Apple's built-in sound classifier on ESC-50 with this app's own
// label table. Mac only. No audio is stored in this repository.
//
//   swiftc -O ../../OpenHearHaptics/Model/*.swift main.swift -o bench
//   ./bench /path/to/ESC-50 > report.md
//
// Recorded clips only: no wearers, no pockets, no streets. Not reviewed.

import AVFoundation
import Foundation
import SoundAnalysis

final class Collector: NSObject, SNResultsObserving {
    var best: [Int: Double] = [:]
    let wanted = Set(ListeningRules.allLabels)
    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        for item in result.classifications where wanted.contains(item.identifier) {
            guard let rule = ListeningRules.rule(forLabel: item.identifier) else { continue }
            best[rule.patternId] = max(best[rule.patternId] ?? 0, item.confidence)
        }
    }
}

let targets = ["siren": 3, "car_horn": 5, "crying_baby": 8, "door_wood_knock": 7, "dog": 4]
// An alarm clock is neither a right answer nor a false alert for this table.
let skipped: Set<String> = ["clock_alarm"]
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let rows = try String(contentsOf: root.appendingPathComponent("meta/esc50.csv"), encoding: .utf8)
    .split(whereSeparator: \.isNewline).dropFirst()
    .map { $0.split(separator: ",").map(String.init) }
    .filter { !skipped.contains($0[3]) }

func percent(_ part: Int, _ whole: Int) -> String {
    whole == 0 ? "-" : "\(part)/\(whole) (\(Int((100 * Double(part) / Double(whole)).rounded()))%)"
}

let info = ProcessInfo.processInfo.operatingSystemVersionString
print("# Apple classifier on ESC-50\n\nmacOS \(info). Clips: \(rows.count). A clip counts if the sound reached the threshold in any window.\n")
for seconds in [0.0, 1.0, 1.5] {
    var results: [(category: String, best: [Int: Double])] = []
    var failed = 0
    var windowUsed = 0.0
    for row in rows {
        do {
            let analyzer = try SNAudioFileAnalyzer(url: root.appendingPathComponent("audio/\(row[0])"))
            let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
            if seconds > 0 { request.windowDuration = CMTime(seconds: seconds, preferredTimescale: 48_000) }
            request.overlapFactor = 0.5
            windowUsed = request.windowDuration.seconds
            let collector = Collector()
            try analyzer.add(request, withObserver: collector)
            analyzer.analyze()
            results.append((row[3], collector.best))
        } catch { failed += 1 }
    }
    print("## Window \(String(format: "%.2f", windowUsed)) s\(seconds == 0 ? " (Apple's default)" : ""), failed clips: \(failed)\n")
    print("| Threshold | Siren | Car horn | Baby | Knock | Dog | False alerts, all nine | False, Outside set | False, Home set |")
    print("|---|---|---|---|---|---|---|---|---|")
    for threshold in [0.3, 0.4, 0.5, 0.6, 0.7, 0.8] {
        var cells = ["\(threshold)"]
        for category in ["siren", "car_horn", "crying_baby", "door_wood_knock", "dog"] {
            let clips = results.filter { $0.category == category }
            cells.append(percent(clips.filter { ($0.best[targets[category]!] ?? 0) >= threshold }.count, clips.count))
        }
        let others = results.filter { targets[$0.category] == nil }
        for set in [Set(1...9), OutCues.outside, OutCues.home] {
            cells.append(percent(others.filter { clip in
                clip.best.contains { set.contains($0.key) && $0.value >= threshold }
            }.count, others.count))
        }
        print("| " + cells.joined(separator: " | ") + " |")
    }
    // The thresholds Out mode really uses.
    var cells = ["**Out mode**"]
    let bar = Dictionary(uniqueKeysWithValues: OutRules.all.map { ($0.patternId, $0.minConfidence) })
    for category in ["siren", "car_horn", "crying_baby", "door_wood_knock", "dog"] {
        let id = targets[category]!
        let clips = results.filter { $0.category == category }
        cells.append(percent(clips.filter { ($0.best[id] ?? 0) >= bar[id]! }.count, clips.count))
    }
    let others = results.filter { targets[$0.category] == nil }
    for set in [Set(1...9), OutCues.outside, OutCues.home] {
        cells.append(percent(others.filter { clip in
            clip.best.contains { set.contains($0.key) && $0.value >= bar[$0.key]! }
        }.count, others.count))
    }
    print("| " + cells.joined(separator: " | ") + " |")
    print("\nFalse alerts at 0.6, by vibration:\n")
    for cue in OutCues.sounds {
        let wrong = others.filter { ($0.best[cue.id] ?? 0) >= 0.6 }
        let from = Dictionary(grouping: wrong, by: \.category).mapValues(\.count).sorted { $0.value > $1.value }.prefix(4)
        print("- \(cue.name): \(wrong.count)  " + from.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
    }
    print("")
}
