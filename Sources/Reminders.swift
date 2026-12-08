import Foundation
import UserNotifications

struct ReminderConfig: Codable, Equatable {
    var enabled = false
    var morningOn = true
    var morningMinutes = 8 * 60
    var eveningOn = true
    var eveningMinutes = 22 * 60
}

/// Recordatorios con notificaciones locales (no necesitan servidor ni permisos especiales de firma).
/// Se programan los próximos 14 días y se omite el aviso que caiga poco después de un cepillado.
@MainActor
enum Reminders {
    private static let lastBrushedKey = "lastBrushedAt"
    /// Un aviso a menos de tantas horas de un cepillado se omite (ya te has cepillado).
    private static let quietHours: TimeInterval = 3
    private static let daysAhead = 14

    private static var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }

    static var lastBrushed: Date? {
        UserDefaults.standard.object(forKey: lastBrushedKey) as? Date
    }

    /// Apunta un cepillado (de esta app o leído de Salud) conservando el más reciente.
    static func noteBrushed(_ date: Date = Date()) {
        if let last = lastBrushed, last >= date { return }
        UserDefaults.standard.set(date, forKey: lastBrushedKey)
    }

    static func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Reprograma todo. Con los recordatorios apagados solo borra los pendientes.
    static func reschedule(_ config: ReminderConfig) async {
        center.removeAllPendingNotificationRequests()
        guard config.enabled else { return }
        guard await requestAuthorization() else { return }

        var slots: [(id: String, minutes: Int)] = []
        if config.morningOn { slots.append(("morning", config.morningMinutes)) }
        if config.eveningOn { slots.append(("evening", config.eveningMinutes)) }

        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        let last = lastBrushed

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            for slot in slots {
                guard let fire = calendar.date(bySettingHour: slot.minutes / 60,
                                               minute: slot.minutes % 60,
                                               second: 0, of: day),
                      fire > now else { continue }
                if let last, fire > last, fire.timeIntervalSince(last) < quietHours * 3600 { continue }

                let content = UNMutableNotificationContent()
                content.title = String(localized: "reminder.title")
                content.body = String(localized: "reminder.body")
                content.sound = .default
                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                let request = UNNotificationRequest(identifier: "\(slot.id)-\(offset)",
                                                    content: content, trigger: trigger)
                try? await center.add(request)
            }
        }
    }
}
