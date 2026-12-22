import SwiftUI

extension Color {
    /// ARGB (Int32 — паритет Kotlin `Category.colorArgb`) → SwiftUI Color.
    /// Генерация ARGB-цветов — `Utilities/CategoryColorGenerator.swift`
    /// (пакет 5.1); здесь — только отображение. `nonisolated`: чистая
    /// арифметика без состояния (прецедент CoreOutcome) — иначе MainActor-
    /// изоляция по умолчанию проекта рвёт передачу `Color.init(argb:)` как
    /// функции в не-isolated контексты (`Optional.map` в пикере цвета).
    nonisolated init(argb: Int32) {
        self.init(
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}
