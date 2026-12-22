import SharedKit
import SwiftUI

// MARK: - Строка каталога упражнений (паритет ExerciseListItemRow.kt)

/// Строка каталога: иконка упражнения + название + лейбл типа измерения,
/// комментарий ниже при наличии. Иконка — по общим правилам
/// `ExerciseIconView` (exercise-icon-display): `nil`/неизвестный номер —
/// ничего не рисуется, место не резервируется; лейбл типа измерения — у
/// правого края (название сохраняет приоритет ширины через Spacer).
///
/// Свайпы вместо long-press меню (design D3): состав и условия — общие
/// `CatalogSwipeRow` (Components/CatalogSwipeRow.swift).
/// Колбэки — optional с nil-дефолтом: архивные списки переиспользуют строку
/// без свайпов (design Non-Goals), ребро подключается только при непустом
/// составе — пустой `.swipeActions` дал бы «пустой» жест. Подсветка строки
/// при действии (паритет `isSelected`) не переносится (visual-only).
struct ExerciseListItemRow: View {
    let exercise: Exercise
    /// nil-колбэки — свайпы не подключены (переиспользование в «Архиве»).
    var onEdit: ((Exercise) -> Void)?
    var onArchive: ((Exercise) -> Void)?
    var onDelete: ((Exercise) -> Void)?
    /// Тап по строке — открытие деталей упражнения; `nil` — строка
    /// некликабельна (переиспользование в «Архиве», tasks.md 3.4).
    var onOpenExercise: (() -> Void)?
    /// Строка — единственный активный элемент каталога: скрывает
    /// «Удалить» и «Архивировать» (вычисляет родитель, паритет isLastActive).
    var isLastActive = false

    var body: some View {
        CatalogSwipeRow(
            item: exercise,
            isCustom: exercise.isCustom,
            isLastActive: isLastActive,
            onEdit: onEdit,
            onArchive: onArchive,
            onDelete: onDelete,
            archiveTitle: String(localized: .exerciseListMenuArchive)
        ) {
            if let onOpenExercise {
                // Тап — trait «кнопка»: onTapGesture сам не выставляет
                // активируемого действия, VoiceOver иначе не открывает
                // просмотр двойным нажатием.
                rowView
                    .onTapGesture(perform: onOpenExercise)
                    .accessibilityAddTraits(.isButton)
            } else {
                rowView
            }
        }
    }

    /// Локализованный лейбл типа измерения (паритет when по
    /// ExerciseMeasuredBy; значений два — REPS/TIME).
    private var measuredByLabel: String {
        if exercise.measuredBy === ExerciseMeasuredBy.reps {
            return String(localized: .exerciseMeasuredByReps)
        }
        return String(localized: .exerciseMeasuredByTime)
    }
}

// MARK: - Фрагменты верстки

private extension ExerciseListItemRow {
    var rowView: some View {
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
}
