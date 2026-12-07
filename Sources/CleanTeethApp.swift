import SwiftUI

@main
struct CleanTeethApp: App {
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            BrushView()
                .environmentObject(settings)
                .preferredColorScheme(settings.prefs.appearance.colorScheme)
        }
    }
}
