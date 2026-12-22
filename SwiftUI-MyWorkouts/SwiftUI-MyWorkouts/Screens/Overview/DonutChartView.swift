import SwiftUI

/// Донат: секторы без зазоров, начиная с 12 часов; центр пустой
/// (паритет DonutChart, Canvas-рисование).
struct DonutChartView: View {
    struct Slice: Equatable {
        let color: Color
        let sets: Int32
    }

    let slices: [Slice]
    var diameter: CGFloat = 200

    var body: some View {
        Canvas { context, canvasSize in
            let totalSets = max(slices.reduce(Int32(0)) { $0 + $1.sets }, 1)
            let stroke = CGFloat(24)
            let radius = min(canvasSize.width, canvasSize.height) / 2 - stroke / 2
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            var startAngle = -90.0
            for slice in slices {
                let sweep = Double(slice.sets) / Double(totalSets) * 360
                var path = Path()
                path.addArc(
                    center: center,
                    radius: radius,
                    startAngle: .degrees(startAngle),
                    endAngle: .degrees(startAngle + sweep),
                    clockwise: false
                )
                context.stroke(path, with: .color(slice.color), lineWidth: stroke)
                startAngle += sweep
            }
        }
        .frame(width: diameter, height: diameter)
    }
}
