import Foundation

/// Motor del cepillado. Usa fechas absolutas (no cuenta ticks), así que sigue
/// siendo exacto aunque la app pase un rato en segundo plano o el timer se retrase.
@MainActor
final class BrushingSession: ObservableObject, Identifiable {
    enum State { case ready, running, paused, finished }

    let id = UUID()
    @Published private(set) var plan: BrushPlan

    @Published private(set) var state: State = .ready
    @Published private(set) var index: Int = 0
    @Published private(set) var remaining: TimeInterval

    /// Se llama al pasar a la siguiente zona (una sola vez por salto).
    var onNextArea: (() -> Void)?
    /// Se llama al terminar todo el plan.
    var onFinish: (() -> Void)?

    private var areaEnd: Date?
    private var timer: Timer?

    init(plan: BrushPlan) {
        self.plan = plan
        self.remaining = TimeInterval(plan.areas.first?.seconds ?? 0)
    }

    // MARK: Estado derivado

    var currentArea: BrushArea? {
        guard state != .finished, plan.areas.indices.contains(index) else { return nil }
        return plan.areas[index]
    }

    var elapsed: TimeInterval {
        if state == .finished { return TimeInterval(plan.totalSeconds) }
        let done = plan.areas.prefix(index).reduce(0) { $0 + $1.seconds }
        let current = plan.areas.indices.contains(index) ? plan.areas[index].seconds : 0
        return TimeInterval(done) + (TimeInterval(current) - remaining)
    }

    /// Avance (0...1) dentro de la zona actual.
    var areaProgress: Double {
        if state == .finished { return 1 }
        guard state != .ready, plan.areas.indices.contains(index) else { return 0 }
        let total = Double(plan.areas[index].seconds)
        return total > 0 ? min(1, max(0, 1 - remaining / total)) : 0
    }

    var progress: Double {
        let total = Double(plan.totalSeconds)
        return total > 0 ? min(1, elapsed / total) : 0
    }

    // MARK: Control

    /// Prepara un plan nuevo y vuelve al estado de reposo.
    func load(plan newPlan: BrushPlan) {
        stopTimer()
        plan = newPlan
        index = 0
        areaEnd = nil
        remaining = TimeInterval(newPlan.areas.first?.seconds ?? 0)
        state = .ready
    }

    func start() {
        guard state == .ready || state == .paused, !plan.areas.isEmpty else { return }
        areaEnd = Date().addingTimeInterval(remaining)
        state = .running
        startTimer()
    }

    func pause() {
        guard state == .running else { return }
        tick()
        guard state == .running else { return } // tick pudo terminar la sesión
        state = .paused
        stopTimer()
    }

    func resume() { start() }

    func cancel() { stopTimer() }

    // MARK: Interno

    private func startTimer() {
        stopTimer()
        let t = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        t.tolerance = 0.03
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick(now: Date = Date()) {
        guard state == .running, var end = areaEnd else { return }
        var left = end.timeIntervalSince(now)
        var advanced = false

        // Si estuvimos suspendidos, puede que haya que saltar varias zonas de golpe.
        while left <= 0 {
            if index + 1 < plan.areas.count {
                index += 1
                advanced = true
                end = end.addingTimeInterval(TimeInterval(plan.areas[index].seconds))
                left = end.timeIntervalSince(now)
            } else {
                finish()
                return
            }
        }

        areaEnd = end
        remaining = left
        if advanced { onNextArea?() }
    }

    private func finish() {
        stopTimer()
        remaining = 0
        areaEnd = nil
        state = .finished
        onFinish?()
    }
}
