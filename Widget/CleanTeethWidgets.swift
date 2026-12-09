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
        if #available(iOS 17.0, *) {
            containerBackground(for: .widget) { Color(.systemBackground) }
        } else {
            background(Color(.systemBackground))
        }
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text(verbatim: "🦷").font(.system(size: 14))
                    Text(verbatim: "\(entry.summary.streak)").font(.system(size: 20, weight: .bold, design: .rounded))
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text(verbatim: "🦷 \(entry.summary.streak)").font(.headline)
                Text(entry.summary.today > 0 ? "widget.done" : "widget.pending").font(.caption)
            }
        case .systemMedium:
            HStack(spacing: 18) {
                streak
                week
            }
            .padding()
            .widgetBackground()
        default:
            streak
                .padding()
                .widgetBackground()
        }
    }

    private var streak: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "🦷").font(.title2)
            Text(verbatim: "\(entry.summary.streak)")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.mint)
            Text("widget.streakDays").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(entry.summary.today > 0 ? "widget.done" : "widget.pending")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(entry.summary.today > 0 ? Palette.mint : .secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var week: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(entry.summary.perDay) { day in
                VStack(spacing: 4) {
                    Circle()
                        .fill(day.count > 0 ? Palette.teal : Color.secondary.opacity(0.25))
                        .frame(width: 16, height: 16)
                    Text(verbatim: day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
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

private struct CountdownText: View {
    let state: BrushActivityAttributes.ContentState

    var body: some View {
        if state.paused {
            Text(verbatim: String(format: "%d:%02d", Int(state.remaining) / 60, Int(state.remaining) % 60))
        } else {
            Text(timerInterval: min(Date.now, state.end)...state.end, pauseTime: nil, countsDown: true)
        }
    }
}

struct BrushLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BrushActivityAttributes.self) { context in
            HStack(spacing: 14) {
                Text(verbatim: "🦷").font(.largeTitle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: context.state.label).font(.headline).lineLimit(1)
                    Text(verbatim: "\(context.state.areaIndex)/\(context.state.areaCount)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    CountdownText(state: context.state)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                    if context.state.paused {
                        Text("activity.paused").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
            .activityBackgroundTint(Color(.systemBackground))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(verbatim: "🦷").font(.title)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: context.state)
                        .font(.title2.bold())
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(verbatim: context.state.label).font(.subheadline)
                }
            } compactLeading: {
                Text(verbatim: "🦷")
            } compactTrailing: {
                CountdownText(state: context.state)
                    .monospacedDigit()
                    .frame(width: 46)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Text(verbatim: "🦷")
            }
        }
    }
}
