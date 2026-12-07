import SwiftUI

/// Demostración animada de los dos métodos de cepillado sobre la boca 3D.
struct DemoView: View {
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
                DemoPlayer(method: method) { replayToken += 1 }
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
    let onReplay: () -> Void
    @StateObject private var session: BrushingSession

    init(method: BrushMethod, onReplay: @escaping () -> Void) {
        self.method = method
        self.onReplay = onReplay
        _session = StateObject(wrappedValue: BrushingSession(plan: Self.demoPlan(for: method)))
    }

    /// Orden fijo y 3 segundos por lado, para que la demo dure poco.
    private static func demoPlan(for method: BrushMethod) -> BrushPlan {
        let regions: [Region] = method == .quadrants
            ? Region.quadrants
            : [.frontUpper, .frontLower] + Region.quadrants
        let areas = regions.flatMap { region in
            Side.allCases.map { BrushArea(region: region, side: $0, seconds: 3) }
        }
        return BrushPlan(areas: areas, method: method)
    }

    var body: some View {
        VStack(spacing: 12) {
            MouthArtView(plan: session.plan,
                         index: session.index,
                         areaProgress: session.areaProgress,
                         finished: session.state == .finished,
                         highlight: true)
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
