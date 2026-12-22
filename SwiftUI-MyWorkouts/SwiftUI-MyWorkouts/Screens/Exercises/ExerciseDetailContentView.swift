import SharedKit
import SwiftUI

/// Детали упражнения «По центру» (design D2, паритет `ExerciseDetailContent`):
/// делегирование общему `DetailContentView` — headline без доп. веса,
/// мета дефолтным body, комментарий в тональном блоке 16h/12v (только
/// при наличии — пустой комментарий слот не резервирует).
struct ExerciseDetailContentView: View {
    let exercise: Exercise

    /// Локализованный тип измерения (`exercise_measured_by_*`).
    /// Kotlin-enum бриджится как класс (SharedKitKotlinEnum) — switch
    /// недопустим, сравнение по identity (прецедент ExerciseCreateScreen).
    private var measuredByText: String {
        exercise.measuredBy === ExerciseMeasuredBy.time
            ? String(localized: .exerciseMeasuredByTime)
            : String(localized: .exerciseMeasuredByReps)
    }

    var body: some View {
        DetailContentView(
            iconNumber: exercise.iconNumber.map { Int($0.intValue) },
            title: exercise.name,
            headline: CategoryLabels.categoryLabel(exercise.category),
            headlineFontWeight: nil,
            meta: measuredByText,
            comment: exercise.comment,
            commentPadding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        )
    }
}
