import Foundation

struct DayCount: Identifiable {
    let date: Date
    let count: Int
    var id: Date { date }
}

/// Datos compartidos entre la app y el widget mediante un App Group.
/// Si el grupo no está disponible (firma sin App Group), cae en el almacén normal y el widget solo verá datos vacíos.
enum SharedStore {
    static var groupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? ""
    }

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: groupID) ?? .standard
    }

    private static let key = "brushDates.v1"
    private static let maxDates = 500
    /// Dos registros a menos de esto se consideran el mismo cepillado (app + Salud).
    private static let dedupeWindow: TimeInterval = 120

    static var dates: [Date] {
        (defaults.array(forKey: key) as? [Date]) ?? []
    }

    static func merge(_ new: [Date]) {
        let all = (dates + new).sorted()
        var kept: [Date] = []
        for d in all {
            if let last = kept.last, d.timeIntervalSince(last) < dedupeWindow { continue }
            kept.append(d)
        }
        defaults.set(Array(kept.suffix(maxDates)), forKey: key)
    }

    static func add(_ date: Date = Date()) { merge([date]) }
}

/// Resumen para el widget (racha, hoy, últimos 7 días).
struct BrushSummary {
    let today: Int
    let streak: Int
    let last7: Int
    let perDay: [DayCount]   // últimos 7 días, del más antiguo al más reciente
    let last: Date?
    /// Hay algún cepillado hoy antes de las 15:00 (mañana) o a partir de las 15:00 (noche).
    let morningDone: Bool
    let nightDone: Bool

    init(dates: [Date], now: Date = Date(), calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: start) ?? start }

        var counts: [Date: Int] = [:]
        for d in dates { counts[calendar.startOfDay(for: d), default: 0] += 1 }

        today = counts[start] ?? 0
        last = dates.max()
        let todays = dates.filter { calendar.isDate($0, inSameDayAs: start) }
        morningDone = todays.contains { calendar.component(.hour, from: $0) < 15 }
        nightDone = todays.contains { calendar.component(.hour, from: $0) >= 15 }

        var current = 0
        var cursor = counts[start] != nil ? start : day(1)
        while counts[cursor] != nil {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? .distantPast
        }
        streak = current

        last7 = (0..<7).reduce(0) { $0 + (counts[day($1)] ?? 0) }
        perDay = (0..<7).reversed().map { DayCount(date: day($0), count: counts[day($0)] ?? 0) }
    }
}
