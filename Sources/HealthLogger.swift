import HealthKit

/// Un cepillado leído de Salud.
struct BrushRecord: Identifiable {
    let id: UUID
    let start: Date
    let end: Date
    /// Método guardado por esta app (nil si el registro viene de otra fuente).
    let method: String?
    let ownedByApp: Bool

    var seconds: Int { max(0, Int(end.timeIntervalSince(start))) }
}

/// Guarda en Salud cada cepillado COMPLETO como evento de cepillado de dientes y lee
/// de vuelta solo ese tipo (para las estadísticas). Si HealthKit no está disponible
/// (por ejemplo el App ID no tiene la capacidad) o se deniega el permiso, no hace nada.
@MainActor
final class HealthLogger {
    static let shared = HealthLogger()

    private let store = HKHealthStore()
    private let type = HKObjectType.categoryType(forIdentifier: .toothbrushingEvent)

    private enum Key {
        static let method = "CleanTeethMethod"
        static let plan = "CleanTeethPlan"
        static let surfaceOrder = "CleanTeethSurfaceOrder"
        static let zoneOrder = "CleanTeethZoneOrder"
        static let areaCount = "CleanTeethAreaCount"
        static let app = "CleanTeethApp"
    }

    private init() {}

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() && type != nil }

    /// Pide permiso de escritura y de lectura del tipo "cepillado" (iOS solo pregunta una vez).
    func requestAuthorization() async {
        guard isAvailable, let type else { return }
        try? await store.requestAuthorization(toShare: [type], read: [type])
    }

    /// Registra un cepillado completo que acaba ahora, con el detalle del plan en los metadatos.
    func saveCompleted(plan: BrushPlan) async {
        let seconds = plan.totalSeconds
        guard isAvailable, let type, seconds > 0 else { return }
        await requestAuthorization()
        guard store.authorizationStatus(for: type) == .sharingAuthorized else { return }

        var sides: [Side] = []
        var regions: [Region] = []
        for area in plan.areas {
            if !sides.contains(area.side) { sides.append(area.side) }
            if !regions.contains(area.region) { regions.append(area.region) }
        }
        let detail = plan.areas
            .map { "\($0.region.rawValue).\($0.side.rawValue)=\($0.seconds)" }
            .joined(separator: ",")

        let end = Date()
        let sample = HKCategorySample(
            type: type,
            value: HKCategoryValue.notApplicable.rawValue,
            start: end.addingTimeInterval(-TimeInterval(seconds)),
            end: end,
            metadata: [
                Key.app: true,
                Key.method: plan.method.rawValue,
                Key.plan: detail,
                Key.surfaceOrder: sides.map(\.rawValue).joined(separator: ","),
                Key.zoneOrder: regions.map(\.rawValue).joined(separator: ","),
                Key.areaCount: plan.areas.count
            ]
        )
        try? await store.save(sample)
    }

    /// Cepillados de los últimos `days` días, de más reciente a más antiguo.
    func fetchRecords(days: Int) async -> [BrushRecord] {
        guard isAvailable, let type else { return [] }
        await requestAuthorization()
        let since = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        guard let samples = try? await descriptor.result(for: store) else { return [] }
        return samples.map { sample in
            let meta = sample.metadata ?? [:]
            return BrushRecord(id: sample.uuid,
                               start: sample.startDate,
                               end: sample.endDate,
                               method: meta[Key.method] as? String,
                               ownedByApp: (meta[Key.app] as? Bool) == true)
        }
    }
}
