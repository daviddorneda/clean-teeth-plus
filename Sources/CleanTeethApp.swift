import SwiftUI

@main
struct CleanTeethApp: App {
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(settings)
                .preferredColorScheme(settings.prefs.appearance.colorScheme)
        }
    }
}
