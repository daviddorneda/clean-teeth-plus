import SwiftUI

// MARK: - Método, zonas y caras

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

    var isUpper: Bool {
        switch self {
        case .upperRight, .upperLeft, .frontUpper: return true
        default: return false
        }
    }

    /// Los dientes frontales apenas tienen superficie de masticación: solo fuera y dentro.
    var hasChewing: Bool { self != .frontUpper && self != .frontLower }
}

/// Cara del diente que se cepilla.
enum Side: String, CaseIterable, Codable {
    case outside, inside, chewing

    var titleKey: String { "side." + rawValue }
}

enum OrderMode: String, CaseIterable, Identifiable, Codable {
    case random, fixed

    var id: String { rawValue }
    var titleKey: String { "order." + rawValue }
}

/// Cómo se indica qué cara toca en cada momento.
enum SurfaceDisplay: String, CaseIterable, Identifiable, Codable {
    case diagram   // zona iluminada + mini diagrama de un diente
    case text      // zona iluminada y solo el texto del anillo
    case split     // dientes inferiores divididos en bandas (los superiores, solo texto)

    var id: String { rawValue }
    var titleKey: String { "display." + rawValue }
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
    static let defaultSurfaceSeconds = 10

    var method: BrushMethod = .quadrants
    /// Segundos de cada cara (por `Side.rawValue`). Con 0 esa cara se omite.
    var surfaceSeconds: [String: Int] = [:]
    /// Tiempo propio de una zona (por `Region.rawValue`); si existe, se usa en todas sus caras.
    var zoneSeconds: [String: Int] = [:]
    var orderMode: OrderMode = .random
    var fixedOrder: [Region] = [.frontUpper, .frontLower, .upperRight, .upperLeft, .lowerLeft, .lowerRight]
    /// Orden de las caras dentro de cada zona.
    var surfaceOrder: [Side] = [.outside, .inside, .chewing]
    var surfaceDisplay: SurfaceDisplay = .diagram
    var soundEnabled: Bool = true
    var hapticsEnabled: Bool = true
    var keepScreenOn: Bool = true
    var saveToHealth: Bool = true
    var autoPiP: Bool = true
    var voiceEnabled: Bool = true
    var countdownSeconds: Int = 3
    var reminders = ReminderConfig()
    var appearance: Appearance = .system

    init() {}

    // Decodificación tolerante: los ajustes nuevos toman su valor por defecto
    // y los guardados antiguos siguen cargando sin perder nada.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        method = try c.decodeIfPresent(BrushMethod.self, forKey: .method) ?? d.method
        surfaceSeconds = try c.decodeIfPresent([String: Int].self, forKey: .surfaceSeconds) ?? d.surfaceSeconds
        zoneSeconds = try c.decodeIfPresent([String: Int].self, forKey: .zoneSeconds) ?? d.zoneSeconds
        orderMode = try c.decodeIfPresent(OrderMode.self, forKey: .orderMode) ?? d.orderMode
        fixedOrder = try c.decodeIfPresent([Region].self, forKey: .fixedOrder) ?? d.fixedOrder
        surfaceOrder = try c.decodeIfPresent([Side].self, forKey: .surfaceOrder) ?? d.surfaceOrder
        surfaceDisplay = try c.decodeIfPresent(SurfaceDisplay.self, forKey: .surfaceDisplay) ?? d.surfaceDisplay
        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? d.soundEnabled
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? d.hapticsEnabled
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? d.keepScreenOn
        saveToHealth = try c.decodeIfPresent(Bool.self, forKey: .saveToHealth) ?? d.saveToHealth
        autoPiP = try c.decodeIfPresent(Bool.self, forKey: .autoPiP) ?? d.autoPiP
        voiceEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceEnabled) ?? d.voiceEnabled
        countdownSeconds = try c.decodeIfPresent(Int.self, forKey: .countdownSeconds) ?? d.countdownSeconds
        reminders = try c.decodeIfPresent(ReminderConfig.self, forKey: .reminders) ?? d.reminders
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? d.appearance
    }

    /// Zonas que participan según el método elegido.
    var visibleRegions: [Region] {
        method == .quadrants ? Region.quadrants : Region.allCases
    }

    /// Segundos de una cara (0 = desactivada).
    func seconds(for side: Side) -> Int {
        max(0, surfaceSeconds[side.rawValue] ?? Self.defaultSurfaceSeconds)
    }

    /// Segundos de una cara concreta de una zona (el tiempo propio de la zona manda).
    func seconds(for region: Region, side: Side) -> Int {
        if let own = zoneSeconds[region.rawValue] { return max(5, own) }
        return seconds(for: side)
    }

    /// ¿Se cepilla esa cara en esa zona?
    func includes(_ side: Side, in region: Region) -> Bool {
        seconds(for: side) > 0 && (side != .chewing || region.hasChewing)
    }

    /// Orden fijo de zonas del usuario, restringido a las visibles y siempre completo.
    func orderedRegions() -> [Region] {
        let visible = visibleRegions
        let known = fixedOrder.filter { visible.contains($0) }
        let missing = visible.filter { !known.contains($0) }
        return known + missing
    }

    /// Orden de caras del usuario, sin repetidos y siempre completo.
    func orderedSurfaces() -> [Side] {
        var seen = Set<Side>()
        var result: [Side] = []
        for side in surfaceOrder + Side.allCases where !seen.contains(side) {
            seen.insert(side)
            result.append(side)
        }
        return result
    }

    func makePlan(shuffle: Bool = true) -> BrushPlan {
        let regions: [Region]
        switch orderMode {
        case .random: regions = shuffle ? visibleRegions.shuffled() : visibleRegions
        case .fixed: regions = orderedRegions()
        }
        let surfaces = orderedSurfaces()
        let areas = regions.flatMap { region in
            surfaces.filter { includes($0, in: region) }.map { side in
                BrushArea(region: region, side: side, seconds: seconds(for: region, side: side))
            }
        }
        return BrushPlan(areas: areas, method: method)
    }

    var totalSeconds: Int { makePlan(shuffle: false).totalSeconds }
}
