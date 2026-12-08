import HealthKit

/// Guarda en Salud cada cepillado COMPLETO como evento de cepillado de dientes.
/// Solo escribe: la app nunca lee nada de Salud. Si HealthKit no está disponible
/// (por ejemplo el App ID no tiene la capacidad) o se deniega el permiso, no hace nada.
@MainActor
final class HealthLogger {
    static let shared = HealthLogger()

    private let store = HKHealthStore()
    private let type = HKObjectType.categoryType(forIdentifier: .toothbrushingEvent)

    private init() {}

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() && type != nil }

    /// Pide permiso de escritura (iOS solo pregunta la primera vez).
    func requestAuthorization() async {
        guard isAvailable, let type else { return }
        try? await store.requestAuthorization(toShare: [type], read: [])
    }

    /// Registra un cepillado terminado que acaba ahora y dura `seconds`.
    func saveCompleted(seconds: Int, method: BrushMethod) async {
        guard isAvailable, let type, seconds > 0 else { return }
        await requestAuthorization()
        guard store.authorizationStatus(for: type) == .sharingAuthorized else { return }

        let end = Date()
        let sample = HKCategorySample(
            type: type,
            value: HKCategoryValue.notApplicable.rawValue,
            start: end.addingTimeInterval(-TimeInterval(seconds)),
            end: end,
            metadata: ["CleanTeethMethod": method.rawValue]
        )
        try? await store.save(sample)
    }
}
