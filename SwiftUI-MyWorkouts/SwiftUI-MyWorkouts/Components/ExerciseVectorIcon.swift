import SwiftUI

/// 72×72 в размер вью, заливка каждого контура своим цветом темы.
struct ExerciseVectorIcon: View {
    let record: ExerciseIcons.Record
    var size: CGFloat = 24
    var isDark: Bool

    var body: some View {
        Canvas { context, canvasSize in
            let scale = min(canvasSize.width, canvasSize.height) / 72
            guard scale > 0 else { return }
            context.scaleBy(x: scale, y: scale)
            for pathRecord in record.paths {
                let color = Color(hex: isDark ? pathRecord.darkHex : pathRecord.lightHex)
                context.fill(SVGPath.path(pathRecord.data), with: .color(color))
            }
        }
        .frame(width: size, height: size)
    }
}
