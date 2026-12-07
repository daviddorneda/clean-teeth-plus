import SwiftUI
import UIKit

struct BrushingView: View {
    @ObservedObject var session: BrushingSession
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            topBar

            MouthView(plan: session.plan,
                      index: session.index,
                      finished: session.state == .finished,
                      showFront: settings.prefs.method == .frontAndMolars)
                .frame(maxWidth: 320)

            status
                .frame(maxHeight: .infinity)

            progressBar

            mainButton
        }
        .padding(24)
        .onAppear(perform: setUp)
        .onDisappear {
            session.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: Partes

    private var topBar: some View {
        HStack {
            Button {
                session.cancel()
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill").font(.title)
            }
            .accessibilityLabel(Text("brushing.close"))

            Spacer()

            Button {
                settings.prefs.soundEnabled.toggle()
            } label: {
                Image(systemName: settings.prefs.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.title2)
            }
            .accessibilityLabel(Text(LocalizedStringKey(settings.prefs.soundEnabled ? "brushing.mute" : "brushing.unmute")))
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var status: some View {
        if session.state == .finished {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.green)
                Text("brushing.done").font(.title.bold())
            }
        } else if let area = session.currentArea {
            VStack(spacing: 6) {
                Text(LocalizedStringKey(area.region.titleKey))
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(LocalizedStringKey(area.side.titleKey))
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(verbatim: "\(Int(ceil(session.remaining)))")
                    .font(.system(size: 80, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
    }

    private var progressBar: some View {
        VStack(spacing: 6) {
            ProgressView(value: session.progress)
            Text(verbatim: TimeFormat.clock(Int(session.elapsed)) + " / " + TimeFormat.clock(session.plan.totalSeconds))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var mainButton: some View {
        Group {
            switch session.state {
            case .running:
                Button { session.pause() } label: {
                    Label("brushing.pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                }
            case .paused:
                Button { session.resume() } label: {
                    Label("brushing.resume", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
            case .finished:
                Button { dismiss() } label: {
                    Label("brushing.close", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
            case .ready:
                Color.clear
            }
        }
        .font(.title3.bold())
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    // MARK: Arranque

    private func setUp() {
        UIApplication.shared.isIdleTimerDisabled = settings.prefs.keepScreenOn

        session.onNextArea = { [settings] in
            Feedback.shared.areaChanged(sound: settings.prefs.soundEnabled,
                                        haptics: settings.prefs.hapticsEnabled)
        }
        session.onFinish = { [settings] in
            Feedback.shared.finished(sound: settings.prefs.soundEnabled,
                                     haptics: settings.prefs.hapticsEnabled)
            UIApplication.shared.isIdleTimerDisabled = false
        }
        session.start()
    }
}
