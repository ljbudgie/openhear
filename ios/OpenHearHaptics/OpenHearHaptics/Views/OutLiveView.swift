import SwiftUI

/// The walk itself. Two quick checks, then a black screen with one big word.
struct OutLiveView: View {
    @EnvironmentObject private var out: OutSession
    @Environment(\.dismiss) private var dismiss
    @State private var feltIt = false
    @State private var isCovered = false
    @State private var confirmingStop = false
    @State private var choosingMissed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if out.isRunning { live } else { check }
            if isCovered { PocketCover(isCovered: $isCovered) }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .statusBarHidden(isCovered)
        .persistentSystemOverlays(isCovered ? .hidden : .automatic)
        .onAppear { out.beginCheck() }
        .onDisappear { out.stop() }
    }

    // MARK: Before you go

    private var check: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack {
                    Text("Before you go").font(.largeTitle.bold())
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                CheckStep(done: feltIt, title: "1. Can you feel it?") {
                    Text("Put the phone where you will carry it, then press play.")
                    HStack {
                        Button("Play") { out.tryCue(OutCues.alarm) }
                        Button("I felt it") { feltIt = true }
                    }
                    .buttonStyle(.bordered)
                    if !feltIt {
                        Text("Nothing? In Settings, look in Accessibility, Touch, and make sure Vibration is on.")
                            .font(.footnote).foregroundStyle(Color(white: 0.8))
                    }
                }
                CheckStep(done: out.micHeardYou, title: "2. Can it hear?") {
                    Text("Clap once, near the phone. You will feel two tiny ticks when it hears you.")
                    ProgressView(value: out.level)
                        .accessibilityLabel("Microphone loudness")
                    MicrophoneTrouble()
                }
                Button {
                    out.go()
                } label: {
                    Text("Start").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!(feltIt && out.micHeardYou))
                Text("Keep OpenHear on screen. If you press the side button or open another app, iOS allows only plain buzzes: 5 for urgent, 3 for door or phone, 1 for anything else.")
                    .font(.footnote).foregroundStyle(Color(white: 0.8))
            }
            .padding(24)
        }
    }

    // MARK: Out

    private var live: some View {
        VStack(spacing: 20) {
            HStack {
                Label(
                    out.problem == nil ? "Listening" : "Not listening",
                    systemImage: out.problem == nil ? "ear" : "exclamationmark.triangle.fill"
                )
                .font(.headline)
                .foregroundStyle(out.problem == nil ? Color.green : Color.red)
                Spacer()
                Button("Stop") { confirmingStop = true }.font(.headline)
            }
            Spacer()
            if let problem = out.problem {
                Text("CAN'T HEAR").font(.system(size: 64, weight: .black)).minimumScaleFactor(0.4).lineLimit(1)
                    .foregroundStyle(.red)
                Text(problem).font(.title3).multilineTextAlignment(.center)
            } else if let latest = out.latest {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    moment(latest, now: context.date)
                }
                verdictButtons
            } else {
                Text("Nothing yet").font(.largeTitle.bold()).foregroundStyle(Color(white: 0.8))
            }
            Spacer()
            Button("It missed a sound") { choosingMissed = true }
                .buttonStyle(.bordered)
            Button {
                isCovered = true
            } label: {
                Text("Pocket").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint("Blacks out the screen and ignores touches. Hold for two seconds to come back.")
        }
        .padding(24)
        .confirmationDialog("Stop listening?", isPresented: $confirmingStop, titleVisibility: .visible) {
            Button("Stop", role: .destructive) { dismiss() }
        }
        .confirmationDialog("What did it miss?", isPresented: $choosingMissed, titleVisibility: .visible) {
            ForEach(OutCues.sounds.filter { out.enabled.contains($0.id) }) { cue in
                Button(cue.name) { out.missedSomething(cue.name) }
            }
            Button("Something else") { out.missedSomething("Something else") }
        }
    }

    private func moment(_ moment: OutSession.Moment, now: Date) -> some View {
        // Old news fades, so a glance never mistakes it for something new.
        let isFresh = now.timeIntervalSince(moment.date) < 20
        return VStack(spacing: 8) {
            Text(moment.cue.bigWord)
                .font(.system(size: 96, weight: .black))
                .minimumScaleFactor(0.3)
                .lineLimit(1)
            Text(LastHeard.ago(from: moment.date, to: now)
                 + (moment.confidence.map { ", \(Int(($0 * 100).rounded()))% sure" } ?? ""))
                .font(.title3)
        }
        .opacity(isFresh ? 1 : 0.45)
        .accessibilityElement(children: .combine)
    }

    private var verdictButtons: some View {
        let verdict = out.verdictForLatest()
        return HStack(spacing: 16) {
            Button("Right") { out.judgeLatest(.right) }
                .tint(verdict == .right ? .green : .gray)
            Button("Wrong") { out.judgeLatest(.wrong) }
                .tint(verdict == .wrong ? .red : .gray)
        }
        .font(.title3.bold())
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

private struct CheckStep<Content: View>: View {
    let done: Bool
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: done ? "checkmark.circle.fill" : "circle")
                .font(.title2.bold())
                .foregroundStyle(done ? Color.green : Color.white)
            content
        }
    }
}

/// Shown in the check if the microphone is not available.
private struct MicrophoneTrouble: View {
    @EnvironmentObject private var listener: SoundListener
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch listener.state {
        case .needsPermission:
            Button("Allow the microphone in Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        case .failed(let message):
            Text(message).foregroundStyle(.red)
            Button("Try again") { listener.start() }
        case .paused:
            Text("A call or another app has the microphone.").foregroundStyle(.red)
        default:
            EmptyView()
        }
    }
}

/// Black screen that swallows touches, for a pocket. The app stays on screen, so
/// the full vibrations keep working. Hold for two seconds to come back.
private struct PocketCover: View {
    @Binding var isCovered: Bool
    @State private var showsHint = true

    var body: some View {
        Color.black
            .ignoresSafeArea()
            .overlay {
                if showsHint {
                    Text("Hold anywhere for 2 seconds to come back.\nDo not press the side button.")
                        .font(.title3)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.gray)
                        .padding()
                }
            }
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 2, maximumDistance: 40) { isCovered = false }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Pocket screen. Double tap and hold to come back.")
            .accessibilityAction { isCovered = false }
            .task {
                try? await Task.sleep(for: .seconds(4))
                showsHint = false
            }
    }
}
