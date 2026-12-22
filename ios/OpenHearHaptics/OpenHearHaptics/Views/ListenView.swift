import SwiftUI

/// The first screen: the listening switch and the live "last heard" line.
struct ListenView: View {
    @EnvironmentObject private var listener: SoundListener
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: Binding(
                        get: { listener.wanted },
                        set: { $0 ? listener.start() : listener.stop() }
                    )) {
                        Text("Listen for sounds")
                            .font(.headline)
                    }
                    .accessibilityHint("Turns the microphone on or off. When on, knocks, doorbells, alarms, a crying baby, speech, a dog barking, a vehicle horn, music and a ringing phone become vibrations.")

                    Text(statusText)
                        .font(.callout)
                        .foregroundStyle(statusColour)
                        .accessibilityLabel("Status: \(statusText)")

                    if listener.state == .needsPermission {
                        Button("Open Settings to allow the microphone") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    }
                    if case .failed = listener.state {
                        Button("Try again") { listener.start() }
                    }
                }

                Section {
                    // Re-drawn every second so "3 seconds ago" keeps counting.
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(LastHeard.line(for: listener.lastHeard, now: context.date, isListening: listener.isListening))
                            .font(.title3)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                    ForEach(listener.recent.dropFirst()) { detection in
                        Text(LastHeard.line(for: detection, now: .now, isListening: true))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Last heard")
                }

                Section {
                    Text("Knock, doorbell, smoke or fire alarm, siren and a crying baby. Each one feels like its pattern on the Patterns screen.")
                    Text("The microphone is on while this switch is on. iOS shows an orange dot at the top of the screen whenever it is.")
                    Text("The sound is checked on this iPhone and then thrown away. Nothing is recorded, saved or sent.")
                    Text("This is an aid, not an alarm. It can miss a sound or hear one that is not there. Do not rely on it in an emergency.")
                    Text("When another app is on screen, the iPhone gives plain buzzes instead of the full patterns: knock 2, doorbell 3, baby crying 4, alarm 6 fast ones.")
                } header: {
                    Text("Please read")
                }
                .font(.footnote)
            }
            .navigationTitle("Listen")
        }
    }

    private var statusText: String {
        switch listener.state {
        case .off: return "Off. The microphone is not in use."
        case .starting: return "Starting. Please allow the microphone if iOS asks."
        case .listening: return "Listening. The microphone is on."
        case .paused: return "Paused, because another app or a call is using the microphone. It will start again by itself."
        case .needsPermission: return "The microphone is not allowed. Allow it in Settings to listen."
        case .failed(let message): return message
        }
    }

    private var statusColour: Color {
        switch listener.state {
        case .listening: return .green
        case .needsPermission, .failed: return .red
        default: return .secondary
        }
    }
}
