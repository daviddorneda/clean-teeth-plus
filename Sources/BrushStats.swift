import Foundation

struct DayCount: Identifiable {
    let date: Date
    let count: Int
    var id: Date { date }
}

/// Estadísticas calculadas a partir de los cepillados leídos de Salud.
struct BrushStats {
    let today: Int
    let streak: Int
    let bestStreak: Int
    let last7: Int
    let daysBrushed30: Int
    let averageSeconds: Int
    let perDay: [DayCount]   // últimos 14 días, del más antiguo al más reciente

    init(records: [BrushRecord], now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: today) ?? today }

        var counts: [Date: Int] = [:]
        for record in records { counts[calendar.startOfDay(for: record.end), default: 0] += 1 }
        let days = Set(counts.keys)

        self.today = counts[today] ?? 0

        // Racha: días seguidos con algún cepillado; si hoy aún no, cuenta desde ayer.
        var current = 0
        var cursor = days.contains(today) ? today : day(1)
        while days.contains(cursor) {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? .distantPast
        }
        streak = current

        var best = 0, run = 0
        var previous: Date?
        for d in days.sorted() {
            if let p = previous, calendar.date(byAdding: .day, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = d
        }
        bestStreak = best

        last7 = (0..<7).reduce(0) { $0 + (counts[day($1)] ?? 0) }
        daysBrushed30 = (0..<30).filter { days.contains(day($0)) }.count

        let recent = records.filter { $0.end >= day(29) && $0.seconds > 0 }
        averageSeconds = recent.isEmpty ? 0 : recent.reduce(0) { $0 + $1.seconds } / recent.count

        perDay = (0..<14).reversed().map { DayCount(date: day($0), count: counts[day($0)] ?? 0) }
    }
}
