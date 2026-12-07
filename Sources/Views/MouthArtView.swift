import SwiftUI

/// Boca ilustrada (sin fondo). Los dientes vienen de `MouthArtData`, generado por
/// `tools/make_mouth_art.py`. Mientras dura una zona, sus dientes se iluminan uno a uno.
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

    var body: some View {
        Canvas { context, size in
            let art = MouthArtData.size
            let scale = min(size.width / art.width, size.height / art.height)
            let ox = (size.width - art.width * scale) / 2
            let oy = (size.height - art.height * scale) / 2

            func map(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * scale, y: oy + p.y * scale) }
            func path(_ points: [CGPoint], closed: Bool) -> Path {
                var path = Path()
                guard let first = points.first else { return path }
                path.move(to: map(first))
                for p in points.dropFirst() { path.addLine(to: map(p)) }
                if closed { path.closeSubpath() }
                return path
            }

            let ranks = sweepRanks()
            let ink = Color(white: 0.10)
            for tooth in MouthArtData.teeth {
                let state = self.state(of: tooth, ranks: ranks)
                let outline = path(tooth.outline, closed: true)
                context.fill(outline, with: .color(fill(for: state)))

                if !tooth.occlusal.isEmpty {
                    let patch = path(tooth.occlusal, closed: true)
                    context.fill(patch, with: .color(state == .idle ? Color(white: 0.93) : Color.white.opacity(0.30)))
                    context.stroke(patch, with: .color(Color(white: 0.55)),
                                   style: StrokeStyle(lineWidth: max(0.5, scale * 1.2), lineJoin: .round))
                }
                for line in tooth.details {
                    context.stroke(path(line, closed: false), with: .color(Color(white: 0.5)),
                                   style: StrokeStyle(lineWidth: max(0.5, scale * 1.4), lineCap: .round))
                }
                context.stroke(outline, with: .color(ink),
                               style: StrokeStyle(lineWidth: max(1.0, scale * 2.6), lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Colores

    private func fill(for state: ToothState) -> Color {
        switch state {
        case .idle: return .white
        case .partial: return Palette.tealPartial
        case .active: return Palette.teal
        case .done: return Palette.tealDone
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
