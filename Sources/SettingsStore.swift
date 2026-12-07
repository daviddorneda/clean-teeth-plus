import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    private let storageKey = "preferences.v1"

    @Published var prefs: Preferences {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data) {
            prefs = saved
        } else {
            prefs = Preferences()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(prefs) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
