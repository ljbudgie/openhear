import Foundation

/// What happened on a walk: sounds felt, whether they were right, and sounds
/// missed. Words and numbers only. No audio and no location.
struct FieldLog: Codable, Equatable {
    enum Kind: String, Codable { case felt, missed, problem }
    enum Verdict: String, Codable { case right, wrong }

    struct Entry: Codable, Equatable, Identifiable {
        let id: UUID
        let date: Date
        let kind: Kind
        let sound: String
        let confidence: Double?
        var verdict: Verdict?
    }

    static let capacity = 1000
    /// Newest first.
    private(set) var entries: [Entry] = []

    @discardableResult
    mutating func add(_ kind: Kind, sound: String, confidence: Double? = nil, date: Date = Date()) -> UUID {
        let entry = Entry(id: UUID(), date: date, kind: kind, sound: sound, confidence: confidence, verdict: nil)
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity { entries.removeLast(entries.count - Self.capacity) }
        return entry.id
    }

    mutating func judge(_ id: UUID, _ verdict: Verdict) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].verdict = verdict
    }

    mutating func clear() { entries.removeAll() }

    var rightCount: Int { entries.filter { $0.verdict == .right }.count }
    var wrongCount: Int { entries.filter { $0.verdict == .wrong }.count }
    var missedCount: Int { entries.filter { $0.kind == .missed }.count }

    /// Oldest first, for a spreadsheet.
    var csv: String {
        let formatter = ISO8601DateFormatter()
        let rows = entries.reversed().map { entry in
            [
                formatter.string(from: entry.date), entry.kind.rawValue,
                "\"" + entry.sound.replacingOccurrences(of: "\"", with: "\"\"") + "\"",
                entry.confidence.map { String(format: "%.2f", $0) } ?? "",
                entry.verdict?.rawValue ?? "",
            ].joined(separator: ",")
        }
        return (["time,what,sound,confidence,verdict"] + rows).joined(separator: "\n") + "\n"
    }
}
