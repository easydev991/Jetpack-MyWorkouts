import SharedKit
import SwiftUI

// MARK: - Строка каталога упражнений (паритет ExerciseListItemRow.kt)

/// Строка каталога: иконка упражнения + название + лейбл типа измерения,
/// комментарий ниже при наличии. Иконка — по общим правилам
/// `ExerciseIconView` (exercise-icon-display): `nil`/неизвестный номер —
/// ничего не рисуется, место не резервируется; лейбл типа измерения — у
/// правого края (название сохраняет приоритет ширины через Spacer).
///
/// Подсветка строки при открытом контекстном меню (паритет `isSelected` +
/// `surfaceVariant`) не переносится: iOS `.contextMenu` не даёт колбэк
/// открытия меню — отклонение от Android-оригинала зафиксировано в пакете
/// (interop-гэп, visual-only).
struct ExerciseListItemRow: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                ExerciseIconView(iconNumber: exercise.iconNumber.map { Int($0.intValue) })
                    .padding(.trailing, 8)
                Text(exercise.name)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer(minLength: 12)
                Text(measuredByLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .padding(.leading, 12)
            }
            if let comment = exercise.comment, !comment.isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Локализованный лейбл типа измерения (паритет when по
    /// ExerciseMeasuredBy; значений два — REPS/TIME).
    private var measuredByLabel: String {
        if exercise.measuredBy === ExerciseMeasuredBy.reps {
            return String(localized: "exercise_measured_by_reps")
        }
        return String(localized: "exercise_measured_by_time")
    }
}
