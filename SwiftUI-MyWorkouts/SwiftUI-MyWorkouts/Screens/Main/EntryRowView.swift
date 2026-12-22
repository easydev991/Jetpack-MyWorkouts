import SharedKit
import SwiftUI

// MARK: - Строка списка записей (паритет EntryListItemRow.kt)

/// Переиспользуемая строка списка записей главного экрана
/// (паритет `EntryListItemRow`): «иконка — название — значение» (текст
/// `FontWeight` medium), доп. вес при `weightKg > 0`, комментарий
/// (максимум 2 строки). Иконка упражнения рисуется векторно
/// `ExerciseIconView` (exercise-icon-display): известный номер — иконка
/// перед названием с отступом, `nil`/неизвестный — ничего не рисуется,
/// место не резервируется (тихий fallback паритета Android).
struct EntryRowView: View {
    let item: EntryListItem
    let separator: String

    /// Повторы или отформатированная длительность; «оба null» недостижимо
    /// при валидной записи — fallback «0» сохранён для тотальности ветки.
    private var valueText: String {
        let value =
            item.reps.map { "\($0.intValue)" }
                ?? DurationFormatter.formatDurationLocalized(Int32(item.durationSec?.intValue ?? 0))
        return EntryValueFormatter.formatEntryValue(sets: item.sets, value: value, separator: separator)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                // Отступ только при отрисованной иконке: при `nil` рендер
                // не выполняется и место под иконку не резервируется
                if let iconNumber = item.iconNumber {
                    ExerciseIconView(iconNumber: Int(iconNumber.intValue))
                        .padding(.trailing, 8)
                }
                Text(item.exerciseName)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer(minLength: 12)
                Text(valueText)
                    .font(.body)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.trailing)
            }
            if let weightKg = item.weightKg?.doubleValue, weightKg > 0 {
                HStack {
                    Text(String(localized: .entryListWeightLabel))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(localized: .entryListWeightValue(EntryValueFormatter.formatWeightKg(weightKg))))
                        .font(.subheadline)
                }
            }
            if let comment = item.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
