import ActivityKit
import Foundation

/// Datos de la Live Activity (pantalla de bloqueo e isla dinámica) durante un cepillado.
struct BrushActivityAttributes: ActivityAttributes {
    struct Surface: Codable, Hashable {
        var name: String
        /// 0 pendiente, 1 actual, 2 hecha.
        var status: Int
    }

    struct ContentState: Codable, Hashable {
        /// Zona y cara actuales, ya traducidas.
        var label: String
        var areaIndex: Int
        var areaCount: Int
        /// Instante en que acaba todo el cepillado (la cuenta atrás sigue sola aunque la app duerma).
        var end: Date
        var paused: Bool
        /// Segundos totales que faltan (se muestra en pausa).
        var remaining: Double
        var kicker: String
        var title: String
        var side: String
        var surfaces: [Surface]
        var next: String
        var areaEnd: Date
        var areaRemaining: Double
        var totalStart: Date
        var progress: Double
    }

    var title: String
}
