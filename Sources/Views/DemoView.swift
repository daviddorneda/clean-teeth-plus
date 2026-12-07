import SwiftUI

/// Demostración animada de los dos métodos de cepillado sobre la boca 3D.
struct DemoView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var method: BrushMethod = .quadrants
    @State private var replayToken = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("settings.method", selection: $method) {
                    ForEach(BrushMethod.allCases) { method in
                        Text(LocalizedStringKey(method.titleKey)).tag(method)
                    }
                }
                .pickerStyle(.segmented)

                // `.id` recrea el reproductor al cambiar de método o al repetir.
                DemoPlayer(method: method, prefs: settings.prefs) { replayToken += 1 }
                    .id("\(method.rawValue)-\(replayToken)")
            }
            .padding()
            .navigationTitle(Text("demo.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("settings.done") { dismiss() }
                }
            }
        }
    }
}

@MainActor
private struct DemoPlayer: View {
    let method: BrushMethod
    let display: SurfaceDisplay
    let onReplay: () -> Void
    @StateObject private var session: BrushingSession

    init(method: BrushMethod, prefs: Preferences, onReplay: @escaping () -> Void) {
        self.method = method
        self.display = prefs.surfaceDisplay
        self.onReplay = onReplay
        _session = StateObject(wrappedValue: BrushingSession(plan: Self.demoPlan(for: method, prefs: prefs)))
    }

    /// Orden fijo, las tres caras (en tu orden de ajustes) y 3 segundos cada una, para que la demo dure poco.
    private static func demoPlan(for method: BrushMethod, prefs: Preferences) -> BrushPlan {
        var demo = prefs
        demo.method = method
        demo.orderMode = .fixed
        demo.zoneSeconds = [:]
        for side in Side.allCases { demo.surfaceSeconds[side.rawValue] = 3 }
        return demo.makePlan()
    }

    var body: some View {
        VStack(spacing: 12) {
            MouthArtView(plan: session.plan,
                         index: session.index,
                         finished: session.state == .finished,
                         highlight: true,
                         display: display)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            caption

            Text(LocalizedStringKey("demo." + method.rawValue + ".desc"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            controls
        }
        .onAppear { session.start() }
        .onDisappear { session.cancel() }
    }

    @ViewBuilder
    private var caption: some View {
        if let area = session.currentArea {
            VStack(spacing: 4) {
                (Text(LocalizedStringKey(area.region.titleKey)) + Text(verbatim: " · ")
                    + Text(LocalizedStringKey(area.side.titleKey)))
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                Text(verbatim: String(format: NSLocalizedString("demo.step", comment: ""),
                                      session.index + 1, session.plan.areas.count))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("demo.finished").font(.title3.bold())
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if session.state == .running {
                Button { session.pause() } label: {
                    Label("brushing.pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                }
            } else if session.state == .paused {
                Button { session.resume() } label: {
                    Label("brushing.resume", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
            }
            Button(action: onReplay) {
                Label("demo.replay", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}
