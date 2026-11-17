import SharedKit
import SwiftUI

/*
 * Вкладка «Рекорды» экрана обзора (паритет RecordsScreen.kt): сегмент-
 * переключатель «За подход»/«За день» + карточка со строками «название —
 * значение рекорда, дата». Пустое состояние — подсказка «Нет тренировок».
 */

/// Вкладка «Рекорды»: пикер режима + карточка со списком рекордов.
struct RecordsScreen: View {
    let state: RecordsUiState
    var onModeChange: (RecordsMode) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker(
                    String(localized: "overview_tab_records"),
                    selection: Binding(
                        get: { state.mode },
                        set: onModeChange
                    )
                ) {
                    Text(String(localized: "records_mode_per_set")).tag(RecordsMode.perSet)
                    Text(String(localized: "records_mode_per_day")).tag(RecordsMode.perDay)
                }
                .pickerStyle(.segmented)

                if state.records.isEmpty {
                    Text(String(localized: "records_empty"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    recordsCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    /// Карточка рекордов: строки «название/комментарий — значение, дата»
    /// с разделителями (паритет RecordsScreen).
    private var recordsCard: some View {
        VStack(spacing: 0) {
            ForEach(state.records.indices, id: \.self) { index in
                if index > 0 {
                    Divider()
                        .padding(.horizontal, 16)
                }
                RecordRowView(record: state.records[index])
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Строка рекорда: название (и комментарий при наличии) слева; справа
/// колонка — значение (акцент, жирное) над датой (мелкой, приглушённой)
/// (паритет RecordRow).
private struct RecordRowView: View {
    let record: ExerciseRecordData

    /// Значение рекорда с единицей: «N повт.» для повторов, длительность
    /// для секунд (паритет recordValueText).
    private var valueText: String {
        if record.measuredBy == .reps {
            return String.localizedStringWithFormat(
                NSLocalizedString("overview_unit_reps", comment: ""),
                Int(record.value)
            )
        }
        return DurationFormatter.formatDurationLocalized(record.value)
    }

    /// Дата записи-рекордсмена — правило заголовков главного экрана;
    /// «сегодня» там даёт nil, для даты рекорда — краткий формат текущего
    /// года `EEE, d MMM` (паритет recordDateText).
    private var dateText: String {
        let today = Date()
        let currentYearFormatter = DateFormatter()
        currentYearFormatter.dateFormat = "EEE, d MMM"
        let archiveFormatter = DateFormatter()
        archiveFormatter.dateFormat = "EEE, dd.MM.yyyy"
        let date = Date(timeIntervalSince1970: Double(record.dateMillis) / 1000)
        return sectionDateLabel(
            date: date,
            today: today,
            yesterdayLabel: String(localized: "entry_section_yesterday"),
            currentYearFormatter: currentYearFormatter,
            archiveFormatter: archiveFormatter
        ) ?? currentYearFormatter.string(from: date)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.exerciseName)
                    .font(.body)
                    .foregroundStyle(.primary)
                if let comment = record.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(comment)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Text(valueText)
                    .font(.body)
                    .fontWeight(.bold)
                    .foregroundStyle(.tint)
                Text(dateText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Демо-данные превью (паритет demoRecords)

/// Демо-рекорды превью (переиспользуются превью контейнера OverviewScreen).
let demoRecords: [ExerciseRecordData] = {
    let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
    let dayMillis: Int64 = 86_400_000
    return [
        ExerciseRecordData(
            exerciseName: "Отжимания",
            measuredBy: ExerciseMeasuredBy.reps,
            value: 100,
            dateMillis: nowMillis,
            comment: "темп медленный"
        ),
        ExerciseRecordData(
            exerciseName: "Подтягивания",
            measuredBy: ExerciseMeasuredBy.reps,
            value: 50,
            dateMillis: nowMillis - dayMillis,
            comment: "прямой хват, до отказа"
        ),
        ExerciseRecordData(
            exerciseName: "Планка",
            measuredBy: ExerciseMeasuredBy.time,
            value: 90,
            dateMillis: nowMillis - 2 * dayMillis,
            comment: nil
        )
    ]
}()

// MARK: - Превью (светлая + тёмная, locale ru; одно состояние — одно превью)

private struct RecordsScreenPreviewContainer: View {
    let state: RecordsUiState

    var body: some View {
        RecordsScreen(state: state)
    }
}

#Preview("Рекорды — за подход (светлая)") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perSet, records: demoRecords))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — за подход (тёмная)") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perSet, records: demoRecords))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — за день (светлая)") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perDay, records: demoRecords))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — за день (тёмная)") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perDay, records: demoRecords))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — пусто (светлая)") {
    RecordsScreenPreviewContainer(state: RecordsUiState())
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — пусто (тёмная)") {
    RecordsScreenPreviewContainer(state: RecordsUiState())
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
