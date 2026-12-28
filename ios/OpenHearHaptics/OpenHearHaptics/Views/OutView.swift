import SwiftUI

/// Set up a walk with no hearing aids: choose the sounds, learn them, go.
struct OutView: View {
    @EnvironmentObject private var out: OutSession
    @EnvironmentObject private var haptics: HapticPlayer
    @State private var isOut = false

    var body: some View {
        NavigationStack {
            List {
                if !haptics.supportsHaptics { Section { NoHapticsNotice() } }

                Section {
                    Button {
                        isOut = true
                    } label: {
                        Text("Go out")
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(out.enabled.isEmpty)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("For when you have no hearing aids in. The phone listens, and you feel what it hears. It can miss sounds, so never use it to decide when to cross a road.")
                }

                Section {
                    NavigationLink("Learn the vibrations") { OutPracticeView() }
                    NavigationLink("Walk log") { FieldLogView() }
                }

                Section {
                    HStack {
                        Button("Outside") { out.use(preset: OutCues.outside) }
                            .disabled(out.enabled == OutCues.outside)
                        Button("At home") { out.use(preset: OutCues.home) }
                            .disabled(out.enabled == OutCues.home)
                    }
                    .buttonStyle(.bordered)
                    ForEach(OutCues.sounds) { CueRow(cue: $0) }
                } header: {
                    Text("Sounds to feel")
                } footer: {
                    Text("Tap a name to feel it. Four or five sounds are easier to learn than nine.")
                }

                Section {
                    Toggle("Sudden loud sounds", isOn: $out.feelSudden)
                    if out.feelSudden {
                        Button("Feel it: one sharp thump") { out.tryCue(OutCues.sudden) }
                    }
                } footer: {
                    Text("One thump as soon as something loud happens, before the phone knows what it was. Best with the phone in your hand. In a pocket, cloth rubbing on the microphone can set it off.")
                }

                Section {
                    Picker("Still listening tick", selection: $out.tickMinutes) {
                        Text("Never").tag(0)
                        Text("Every minute").tag(1)
                        Text("Every 5 minutes").tag(5)
                        Text("Every 15 minutes").tag(15)
                    }
                    Button("Feel the tick") { out.tryCue(OutCues.stillHere) }
                    Button("Feel “listening has stopped”") { out.tryCue(OutCues.stopped) }
                } header: {
                    Text("How you know it is working")
                } footer: {
                    Text("Without hearing aids, a dead microphone feels the same as a quiet street. So the phone checks itself every second. If it stops hearing, you feel one very long buzz that dies away, every 10 seconds, until it is fixed.")
                }

                Section {
                    Text("Environmental sound awareness only. Not a hearing aid, not a medical device and not a safety alarm. Sound is checked on this iPhone and thrown away. Nothing is recorded or sent.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Out")
            .fullScreenCover(isPresented: $isOut) { OutLiveView() }
            #if DEBUG
            .onAppear {
                let example = UserDefaults.standard.string(forKey: "example")
                if example == "live" { out.showExample() }
                if example != nil { isOut = true }
            }
            #endif
        }
    }
}

private struct CueRow: View {
    let cue: OutCue
    @EnvironmentObject private var out: OutSession

    var body: some View {
        Toggle(isOn: Binding(
            get: { out.enabled.contains(cue.id) },
            set: { on in
                if on { out.enabled.insert(cue.id) } else { out.enabled.remove(cue.id) }
            }
        )) {
            Button {
                out.tryCue(cue)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cue.name).font(.headline).foregroundStyle(Color.primary)
                    RhythmStrip(cue: cue).frame(height: 10)
                    Text(cue.feel).font(.footnote).foregroundStyle(Color.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Feel \(cue.name). \(cue.feel)")
        }
        .accessibilityLabel("Listen for \(cue.name)")
    }
}

/// The rhythm drawn on a shared scale, so long looks long.
struct RhythmStrip: View {
    let cue: OutCue
    private let scaleMs: CGFloat = 2100

    var body: some View {
        GeometryReader { geometry in
            let perMs = geometry.size.width / scaleMs
            ForEach(cue.pulses, id: \.self) { pulse in
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: max(4, CGFloat(pulse.durationMs) * perMs), height: geometry.size.height)
                    .offset(x: CGFloat(pulse.startMs) * perMs)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Feel a cue, name it. Only the sounds that are switched on.
struct OutPracticeView: View {
    @EnvironmentObject private var out: OutSession
    @State private var current: OutCue?
    @State private var guess: OutCue?

    private var choices: [OutCue] { OutCues.sounds.filter { out.enabled.contains($0.id) } }

    var body: some View {
        List {
            Section {
                Button(current == nil ? "Feel one" : guess == nil ? "Feel it again" : "Next") {
                    if let current, guess == nil { out.tryCue(current) } else { next() }
                }
                .font(.title3.bold())
                .frame(maxWidth: .infinity, minHeight: 52)
            } footer: {
                Text("First with the phone in your hand. When you get most of them right, put it where you will carry it, feel one, then take it out and answer. Then try it while walking around the house.")
            }
            if let current {
                Section(header: Text("What was it?")) {
                    ForEach(choices) { choice in
                        Button {
                            guess = choice
                            out.answer(actual: current.id, guess: choice.id)
                        } label: {
                            HStack {
                                Text(choice.name).font(.title3).foregroundStyle(Color.primary)
                                Spacer()
                                if guess != nil, choice == current {
                                    Label("Right answer", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                                } else if choice == guess {
                                    Label("Your answer", systemImage: "xmark.circle.fill").foregroundStyle(.red)
                                }
                            }
                            .frame(minHeight: 40)
                        }
                        .disabled(guess != nil)
                    }
                }
            }
            Section {
                ForEach(choices) { cue in
                    let record = out.practice.record(for: cue.id)
                    VStack(alignment: .leading) {
                        Text("\(cue.name): \(record.correct) of \(record.tries)")
                        if let id = record.mostCommonMixUp, let other = OutCues.cue(id: id) {
                            Text("Most often taken for \(other.name)")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Start the scores again", role: .destructive) { out.resetPractice() }
                    .disabled(out.practice.totalTries == 0)
            } header: {
                Text("Your scores")
            }
        }
        .navigationTitle("Learn")
    }

    private func next() {
        // The same one can come up twice, or you could guess by elimination.
        current = choices.randomElement()
        guess = nil
        if let current { out.tryCue(current) }
    }
}

struct FieldLogView: View {
    @EnvironmentObject private var out: OutSession
    @State private var confirmingClear = false

    var body: some View {
        List {
            Section {
                LabeledContent("Marked right", value: "\(out.log.rightCount)")
                LabeledContent("Marked wrong", value: "\(out.log.wrongCount)")
                LabeledContent("Missed sounds", value: "\(out.log.missedCount)")
                ShareLink("Share the log", item: out.log.csv)
                    .disabled(out.log.entries.isEmpty)
                Button("Clear the log", role: .destructive) { confirmingClear = true }
                    .disabled(out.log.entries.isEmpty)
            } footer: {
                Text("Kept on this iPhone until you share or clear it. Names, times and percentages only. No sound and no location.")
            }
            Section {
                ForEach(out.log.entries.prefix(200)) { entry in
                    VStack(alignment: .leading) {
                        Text(title(entry))
                        Text(entry.date.formatted(date: .abbreviated, time: .standard))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Walk log")
        .confirmationDialog("Clear the whole log?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { out.clearLog() }
        }
    }

    private func title(_ entry: FieldLog.Entry) -> String {
        switch entry.kind {
        case .missed: return "Missed: \(entry.sound)"
        case .problem: return "Stopped hearing: \(entry.sound)"
        case .felt:
            let sure = entry.confidence.map { ", \(Int(($0 * 100).rounded()))% sure" } ?? ""
            let verdict = entry.verdict.map { " (\($0.rawValue))" } ?? ""
            return entry.sound + sure + verdict
        }
    }
}
