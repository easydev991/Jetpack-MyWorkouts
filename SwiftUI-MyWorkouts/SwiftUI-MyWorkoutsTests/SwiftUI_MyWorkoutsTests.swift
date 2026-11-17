import SharedKit
import Testing

/// Пинг публичного API ядра `:shared` (SharedKit) из Swift —
/// tasks.md 1.1 (design D1/D6). Реальный пинг БД через
/// `WorkoutDatabaseFactory.createInMemory` — задача 2.2 (после 2.1).
struct SwiftUI_MyWorkoutsTests {
    /// Шаблон стандартных упражнений — 13 позиций (паритет
    /// контракт-теста `StandardExercisesTemplateTest` на Android).
    @Test("Шаблон стандартных упражнений содержит 13 позиций")
    func standardExercisesTemplateHas13Positions() {
        #expect(
            StandardExercisesTemplateKt.standardExercisesTemplate.count == 13,
            "Контракт стандартного набора — 13 позиций"
        )
    }
}
