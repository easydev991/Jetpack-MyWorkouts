import SharedKit
import SwiftUI

/// Строка записи drill-down статистики: «название — значение», ниже доп.
/// вес и комментарий при наличии (паритет DrillEntryRow, образец — строка
/// записи главного экрана).
struct DrillEntryRow: View {
    let entry: EntryWithExercise
    let separator: String

    /// «подходы × повторы» для REPS, «подходы × длительность» для TIME.
    private var valueText: String {
        if let reps = entry.reps?.intValue {
            return EntryValueFormatter.formatEntryValue(
                sets: entry.sets,
                value: String(reps),
                separator: separator
            )
        }
        let duration = DurationFormatter.formatDurationLocalized(Int32(entry.durationSec?.intValue ?? 0))
        return EntryValueFormatter.formatEntryValue(
            sets: entry.sets,
            value: duration,
            separator: separator
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text(entry.exerciseName)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer(minLength: 12)
                Text(valueText)
                    .font(.body)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.trailing)
            }
            if let weightKg = entry.weightKg?.doubleValue, weightKg > 0 {
                HStack {
                    Text(String(localized: .entryListWeightLabel))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(localized: .entryListWeightValue(EntryValueFormatter.formatWeightKg(weightKg))))
                        .font(.subheadline)
                }
            }
            if let comment = entry.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
