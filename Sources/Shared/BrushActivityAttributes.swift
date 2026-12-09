import ActivityKit
import Foundation

/// Datos de la Live Activity (pantalla de bloqueo e isla dinámica) durante un cepillado.
struct BrushActivityAttributes: ActivityAttributes {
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
    }

    var title: String
}
