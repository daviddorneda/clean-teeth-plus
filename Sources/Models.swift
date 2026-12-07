import SwiftUI

// MARK: - Método, zonas y lados

enum BrushMethod: String, CaseIterable, Identifiable, Codable {
    case quadrants
    case frontAndMolars

    var id: String { rawValue }
    var titleKey: String { "method." + rawValue }
}

enum Region: String, CaseIterable, Identifiable, Codable {
    case upperRight, upperLeft, lowerLeft, lowerRight, frontUpper, frontLower

    var id: String { rawValue }
    var titleKey: String { "region." + rawValue }

    static let quadrants: [Region] = [.upperRight, .upperLeft, .lowerLeft, .lowerRight]
}

enum Side: String, CaseIterable, Codable {
    case outside, inside

    var titleKey: String { "side." + rawValue }
}

enum OrderMode: String, CaseIterable, Identifiable, Codable {
    case random, fixed

    var id: String { rawValue }
    var titleKey: String { "order." + rawValue }
}

enum Appearance: String, CaseIterable, Identifiable, Codable {
    case system, light, dark

    var id: String { rawValue }
    var titleKey: String { "appearance." + rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Plan de cepillado

struct BrushArea: Identifiable, Equatable {
    let region: Region
    let side: Side
    let seconds: Int

    var id: String { region.rawValue + "." + side.rawValue }
}

struct BrushPlan: Equatable {
    let areas: [BrushArea]
    let method: BrushMethod

    var totalSeconds: Int { areas.reduce(0) { $0 + $1.seconds } }

    static let empty = BrushPlan(areas: [], method: .quadrants)
}

enum TimeFormat {
    static func clock(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Preferencias

struct Preferences: Codable, Equatable {
    var method: BrushMethod = .quadrants
    /// Segundos por lado (exterior o interior) cuando una zona no tiene tiempo propio.
    var defaultSeconds: Int = 30
    /// Tiempo propio por zona, indexado por `Region.rawValue`.
    var zoneSeconds: [String: Int] = [:]
    var orderMode: OrderMode = .random
    var fixedOrder: [Region] = [.frontUpper, .frontLower, .upperRight, .upperLeft, .lowerLeft, .lowerRight]
    var soundEnabled: Bool = true
    var hapticsEnabled: Bool = true
    var keepScreenOn: Bool = true
    var appearance: Appearance = .system

    init() {}

    // Decodificación tolerante: si añadimos ajustes nuevos en el futuro,
    // los datos guardados antiguos siguen cargando sin perder nada.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        method = try c.decodeIfPresent(BrushMethod.self, forKey: .method) ?? d.method
        defaultSeconds = try c.decodeIfPresent(Int.self, forKey: .defaultSeconds) ?? d.defaultSeconds
        zoneSeconds = try c.decodeIfPresent([String: Int].self, forKey: .zoneSeconds) ?? d.zoneSeconds
        orderMode = try c.decodeIfPresent(OrderMode.self, forKey: .orderMode) ?? d.orderMode
        fixedOrder = try c.decodeIfPresent([Region].self, forKey: .fixedOrder) ?? d.fixedOrder
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? d.soundEnabled
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? d.hapticsEnabled
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? d.keepScreenOn
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? d.appearance
    }

    /// Zonas que participan según el método elegido.
    var visibleRegions: [Region] {
        method == .quadrants ? Region.quadrants : Region.allCases
    }

    /// Segundos por lado para una zona (valor propio o el general).
    func seconds(for region: Region) -> Int {
        max(5, zoneSeconds[region.rawValue] ?? defaultSeconds)
    }

    /// Orden fijo del usuario, restringido a las zonas visibles y siempre completo.
    func orderedRegions() -> [Region] {
        let visible = visibleRegions
        let known = fixedOrder.filter { visible.contains($0) }
        let missing = visible.filter { !known.contains($0) }
        return known + missing
    }

    func makePlan() -> BrushPlan {
        let regions: [Region]
        switch orderMode {
        case .random: regions = visibleRegions.shuffled()
        case .fixed: regions = orderedRegions()
        }
        let areas = regions.flatMap { region in
            Side.allCases.map { side in
                BrushArea(region: region, side: side, seconds: seconds(for: region))
            }
        }
        return BrushPlan(areas: areas, method: method)
    }

    var totalSeconds: Int {
        visibleRegions.reduce(0) { $0 + seconds(for: $1) * Side.allCases.count }
    }
}
