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

/// Anillo de progreso: aro exterior con el avance total y, dentro, un segmento por zona.
/// El contenido del centro lo pone quien lo usa (el contador de segundos).
struct BrushRing<Center: View>: View {
    let plan: BrushPlan
    let index: Int
    let areaProgress: Double
    let overallProgress: Double
    let started: Bool
    let finished: Bool
    let center: Center

    init(plan: BrushPlan, index: Int, areaProgress: Double, overallProgress: Double,
         started: Bool, finished: Bool, @ViewBuilder center: () -> Center) {
        self.plan = plan
        self.index = index
        self.areaProgress = areaProgress
        self.overallProgress = overallProgress
        self.started = started
        self.finished = finished
        self.center = center()
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let lineWidth = size * 0.045
            ZStack {
                // Aro exterior: pista y progreso total.
                Circle()
                    .inset(by: lineWidth / 2)
                    .stroke(LinearGradient(colors: [Palette.mint.opacity(0.28), Palette.blue.opacity(0.28)],
                                           startPoint: .top, endPoint: .bottom),
                            lineWidth: lineWidth)
                Circle()
                    .inset(by: lineWidth / 2)
                    .trim(from: 0, to: overallProgress)
                    .rotation(.degrees(-90))
                    .stroke(LinearGradient(colors: [Palette.mint, Palette.blue],
                                           startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Un segmento por zona.
                ForEach(Array(plan.areas.enumerated()), id: \.element.id) { item in
                    segment(item.offset)
                }

                center
                    .frame(width: size * 0.52, height: size * 0.52)
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Segmentos

    private func angles(_ i: Int) -> (start: Double, end: Double) {
        let n = Double(max(plan.areas.count, 1))
        let span = 360 / n
        let gap = n > 12 ? 2.5 : (n > 8 ? 3.0 : 4.5)
        let start = -90 + Double(i) * span + gap / 2
        return (start, start + span - gap)
    }

    private func segment(_ i: Int) -> some View {
        let a = angles(i)
        let isActive = started && !finished && i == index
        let isDone = finished || (started && i < index)
        return ZStack {
            AnnularWedge(start: .degrees(a.start), end: .degrees(a.end), innerRatio: 0.62, outerRatio: 0.84)
                .fill(isDone ? Palette.teal.opacity(0.55) : Palette.teal.opacity(0.13))
            if isActive {
                AnnularWedge(start: .degrees(a.start),
                             end: .degrees(a.start + (a.end - a.start) * max(0.02, areaProgress)),
                             innerRatio: 0.62, outerRatio: 0.84)
                    .fill(Palette.teal)
            }
        }
    }
}
