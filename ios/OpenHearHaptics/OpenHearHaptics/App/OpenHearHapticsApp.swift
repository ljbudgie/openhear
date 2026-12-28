import SwiftUI

@main
struct OpenHearHapticsApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.haptics)
                .environmentObject(model.wristband)
                .environmentObject(model.listener)
                .environmentObject(model.out)
        }
        .onChange(of: scenePhase) { _, phase in
            model.isInForeground = (phase == .active)
            if phase == .active {
                model.haptics.appBecameActive()
            }
        }
    }
}
