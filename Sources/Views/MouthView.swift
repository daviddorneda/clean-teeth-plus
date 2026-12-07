import SwiftUI

/// Sector de anillo (un "trozo de donut").
struct AnnularWedge: Shape {
    var start: Angle
    var end: Angle
    var innerRatio: CGFloat
    var outerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.addArc(center: center, radius: radius * outerRatio,
                    startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: radius * innerRatio,
                    startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Boca vista "como en un espejo": la derecha del usuario queda a la izquierda de la pantalla.
/// Cada cuadrante tiene dos bandas: la exterior (cara de fuera) y la interior (cara de dentro).
struct MouthView: View {
    enum BandState { case pending, active, done }

    let plan: BrushPlan
    let index: Int
    let finished: Bool
    let showFront: Bool

    // Ángulos en grados; 0° = derecha y crecen en sentido horario (pantalla).
    private static let angles: [Region: (start: Double, end: Double)] = [
        .upperRight: (180, 270),
        .upperLeft: (270, 360),
        .lowerLeft: (0, 90),
        .lowerRight: (90, 180)
    ]
    private static let gap = 2.5

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(Region.quadrants) { region in
                    if let a = Self.angles[region] {
                        band(region, .outside, a, inner: 0.70, outer: 1.0)
                        band(region, .inside, a, inner: 0.42, outer: 0.67)
                    }
                }
                if showFront { front(size: size) }
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func band(_ region: Region, _ side: Side,
                      _ angle: (start: Double, end: Double),
                      inner: CGFloat, outer: CGFloat) -> some View {
        AnnularWedge(start: .degrees(angle.start + Self.gap),
                     end: .degrees(angle.end - Self.gap),
                     innerRatio: inner, outerRatio: outer)
            .fill(color(for: state(region, side)))
    }

    private func front(size: CGFloat) -> some View {
        VStack(spacing: size * 0.02) {
            RoundedRectangle(cornerRadius: size * 0.03)
                .fill(color(for: regionState(.frontUpper)))
                .frame(width: size * 0.22, height: size * 0.08)
            RoundedRectangle(cornerRadius: size * 0.03)
                .fill(color(for: regionState(.frontLower)))
                .frame(width: size * 0.22, height: size * 0.08)
        }
    }

    private func state(_ region: Region, _ side: Side) -> BandState {
        guard let i = plan.areas.firstIndex(where: { $0.region == region && $0.side == side }) else {
            return .pending
        }
        if finished || i < index { return .done }
        return i == index ? .active : .pending
    }

    private func regionState(_ region: Region) -> BandState {
        let states = Side.allCases.map { state(region, $0) }
        if states.contains(.active) { return .active }
        if states.allSatisfy({ $0 == .done }) { return .done }
        return .pending
    }

    private func color(for state: BandState) -> Color {
        switch state {
        case .pending: return Color.secondary.opacity(0.2)
        case .active: return Color.accentColor
        case .done: return Color.green.opacity(0.55)
        }
    }
}
