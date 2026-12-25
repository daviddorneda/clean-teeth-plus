import ActivityKit
import Foundation

/// Mantiene la Live Activity sincronizada con la sesión de cepillado.
/// Mientras la app está en segundo plano la cuenta atrás total sigue sola; la zona se actualiza al volver.
@MainActor
final class LiveActivityController {
    static let shared = LiveActivityController()
    private var activity: Activity<BrushActivityAttributes>?

    private init() {}

    func sync(_ session: BrushingSession) {
        switch session.state {
        case .running, .paused:
            guard let state = makeState(session) else { return }
            if let activity {
                Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
            } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                activity = try? Activity.request(attributes: BrushActivityAttributes(title: "Clean Teeth"),
                                                 content: ActivityContent(state: state, staleDate: nil),
                                                 pushType: nil)
            }
        case .ready, .finished:
            end()
        }
    }

    private func end() {
        guard let current = activity else { return }
        activity = nil
        Task { await current.end(nil, dismissalPolicy: .immediate) }
    }

    private func makeState(_ session: BrushingSession) -> BrushActivityAttributes.ContentState? {
        guard let area = session.currentArea else { return nil }
        let areas = session.plan.areas
        let totalSeconds = Double(max(1, session.plan.totalSeconds))
        let remaining = max(0, totalSeconds - session.elapsed)
        let now = Date()

        func name(_ a: BrushArea) -> String { NSLocalizedString(a.region.titleKey, comment: "") }
        func side(_ a: BrushArea) -> String { NSLocalizedString(a.side.titleKey, comment: "") }

        var regions: [Region] = []
        for a in areas where !regions.contains(a.region) { regions.append(a.region) }
        let zone = (regions.firstIndex(of: area.region) ?? 0) + 1
        let kicker = String(format: NSLocalizedString("pip.kicker", comment: ""), zone, regions.count)

        let surfaces = areas.enumerated().filter { $0.element.region == area.region }.map {
            BrushActivityAttributes.Surface(name: side($0.element),
                                            status: $0.offset == session.index ? 1 : ($0.offset < session.index ? 2 : 0))
        }

        var next = ""
        if areas.indices.contains(session.index + 1) {
            let n = areas[session.index + 1]
            let text = n.region == area.region ? side(n) : name(n) + " · " + side(n)
            next = NSLocalizedString("pip.next", comment: "") + ": " + text
        }

        return .init(label: name(area) + " · " + side(area),
                     areaIndex: session.index + 1,
                     areaCount: areas.count,
                     end: now.addingTimeInterval(remaining),
                     paused: session.state == .paused,
                     remaining: remaining,
                     kicker: kicker,
                     title: name(area),
                     side: side(area),
                     surfaces: surfaces,
                     next: next,
                     areaEnd: now.addingTimeInterval(max(0, session.remaining)),
                     areaRemaining: max(0, session.remaining),
                     totalStart: now.addingTimeInterval(-session.elapsed),
                     progress: min(1, session.elapsed / totalSeconds))
    }
}
