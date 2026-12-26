import ActivityKit
import SwiftUI
import WidgetKit

@main
struct CleanTeethWidgets: WidgetBundle {
    var body: some Widget {
        StreakWidget()
        BrushLiveActivity()
    }
}

// MARK: - Widget de racha

struct StreakEntry: TimelineEntry {
    let date: Date
    let summary: BrushSummary
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        StreakEntry(date: Date(), summary: BrushSummary(dates: [Date()]))
    }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let next = Calendar.current.nextDate(after: Date(),
                                             matching: DateComponents(hour: 0, minute: 5),
                                             matchingPolicy: .nextTime) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [entry()], policy: .after(next)))
    }

    private func entry() -> StreakEntry {
        StreakEntry(date: Date(), summary: BrushSummary(dates: SharedStore.dates))
    }
}

private extension View {
    @ViewBuilder
    func widgetBackground() -> some View {
        let fill = LinearGradient(colors: [Palette.teal.opacity(0.28), Palette.mint.opacity(0.10)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) {
                ZStack { Color(.systemBackground); fill }
            }
        } else {
            background(ZStack { Color(.systemBackground); fill })
        }
    }
}

/// Objetivo diario: mañana y noche.
private let dailyGoal = 2

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    private var s: BrushSummary { entry.summary }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(min(s.today, dailyGoal)), in: 0...Double(dailyGoal)) {
                Text(verbatim: "🦷")
            } currentValueLabel: {
                Text(verbatim: "\(s.streak)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(verbatim: "🦷")
                    Text(verbatim: "\(s.streak)").font(.headline)
                    Text("widget.streakDays").font(.caption)
                }
                HStack(spacing: 4) {
                    Text("widget.today").font(.caption.weight(.semibold))
                    goalDots(size: 9)
                }
                Text(lastText).font(.caption2).foregroundStyle(.secondary)
            }
        case .systemMedium:
            HStack(spacing: 16) {
                streakBlock
                Divider()
                weekBlock
            }
            .padding()
            .widgetBackground()
        default:
            streakBlock
                .padding()
                .widgetBackground()
        }
    }

    // MARK: Bloques

    private var streakBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "🦷").font(.title3)
                Spacer()
                goalDots(size: 14)
            }
            Spacer(minLength: 0)
            Text(verbatim: "\(s.streak)")
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(s.streak > 0 ? Palette.mint : .secondary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("widget.streakDays")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            Text(lastText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var weekBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("widget.last7").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: "\(s.last7)").font(.caption.weight(.bold)).foregroundStyle(Palette.teal)
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(s.perDay) { day in
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(day.count > 0 ? Palette.teal : Color.secondary.opacity(0.22))
                            .frame(height: 8 + CGFloat(min(day.count, dailyGoal)) * 18)
                        Text(verbatim: day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(maxWidth: .infinity)
    }

    /// Mañana (sol saliente) y noche (luna) de hoy: un punto con su icono debajo.
    private func goalDots(size: CGFloat) -> some View {
        HStack(spacing: size * 0.6) {
            slot(done: s.morningDone, symbol: "sunrise.fill", color: .orange, size: size)
            slot(done: s.nightDone, symbol: "moon.fill", color: Palette.blue, size: size)
        }
    }

    private func slot(done: Bool, symbol: String, color: Color, size: CGFloat) -> some View {
        VStack(spacing: 3) {
            Circle()
                .fill(done ? Palette.mint : Color.secondary.opacity(0.3))
                .frame(width: size, height: size)
            Image(systemName: symbol)
                .font(.system(size: size * 0.95, weight: .semibold))
                .foregroundStyle(done ? color : Color.secondary.opacity(0.6))
        }
    }

    private var lastText: LocalizedStringKey {
        guard let last = s.last else { return "widget.never" }
        let calendar = Calendar.current
        let time = last.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(last) { return "widget.lastToday \(time)" }
        if calendar.isDateInYesterday(last) { return "widget.lastYesterday \(time)" }
        return "widget.lastOn \(last.formatted(.dateTime.day().month(.abbreviated)))"
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("widget.title")
        .description("widget.desc")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - Live Activity

private struct TotalLeftText: View {
    let state: BrushActivityAttributes.ContentState

    var body: some View {
        if state.paused {
            Text(verbatim: clock(state.remaining))
        } else {
            Text(timerInterval: min(Date.now, state.end)...state.end, pauseTime: nil, countsDown: true)
        }
    }
}

private struct AreaLeftText: View {
    let state: BrushActivityAttributes.ContentState

    var body: some View {
        if state.paused {
            Text(verbatim: clock(state.areaRemaining))
        } else {
            Text(timerInterval: min(Date.now, state.areaEnd)...state.areaEnd, pauseTime: nil, countsDown: true)
        }
    }
}

private func clock(_ seconds: Double) -> String {
    String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
}

private struct TotalProgress: View {
    let state: BrushActivityAttributes.ContentState

    var body: some View {
        Group {
            if state.paused {
                ProgressView(value: state.progress)
            } else {
                ProgressView(timerInterval: min(state.totalStart, state.end)...state.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .tint(Palette.mint)
    }
}

private struct SurfaceChips: View {
    let surfaces: [BrushActivityAttributes.Surface]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(surfaces.enumerated()), id: \.offset) { item in
                let status = item.element.status
                Text(verbatim: item.element.name)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .foregroundStyle(status == 1 ? Palette.teal : (status == 2 ? Palette.mint : Color.white.opacity(0.55)))
                    .background(
                        Capsule().fill(status == 1 ? Palette.teal.opacity(0.22) : Color.clear)
                    )
                    .overlay(
                        Capsule().stroke(status == 1 ? Palette.teal : (status == 2 ? Palette.mint.opacity(0.9) : Color.white.opacity(0.2)),
                                         lineWidth: 1)
                    )
            }
        }
    }
}

private struct SideBadge: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Capsule().fill(Palette.teal))
    }
}

private struct LockScreenView: View {
    let state: BrushActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: state.kicker)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.mint)
                Spacer()
                HStack(spacing: 4) {
                    Text("activity.left")
                    TotalLeftText(state: state).monospacedDigit()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: state.title)
                        .font(.title2.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    HStack(spacing: 8) {
                        SideBadge(text: state.side)
                        if state.paused {
                            Text("activity.paused")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Spacer(minLength: 8)
                AreaLeftText(state: state)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .opacity(state.paused ? 0.6 : 1)
            }

            TotalProgress(state: state)

            HStack(alignment: .center) {
                SurfaceChips(surfaces: state.surfaces)
                Spacer(minLength: 8)
                if !state.next.isEmpty {
                    Text(verbatim: state.next)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

struct BrushLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BrushActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.8))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(verbatim: "🦷").font(.title)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(verbatim: context.state.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Text(verbatim: context.state.side).font(.subheadline).foregroundStyle(Palette.teal)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    AreaLeftText(state: context.state)
                        .font(.title2.bold())
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        TotalProgress(state: context.state)
                        HStack {
                            Text(verbatim: context.state.kicker).font(.caption2.weight(.bold)).foregroundStyle(Palette.mint)
                            Spacer()
                            if !context.state.next.isEmpty {
                                Text(verbatim: context.state.next).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            } compactLeading: {
                Text(verbatim: "🦷")
            } compactTrailing: {
                AreaLeftText(state: context.state)
                    .monospacedDigit()
                    .frame(width: 46)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Text(verbatim: "🦷")
            }
        }
    }
}
