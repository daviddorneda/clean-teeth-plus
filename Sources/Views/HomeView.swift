import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var settings: SettingsStore
    @State private var session: BrushingSession?
    @State private var showSettings = false
    @State private var showDemo = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()

                Image(systemName: "mouth.fill")
                    .font(.system(size: 88))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                Text("Clean Teeth")
                    .font(.largeTitle.bold())

                VStack(spacing: 4) {
                    Text(LocalizedStringKey(settings.prefs.method.titleKey))
                        .font(.headline)
                    HStack(spacing: 6) {
                        Text("home.total")
                        Text(verbatim: TimeFormat.clock(settings.prefs.totalSeconds))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button { showDemo = true } label: {
                    Label("home.demo", systemImage: "play.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button(action: start) {
                    Label("home.start", systemImage: "play.fill")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(24)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(Text("settings.title"))
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView().environmentObject(settings)
            }
            .sheet(isPresented: $showDemo) {
                DemoView()
            }
            .fullScreenCover(item: $session) { current in
                BrushingView(session: current).environmentObject(settings)
            }
        }
    }

    private func start() {
        session = BrushingSession(plan: settings.prefs.makePlan())
    }
}
