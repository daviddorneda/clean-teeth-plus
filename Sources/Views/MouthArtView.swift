import SwiftUI

/// Boca ilustrada (sin fondo). Los dientes vienen de `MouthArtData`, generado por
/// `tools/extract_mouth_art.py` a partir de tools/source/mouth_light.jpg. Mientras dura una zona, sus dientes se iluminan uno a uno.
struct MouthArtView: View {
    let plan: BrushPlan
    let index: Int
    /// Avance (0...1) dentro de la zona activa.
    let areaProgress: Double
    let finished: Bool
    /// Falso en reposo: todos los dientes en blanco.
    let highlight: Bool

    private enum ToothState { case idle, partial, active, done }
    private typealias Tooth = MouthArtData.Tooth

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let art = MouthArtData.size
            let scale = min(size.width / art.width, size.height / art.height)
            let rect = CGRect(x: (size.width - art.width * scale) / 2,
                              y: (size.height - art.height * scale) / 2,
                              width: art.width * scale,
                              height: art.height * scale)

            func polygon(_ points: [CGPoint]) -> Path {
                var path = Path()
                guard let first = points.first else { return path }
                path.move(to: CGPoint(x: rect.minX + first.x * scale, y: rect.minY + first.y * scale))
                for p in points.dropFirst() {
                    path.addLine(to: CGPoint(x: rect.minX + p.x * scale, y: rect.minY + p.y * scale))
                }
                path.closeSubpath()
                return path
            }

            // 1) Zonas iluminadas, por debajo del dibujo.
            let ranks = sweepRanks()
            for tooth in MouthArtData.teeth {
                let state = self.state(of: tooth, ranks: ranks)
                guard state != .idle else { continue }
                let shape = polygon(tooth.outline)
                context.fill(shape, with: .color(fillColor(for: state)))
                if state == .active {
                    context.stroke(shape, with: .color(Palette.teal.opacity(0.85)),
                                   style: StrokeStyle(lineWidth: max(2, scale * 7), lineJoin: .round))
                }
            }

            // 2) Dibujo de líneas, teñido según el modo claro/oscuro.
            var lines = context.resolve(Image("MouthLines").renderingMode(.template))
            lines.shading = .color(colorScheme == .dark ? Color.white : Color.black)
            context.draw(lines, in: rect)
        }
        .accessibilityHidden(true)
    }

    // MARK: Colores

    private func fillColor(for state: ToothState) -> Color {
        switch state {
        case .idle: return .clear
        case .partial: return Palette.teal.opacity(0.14)
        case .active: return Palette.teal.opacity(0.60)
        case .done: return Palette.teal.opacity(0.28)
        }
    }

    // MARK: Qué diente va con qué zona

    private func region(of tooth: Tooth) -> Region {
        if plan.method == .frontAndMolars && tooth.index < 3 {
            return tooth.arch == 0 ? .frontUpper : .frontLower
        }
        switch (tooth.arch, tooth.flank) {
        case (0, 0): return .upperRight
        case (0, 1): return .upperLeft
        case (1, 1): return .lowerLeft
        default: return .lowerRight
        }
    }

    private func key(of tooth: Tooth) -> Int { tooth.arch * 100 + tooth.flank * 10 + tooth.index }

    /// Orden en que se iluminan los dientes de cada zona: de delante hacia atrás
    /// (y en los frontales, de derecha a izquierda).
    private func sweepRanks() -> [Int: (rank: Int, count: Int)] {
        var groups: [Region: [Tooth]] = [:]
        for tooth in MouthArtData.teeth { groups[region(of: tooth), default: []].append(tooth) }

        var result: [Int: (rank: Int, count: Int)] = [:]
        for (region, teeth) in groups {
            let isFront = region == .frontUpper || region == .frontLower
            let ordered = teeth.sorted { a, b in
                func order(_ t: Tooth) -> Int {
                    isFront ? (t.flank == 0 ? 10 - t.index : 11 + t.index) : t.index
                }
                return order(a) < order(b)
            }
            for (i, tooth) in ordered.enumerated() { result[key(of: tooth)] = (i, ordered.count) }
        }
        return result
    }

    private func state(of tooth: Tooth, ranks: [Int: (rank: Int, count: Int)]) -> ToothState {
        guard highlight else { return .idle }
        let r = region(of: tooth)
        guard let outsideIndex = plan.areas.firstIndex(where: { $0.region == r && $0.side == .outside }) else {
            return .idle
        }
        let insideIndex = plan.areas.firstIndex(where: { $0.region == r && $0.side == .inside })
        let last = insideIndex ?? outsideIndex

        if finished || index > last { return .done }

        let reached: Bool = {
            guard let info = ranks[key(of: tooth)] else { return false }
            return areaProgress * Double(info.count) > Double(info.rank)
        }()

        if index == outsideIndex { return reached ? .active : .idle }
        if index == insideIndex { return reached ? .active : .partial }
        return .idle
    }
}
