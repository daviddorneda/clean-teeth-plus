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
        let remaining = max(0, Double(session.plan.totalSeconds) - session.elapsed)
        let label = NSLocalizedString(area.region.titleKey, comment: "") + " · "
            + NSLocalizedString(area.side.titleKey, comment: "")
        return .init(label: label,
                     areaIndex: session.index + 1,
                     areaCount: session.plan.areas.count,
                     end: Date().addingTimeInterval(remaining),
                     paused: session.state == .paused,
                     remaining: remaining)
    }
}
