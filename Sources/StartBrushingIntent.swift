import AppIntents

/// Puente entre Siri/Atajos y la pantalla principal.
@MainActor
final class LaunchRequest: ObservableObject {
    static let shared = LaunchRequest()
    @Published var startRequested = false
}

struct StartBrushingIntent: AppIntent {
    static var title: LocalizedStringResource = "intent.start.title"
    static var description = IntentDescription("intent.start.description")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        LaunchRequest.shared.startRequested = true
        return .result()
    }
}

struct CleanTeethShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartBrushingIntent(),
            phrases: [
                "Start brushing with \(.applicationName)",
                "Brush my teeth with \(.applicationName)",
                "Empezar a cepillarme con \(.applicationName)",
                "Cepillarme los dientes con \(.applicationName)"
            ],
            shortTitle: "intent.start.title",
            systemImageName: "sparkles"
        )
    }
}
