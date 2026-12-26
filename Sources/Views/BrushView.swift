import AVKit
import SwiftUI
import UIKit
import WidgetKit

/// Pantalla única: título, boca ilustrada, anillo con el contador y los botones.
struct BrushView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var session = BrushingSession(plan: .empty)
    @State private var showSettings = false
    @State private var showDemo = false
    @State private var showStats = false
    @StateObject private var pip = PiPManager()
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    // Un solo temporizador: si se creara en `body`, cada redibujado lo reiniciaría y nunca llegaría a disparar.
    @State private var pipTicker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var launch = LaunchRequest.shared

    private var started: Bool { session.state != .ready }
    private var finished: Bool { session.state == .finished }

    var body: some View {
        VStack(spacing: 14) {
            header

            MouthArtView(plan: session.plan,
                         index: session.index,
                         finished: finished,
                         highlight: started,
                         display: settings.prefs.surfaceDisplay)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 6)

            ring
                .frame(width: 250, height: 250)

            controls
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .background(alignment: .topLeading) {
            PiPHostView(layer: pip.layer).frame(width: 4, height: 4)
        }
        .onAppear(perform: setUp)
        .onReceive(pipTicker) { _ in
            pip.push(pipSnapshot())
        }
        .onChange(of: settings.prefs.autoPiP) { _ in updatePiPAuto() }
        .onChange(of: settings.prefs) { _ in
            if session.state == .ready { reload() }
        }
        .onChange(of: session.state) { state in
            updateIdleTimer()
            updatePiPAuto()
            if state == .ready { pip.stop() }
            LiveActivityController.shared.sync(session)
        }
        .onChange(of: session.index) { _ in LiveActivityController.shared.sync(session) }
        .onChange(of: launch.startRequested) { requested in
            if requested { consumeStartRequest() }
        }
        .onChange(of: settings.prefs.reminders) { _ in syncReminders() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { syncReminders() }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(settings)
        }
        .sheet(isPresented: $showStats) {
            StatsView()
        }
        .sheet(isPresented: $showDemo) {
            DemoView().environmentObject(settings)
        }
    }

    // MARK: Cabecera

    private var header: some View {
        HStack {
            CircleIconButton(systemName: "play.rectangle", label: "home.demo") { showDemo = true }
            Spacer()
            Text("Clean Teeth")
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.mint)
            Spacer()
            HStack(spacing: 8) {
                if PiPManager.isSupported {
                    CircleIconButton(systemName: "pip.enter", label: "pip.title") { pip.toggle() }
                }
                CircleIconButton(systemName: "chart.bar", label: "stats.title") { showStats = true }
                CircleIconButton(systemName: "gearshape", label: "settings.title") { showSettings = true }
            }
        }
    }

    // MARK: Anillo y contador

    private var ring: some View {
        BrushRing(plan: session.plan,
                  index: session.index,
                  areaProgress: session.areaProgress,
                  overallProgress: session.progress,
                  started: started,
                  finished: finished) {
            ringCenter
        }
    }

    @ViewBuilder
    private var ringCenter: some View {
        switch session.state {
        case .ready where countdown != nil:
            VStack(spacing: 2) {
                Text(verbatim: "\(countdown ?? 0)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Palette.mint)
                Text("brushing.getReady")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .ready:
            VStack(spacing: 2) {
                Text(verbatim: TimeFormat.clock(session.plan.totalSeconds))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("home.total")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .running, .paused:
            VStack(spacing: 2) {
                Text(verbatim: "\(Int(ceil(session.remaining)))")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                if let area = session.currentArea {
                    (Text(LocalizedStringKey(area.region.titleKey)) + Text(verbatim: " · ")
                        + Text(LocalizedStringKey(area.side.titleKey)))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                }
            }
        case .finished:
            VStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Palette.mint)
                Text("brushing.done")
                    .font(.title3.bold())
            }
        }
    }

    // MARK: Botones

    private var controls: some View {
        HStack(spacing: 18) {
            CircleIconButton(systemName: "xmark", label: "brushing.stop") { reload() }
                .opacity(started ? 1 : 0)
                .disabled(!started)

            Button(action: primaryTapped) {
                Image(systemName: primaryIcon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 190, height: 54)
                    .background(Capsule().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey(primaryLabel)))

            CircleIconButton(systemName: settings.prefs.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                             label: settings.prefs.soundEnabled ? "brushing.mute" : "brushing.unmute") {
                settings.prefs.soundEnabled.toggle()
            }
        }
    }

    private var primaryIcon: String {
        if countdown != nil { return "stop.fill" }
        switch session.state {
        case .ready, .paused: return "play.fill"
        case .running: return "pause.fill"
        case .finished: return "arrow.counterclockwise"
        }
    }

    private var primaryLabel: String {
        switch session.state {
        case .ready: return "home.start"
        case .paused: return "brushing.resume"
        case .running: return "brushing.pause"
        case .finished: return "brushing.restart"
        }
    }

    // MARK: Imagen en imagen

    /// La ventana flotante solo se abre sola mientras hay un cepillado en marcha (o en pausa).
    private func updatePiPAuto() {
        let active = session.state == .running || session.state == .paused
        pip.setAuto(settings.prefs.autoPiP && active)
    }

    private func pipSnapshot() -> PiPSnapshot {
        var snap = PiPSnapshot()
        snap.dark = colorScheme == .dark
        let areas = session.plan.areas
        snap.segments = max(1, areas.count)
        let total = Double(max(1, session.plan.totalSeconds))

        func name(_ area: BrushArea) -> String { NSLocalizedString(area.region.titleKey, comment: "") }
        func side(_ area: BrushArea) -> String { NSLocalizedString(area.side.titleKey, comment: "") }

        switch session.state {
        case .ready:
            snap.bigText = TimeFormat.clock(session.plan.totalSeconds)
            snap.title = NSLocalizedString("pip.ready", comment: "")
            snap.footer = String(format: NSLocalizedString("pip.duration", comment: ""),
                                 TimeFormat.clock(session.plan.totalSeconds))
        case .running, .paused:
            snap.bigText = "\(Int(ceil(session.remaining)))"
            snap.paused = session.state == .paused
            snap.pausedText = NSLocalizedString("pip.paused", comment: "")
            snap.segmentIndex = session.index
            if let area = session.currentArea, area.seconds > 0 {
                snap.areaProgress = 1 - session.remaining / Double(area.seconds)
            }
            snap.progress = min(1, session.elapsed / total)
            if let area = session.currentArea {
                var regions: [Region] = []
                for a in areas where !regions.contains(a.region) { regions.append(a.region) }
                let zone = (regions.firstIndex(of: area.region) ?? 0) + 1
                snap.kicker = String(format: NSLocalizedString("pip.kicker", comment: ""), zone, regions.count)
                snap.title = name(area)
                snap.side = side(area)
                let zoneAreas = areas.enumerated().filter { $0.element.region == area.region }
                snap.surfaces = zoneAreas.map {
                    PiPSurface(name: side($0.element), active: $0.offset == session.index, done: $0.offset < session.index)
                }
                if areas.indices.contains(session.index + 1) {
                    let next = areas[session.index + 1]
                    snap.nextTitle = NSLocalizedString("pip.next", comment: "")
                    snap.next = next.region == area.region ? side(next) : name(next) + " · " + side(next)
                }
            }
            let left = max(0, Double(session.plan.totalSeconds) - session.elapsed)
            snap.footer = String(format: NSLocalizedString("pip.left", comment: ""), TimeFormat.clock(Int(ceil(left))))
        case .finished:
            snap.bigText = "✓"
            snap.title = NSLocalizedString("brushing.done", comment: "")
            snap.progress = 1
            snap.finished = true
            snap.segmentIndex = areas.count
        }
        return snap
    }

    // MARK: Acciones

    private func primaryTapped() {
        switch session.state {
        case .ready: if countdown != nil { cancelCountdown() } else { startBrushing() }
        case .running: session.pause()
        case .paused: session.resume()
        case .finished: reload()
        }
    }

    private func reload() {
        cancelCountdown()
        session.load(plan: settings.prefs.makePlan())
    }

    // MARK: Inicio con cuenta atrás y voz

    private func speechText(_ area: BrushArea) -> String {
        NSLocalizedString(area.region.titleKey, comment: "") + ", " + NSLocalizedString(area.side.titleKey, comment: "")
    }

    /// Empieza el cepillado: anuncia la primera zona y espera la cuenta atrás configurada.
    private func startBrushing() {
        guard countdown == nil, session.state == .ready else { return }
        if settings.prefs.soundEnabled, settings.prefs.voiceEnabled, let area = session.currentArea {
            Feedback.shared.speak(speechText(area))
        }
        let seconds = settings.prefs.countdownSeconds
        guard seconds > 0 else { session.start(); return }
        countdownTask = Task { @MainActor in
            var left = seconds
            while left > 0 {
                countdown = left
                if settings.prefs.hapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                left -= 1
            }
            countdown = nil
            countdownTask = nil
            session.start()
        }
    }

    private func cancelCountdown() {
        guard countdown != nil || countdownTask != nil else { return }
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
        Feedback.shared.stopSpeaking()
    }

    private func setUp() {
        pip.configure(auto: false)
        updatePiPAuto()
        pip.onSetPlaying = { playing in
            Task { @MainActor in
                switch session.state {
                case .ready: if playing { startBrushing() }
                case .running: if !playing { session.pause() }
                case .paused: if playing { session.resume() }
                case .finished: break
                }
            }
        }
        session.onNextArea = { [settings, session] in
            Feedback.shared.areaChanged(sound: settings.prefs.soundEnabled,
                                        haptics: settings.prefs.hapticsEnabled)
            if settings.prefs.soundEnabled, settings.prefs.voiceEnabled, let area = session.currentArea {
                Feedback.shared.speak(NSLocalizedString(area.region.titleKey, comment: "") + ", "
                                      + NSLocalizedString(area.side.titleKey, comment: ""))
            }
        }
        session.onFinish = { [settings, session] in
            Feedback.shared.finished(sound: settings.prefs.soundEnabled,
                                     haptics: settings.prefs.hapticsEnabled)
            if settings.prefs.soundEnabled, settings.prefs.voiceEnabled {
                Feedback.shared.speak(NSLocalizedString("brushing.done", comment: ""))
            }
            // Solo las sesiones completas de esta pantalla (la demo no pasa por aquí).
            if settings.prefs.saveToHealth {
                let plan = session.plan
                Task { await HealthLogger.shared.saveCompleted(plan: plan) }
            }
            Reminders.noteBrushed()
            SharedStore.add()
            WidgetCenter.shared.reloadAllTimelines()
            Task { await Reminders.reschedule(settings.prefs.reminders) }
        }
        reload()
        syncReminders()
        consumeStartRequest()
    }

    /// Empieza el cepillado cuando llega desde Siri o Atajos.
    private func consumeStartRequest() {
        guard launch.startRequested else { return }
        launch.startRequested = false
        if session.state == .finished { reload() }
        if session.state == .ready { startBrushing() }
    }

    /// Reprograma los avisos; si tienes Salud activo, usa tu último cepillado real para omitir el aviso ya cubierto.
    private func syncReminders() {
        Task {
            if settings.prefs.saveToHealth {
                let records = await HealthLogger.shared.fetchRecords(days: 120)
                if let latest = records.first { Reminders.noteBrushed(latest.end) }
                SharedStore.merge(records.map(\.end))
                WidgetCenter.shared.reloadAllTimelines()
            }
            await Reminders.reschedule(settings.prefs.reminders)
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = settings.prefs.keepScreenOn && session.state == .running
    }
}

/// Botón redondo pequeño (engranaje, demo, sonido…).
struct CircleIconButton: View {
    let systemName: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color(.secondarySystemBackground)))
                .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
