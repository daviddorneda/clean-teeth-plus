import SwiftUI

struct StatsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var stats: BrushStats?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            Group {
                if !HealthLogger.shared.isAvailable {
                    message("stats.unavailable")
                } else if loading {
                    ProgressView()
                } else if let stats, stats.last7 + stats.daysBrushed30 + stats.streak > 0 {
                    content(stats)
                } else {
                    message("stats.empty")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(Text("stats.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("settings.done") { dismiss() }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        let records = await HealthLogger.shared.fetchRecords(days: 365)
        stats = BrushStats(records: records)
        loading = false
    }

    private func message(_ key: String) -> some View {
        Text(LocalizedStringKey(key))
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(32)
    }

    private func content(_ s: BrushStats) -> some View {
        List {
            Section {
                row("stats.today", value: "\(s.today)")
                row("stats.streak", value: "\(s.streak)")
                row("stats.best", value: "\(s.bestStreak)")
                row("stats.last7", value: "\(s.last7)")
                row("stats.days30", value: "\(s.daysBrushed30) / 30")
                row("stats.avgDuration", value: TimeFormat.clock(s.averageSeconds))
            }
            Section("stats.last14") {
                bars(s.perDay)
                    .padding(.vertical, 6)
            }
        }
    }

    private func row(_ key: String, value: String) -> some View {
        HStack {
            Text(LocalizedStringKey(key))
            Spacer()
            Text(verbatim: value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func bars(_ days: [DayCount]) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(days) { day in
                VStack(spacing: 4) {
                    Capsule()
                        .fill(day.count == 0 ? Color.secondary.opacity(0.25) : Palette.teal)
                        .frame(height: 6 + CGFloat(min(day.count, 4)) * 14)
                    Text(verbatim: day.date.formatted(.dateTime.day()))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 90, alignment: .bottom)
    }
}
