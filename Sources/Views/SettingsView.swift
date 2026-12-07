import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                methodSection
                timeSection
                zonesSection
                orderSection
                feedbackSection
                appearanceSection
            }
            .navigationTitle(Text("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("settings.done") { dismiss() }
                }
            }
        }
    }

    // MARK: Secciones

    private var methodSection: some View {
        Section("settings.method") {
            Picker("settings.method", selection: $settings.prefs.method) {
                ForEach(BrushMethod.allCases) { method in
                    Text(LocalizedStringKey(method.titleKey)).tag(method)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var timeSection: some View {
        Section("settings.time") {
            Stepper(value: $settings.prefs.defaultSeconds, in: 5...120, step: 5) {
                HStack {
                    Text("settings.defaultSeconds")
                    Spacer()
                    Text(verbatim: "\(settings.prefs.defaultSeconds) s")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            HStack {
                Text("home.total")
                Spacer()
                Text(verbatim: TimeFormat.clock(settings.prefs.totalSeconds))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var zonesSection: some View {
        Section {
            ForEach(settings.prefs.visibleRegions) { region in
                Stepper(value: zoneBinding(region), in: 5...120, step: 5) {
                    HStack {
                        Text(LocalizedStringKey(region.titleKey))
                        Spacer()
                        Text(verbatim: "\(settings.prefs.seconds(for: region)) s")
                            .foregroundStyle(
                                settings.prefs.zoneSeconds[region.rawValue] == nil ? Color.secondary : Color.accentColor
                            )
                            .monospacedDigit()
                    }
                }
            }
            Button("settings.resetZones") {
                settings.prefs.zoneSeconds = [:]
            }
            .disabled(settings.prefs.zoneSeconds.isEmpty)
        } header: {
            Text("settings.zones")
        } footer: {
            Text("settings.zones.hint")
        }
    }

    private var orderSection: some View {
        Section {
            Picker("settings.order", selection: $settings.prefs.orderMode) {
                ForEach(OrderMode.allCases) { mode in
                    Text(LocalizedStringKey(mode.titleKey)).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if settings.prefs.orderMode == .fixed {
                ForEach(settings.prefs.orderedRegions()) { region in
                    HStack {
                        Text(LocalizedStringKey(region.titleKey))
                        Spacer()
                        Button { move(region, by: -1) } label: { Image(systemName: "chevron.up") }
                            .buttonStyle(.borderless)
                        Button { move(region, by: 1) } label: { Image(systemName: "chevron.down") }
                            .buttonStyle(.borderless)
                    }
                }
            }
        } header: {
            Text("settings.order")
        } footer: {
            Text(LocalizedStringKey(settings.prefs.orderMode == .random ? "order.random.hint" : "order.fixed.hint"))
        }
    }

    private var feedbackSection: some View {
        Section("settings.feedback") {
            Toggle("settings.sound", isOn: $settings.prefs.soundEnabled)
            Toggle("settings.haptics", isOn: $settings.prefs.hapticsEnabled)
            Toggle("settings.keepScreenOn", isOn: $settings.prefs.keepScreenOn)
        }
    }

    private var appearanceSection: some View {
        Section("settings.appearance") {
            Picker("settings.appearance", selection: $settings.prefs.appearance) {
                ForEach(Appearance.allCases) { appearance in
                    Text(LocalizedStringKey(appearance.titleKey)).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: Ayudas

    private func zoneBinding(_ region: Region) -> Binding<Int> {
        Binding(
            get: { settings.prefs.seconds(for: region) },
            set: { settings.prefs.zoneSeconds[region.rawValue] = $0 }
        )
    }

    private func move(_ region: Region, by delta: Int) {
        var order = settings.prefs.orderedRegions()
        guard let i = order.firstIndex(of: region), order.indices.contains(i + delta) else { return }
        order.swapAt(i, i + delta)
        let hidden = settings.prefs.fixedOrder.filter { !order.contains($0) }
        settings.prefs.fixedOrder = order + hidden
    }
}
