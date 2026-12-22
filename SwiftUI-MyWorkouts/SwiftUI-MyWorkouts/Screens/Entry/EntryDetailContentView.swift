import SharedKit
import SwiftUI

/// Детали записи по центру свободного места (паритет `EntryDetailContent`,
/// утверждённый вариант A2): ширина не ограничена, горизонтальный отступ 24;
/// скелет делегирует общему `DetailContentView` (см. Components/DetailContentView.swift).
struct EntryDetailContentView: View {
    let item: EntryListItem

    /// Значение деталей (паритет `entryDetailsValueText`): повторы или
    /// длительность + опциональный локализованный суффикс веса.
    private var valueText: String {
        let value = item.reps.map { "\($0.intValue)" }
            ?? DurationFormatter.formatDurationLocalized(Int32(item.durationSec?.intValue ?? 0))
        let weightSuffix: String? = item.weightKg.flatMap { weight in
            let weightKg = weight.doubleValue
            guard weightKg > 0 else { return nil }
            return String(localized: .entryDetailsWeightSuffix(EntryValueFormatter.formatWeightKg(weightKg)))
        }
        return EntryValueFormatter.formatEntryDetailsValue(
            sets: item.sets,
            value: value,
            separator: String(localized: .entryValueSeparator),
            weightSuffix: weightSuffix
        )
    }

    var body: some View {
        DetailContentView(
            iconNumber: item.iconNumber.map { Int($0.intValue) },
            title: item.exerciseName,
            headline: valueText,
            headlineFontWeight: .semibold,
            meta: EntryValueFormatter.formatDetailDateTime(item.date),
            comment: item.comment,
            commentPadding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        )
    }
}
