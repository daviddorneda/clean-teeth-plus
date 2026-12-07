import SwiftUI

/// Boca ilustrada (sin fondo). Las líneas son un PNG con transparencia (se tiñe de negro o blanco
/// según el modo) y los polígonos de los dientes vienen de `MouthArtData`, generado por
/// `tools/extract_mouth_art.py` a partir de tools/source/mouth_light.jpg.
///
/// Se ilumina la ZONA entera (un cuadrante o los frontales) mientras dura. Según `display`,
/// la cara que toca se indica con un mini diagrama, solo con texto, o con bandas en los dientes.
struct MouthArtView: View {
    let plan: BrushPlan
    let index: Int
    let finished: Bool
    /// Falso en reposo: ninguna zona iluminada.
    let highlight: Bool
    let display: SurfaceDisplay

    private enum ZoneState { case idle, active, done }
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

            let area = self.activeArea
            let glow = StrokeStyle(lineWidth: max(2, scale * 7), lineJoin: .round)

            // Zonas iluminadas, por debajo del dibujo.
            for tooth in MouthArtData.teeth {
                let zone = self.zoneState(self.region(of: tooth))
                guard zone != .idle else { continue }
                let whole = polygon(tooth.outline)

                if zone == .done {
                    context.fill(whole, with: .color(Palette.teal.opacity(0.22)))
                    continue
                }

                if self.display == .split, let side = area?.side {
                    // Zona en tono suave y, encima, la cara que toca.
                    context.fill(whole, with: .color(Palette.teal.opacity(0.14)))
                    if tooth.arch == 1 {
                        if let band = self.band(of: tooth, side: side) {
                            context.fill(polygon(band), with: .color(Palette.teal.opacity(0.80)))
                        }
                    } else if side == .outside {
                        // En la arcada superior solo se ve la cara de fuera.
                        context.fill(whole, with: .color(Palette.teal.opacity(0.60)))
                    } else {
                        // Cara que no se ve en el dibujo: contorno discontinuo.
                        context.stroke(whole, with: .color(Palette.teal.opacity(0.9)),
                                       style: StrokeStyle(lineWidth: max(2, scale * 5), lineJoin: .round, dash: [6, 5]))
                    }
                } else {
                    context.fill(whole, with: .color(Palette.teal.opacity(0.50)))
                    context.stroke(whole, with: .color(Palette.teal.opacity(0.85)), style: glow)
                }
            }

            // Dibujo de líneas, teñido según el modo claro u oscuro.
            var lines = context.resolve(Image("MouthLines").renderingMode(.template))
            lines.shading = .color(self.colorScheme == .dark ? Color.white : Color.black)
            context.draw(lines, in: rect)

            // Mini diagrama de la cara actual, en el hueco central de la boca.
            if self.display == .diagram, let area {
                self.drawDiagram(&context, area: area, rect: rect, scale: scale)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Estado

    private var activeArea: BrushArea? {
        guard highlight, !finished, plan.areas.indices.contains(index) else { return nil }
        return plan.areas[index]
    }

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

    private func isFront(_ tooth: Tooth) -> Bool {
        plan.method == .frontAndMolars && tooth.index < 3
    }

    /// Una zona está activa desde su primera cara hasta su última, y hecha después.
    private func zoneState(_ region: Region) -> ZoneState {
        guard highlight else { return .idle }
        let indices = plan.areas.indices.filter { plan.areas[$0].region == region }
        guard let first = indices.first, let last = indices.last else { return .idle }
        if finished || index > last { return .done }
        return index >= first ? .active : .idle
    }

    /// Banda de un diente inferior que corresponde a la cara actual.
    private func band(of tooth: Tooth, side: Side) -> [CGPoint]? {
        if isFront(tooth) {
            guard tooth.bands2.count == 2 else { return nil }
            switch side {
            case .outside: return tooth.bands2[0]
            case .inside: return tooth.bands2[1]
            case .chewing: return nil
            }
        }
        guard tooth.bands3.count == 3 else { return nil }
        switch side {
        case .outside: return tooth.bands3[0]
        case .chewing: return tooth.bands3[1]
        case .inside: return tooth.bands3[2]
        }
    }

    // MARK: Mini diagrama

    /// Un diente de perfil: pared exterior a la izquierda, pared interior a la derecha y
    /// la cara de masticación arriba (en los superiores se voltea). Marca la cara actual.
    private func drawDiagram(_ context: inout GraphicsContext, area: BrushArea, rect: CGRect, scale: CGFloat) {
        let side = min(max(MouthArtData.openingRadius * scale * 1.2, 56), 130)
        let origin = CGPoint(x: rect.minX + MouthArtData.opening.x * scale - side / 2,
                             y: rect.minY + MouthArtData.opening.y * scale - side / 2)
        let upper = area.region.isUpper
        let ink: Color = colorScheme == .dark ? .white : .black
        let lineWidth = side * 0.035

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * side / 100, y: origin.y + (upper ? 100 - y : y) * side / 100)
        }

        var crown = Path()
        crown.move(to: pt(22, 72))
        crown.addLine(to: pt(22, 38))
        crown.addQuadCurve(to: pt(34, 28), control: pt(22, 28))
        crown.addLine(to: pt(42, 36))
        crown.addLine(to: pt(50, 28))
        crown.addLine(to: pt(58, 36))
        crown.addLine(to: pt(66, 28))
        crown.addQuadCurve(to: pt(78, 38), control: pt(78, 28))
        crown.addLine(to: pt(78, 72))
        crown.closeSubpath()

        var roots = Path()
        roots.move(to: pt(28, 72)); roots.addLine(to: pt(34, 98)); roots.addLine(to: pt(46, 72))
        roots.move(to: pt(54, 72)); roots.addLine(to: pt(66, 98)); roots.addLine(to: pt(72, 72))

        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        context.stroke(crown, with: .color(ink.opacity(0.85)), style: style)
        context.stroke(roots, with: .color(ink.opacity(0.85)), style: style)

        func surface(_ s: Side) -> Path {
            var p = Path()
            switch s {
            case .outside:
                p.move(to: pt(14, 72)); p.addLine(to: pt(14, 40))
                p.addQuadCurve(to: pt(30, 20), control: pt(14, 22))
            case .inside:
                p.move(to: pt(86, 72)); p.addLine(to: pt(86, 40))
                p.addQuadCurve(to: pt(70, 20), control: pt(86, 22))
            case .chewing:
                p.move(to: pt(22, 30)); p.addLine(to: pt(34, 20)); p.addLine(to: pt(42, 28))
                p.addLine(to: pt(50, 20)); p.addLine(to: pt(58, 28)); p.addLine(to: pt(66, 20))
                p.addLine(to: pt(78, 30))
            }
            return p
        }

        for s in Side.allCases {
            let active = s == area.side
            context.stroke(surface(s),
                           with: .color(active ? Palette.teal : ink.opacity(0.22)),
                           style: StrokeStyle(lineWidth: active ? lineWidth * 2.4 : lineWidth * 0.8,
                                              lineCap: .round, lineJoin: .round))
        }
    }
}
