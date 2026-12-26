import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                methodSection
                surfaceTimeSection
                zonesSection
                orderSection
                surfaceOrderSection
                displaySection
                remindersSection
                feedbackSection
                if HealthLogger.shared.isAvailable { healthSection }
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

    private var surfaceTimeSection: some View {
        Section {
            ForEach(Side.allCases, id: \.self) { side in
                Stepper(value: surfaceBinding(side), in: 0...120, step: 5) {
                    HStack {
                        Text(LocalizedStringKey(side.titleKey))
                        Spacer()
                        if settings.prefs.seconds(for: side) == 0 {
                            Text("settings.off").foregroundStyle(.secondary)
                        } else {
                            Text(verbatim: "\(settings.prefs.seconds(for: side)) s")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            HStack {
                Text("home.total")
                Spacer()
                Text(verbatim: TimeFormat.clock(settings.prefs.totalSeconds))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } header: {
            Text("settings.surfaceTime")
        } footer: {
            Text("settings.surfaceTime.hint")
        }
    }

    private var zonesSection: some View {
        Section {
            ForEach(settings.prefs.visibleRegions) { region in
                Stepper(value: zoneBinding(region), in: 5...120, step: 5) {
                    HStack {
                        Text(LocalizedStringKey(region.titleKey))
                        Spacer()
                        if let own = settings.prefs.zoneSeconds[region.rawValue] {
                            Text(verbatim: "\(own) s")
                                .foregroundStyle(Color.accentColor)
                                .monospacedDigit()
                        } else {
                            Text("settings.auto").foregroundStyle(.secondary)
                        }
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
                        Button { moveRegion(region, by: -1) } label: { Image(systemName: "chevron.up") }
                            .buttonStyle(.borderless)
                        Button { moveRegion(region, by: 1) } label: { Image(systemName: "chevron.down") }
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

    private var surfaceOrderSection: some View {
        Section {
            ForEach(settings.prefs.orderedSurfaces(), id: \.self) { side in
                HStack {
                    Text(LocalizedStringKey(side.titleKey))
                    Spacer()
                    Button { moveSurface(side, by: -1) } label: { Image(systemName: "chevron.up") }
                        .buttonStyle(.borderless)
                    Button { moveSurface(side, by: 1) } label: { Image(systemName: "chevron.down") }
                        .buttonStyle(.borderless)
                }
            }
        } header: {
            Text("settings.surfaceOrder")
        } footer: {
            Text("settings.surfaceOrder.hint")
        }
    }

    private var displaySection: some View {
        Section {
            Picker("settings.display", selection: $settings.prefs.surfaceDisplay) {
                ForEach(SurfaceDisplay.allCases) { display in
                    Text(LocalizedStringKey(display.titleKey)).tag(display)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("settings.display")
        } footer: {
            Text("settings.display.hint")
        }
    }

    private var remindersSection: some View {
        Section {
            Toggle("settings.reminders", isOn: $settings.prefs.reminders.enabled)
            if settings.prefs.reminders.enabled {
                Toggle("reminder.morning", isOn: $settings.prefs.reminders.morningOn)
                if settings.prefs.reminders.morningOn {
                    DatePicker("reminder.time", selection: timeBinding(\.morningMinutes),
                               displayedComponents: .hourAndMinute)
                }
                Toggle("reminder.evening", isOn: $settings.prefs.reminders.eveningOn)
                if settings.prefs.reminders.eveningOn {
                    DatePicker("reminder.time", selection: timeBinding(\.eveningMinutes),
                               displayedComponents: .hourAndMinute)
                }
            }
        } header: {
            Text("settings.remindersTitle")
        } footer: {
            Text("settings.reminders.hint")
        }
    }

    private func timeBinding(_ keyPath: WritableKeyPath<ReminderConfig, Int>) -> Binding<Date> {
        Binding(
            get: {
                let m = settings.prefs.reminders[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings.prefs.reminders[keyPath: keyPath] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }

    private var feedbackSection: some View {
        Section {
            Toggle("settings.sound", isOn: $settings.prefs.soundEnabled)
            Toggle("settings.voice", isOn: $settings.prefs.voiceEnabled)
            Stepper(value: $settings.prefs.countdownSeconds, in: 0...10) {
                HStack {
                    Text("settings.countdown")
                    Spacer()
                    if settings.prefs.countdownSeconds == 0 {
                        Text("settings.none").foregroundStyle(.secondary)
                    } else {
                        Text(verbatim: "\(settings.prefs.countdownSeconds) s")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            Toggle("settings.haptics", isOn: $settings.prefs.hapticsEnabled)
            Toggle("settings.keepScreenOn", isOn: $settings.prefs.keepScreenOn)
            if PiPManager.isSupported {
                Toggle("settings.autoPiP", isOn: $settings.prefs.autoPiP)
            }
        } header: {
            Text("settings.feedback")
        }
    }

    private var healthSection: some View {
        Section {
            Toggle("settings.health", isOn: $settings.prefs.saveToHealth)
        } header: {
            Text("settings.healthTitle")
        } footer: {
            Text("settings.health.hint")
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

    private func surfaceBinding(_ side: Side) -> Binding<Int> {
        Binding(
            get: { settings.prefs.seconds(for: side) },
            set: { settings.prefs.surfaceSeconds[side.rawValue] = $0 }
        )
    }

    private func zoneBinding(_ region: Region) -> Binding<Int> {
        Binding(
            get: { settings.prefs.zoneSeconds[region.rawValue] ?? Preferences.defaultSurfaceSeconds },
            set: { settings.prefs.zoneSeconds[region.rawValue] = $0 }
        )
    }

    private func moveRegion(_ region: Region, by delta: Int) {
        var order = settings.prefs.orderedRegions()
        guard let i = order.firstIndex(of: region), order.indices.contains(i + delta) else { return }
        order.swapAt(i, i + delta)
        let hidden = settings.prefs.fixedOrder.filter { !order.contains($0) }
        settings.prefs.fixedOrder = order + hidden
    }

    private func moveSurface(_ side: Side, by delta: Int) {
        var order = settings.prefs.orderedSurfaces()
        guard let i = order.firstIndex(of: side), order.indices.contains(i + delta) else { return }
        order.swapAt(i, i + delta)
        settings.prefs.surfaceOrder = order
    }
}
