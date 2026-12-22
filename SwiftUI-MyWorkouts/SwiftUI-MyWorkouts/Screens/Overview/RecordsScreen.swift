import SharedKit
import SwiftUI

// Вкладка «Рекорды» экрана обзора (паритет RecordsScreen.kt): сегмент-
// переключатель «За подход»/«За день» + карточка со строками «название —
// значение рекорда, дата». Пустое состояние — подсказка «Нет тренировок».

/// Вкладка «Рекорды»: пикер режима + карточка со списком рекордов.
struct RecordsScreen: View {
    let state: RecordsUiState
    var onModeChange: (RecordsMode) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker(
                    String(localized: .overviewTabRecords),
                    selection: Binding(
                        get: { state.mode },
                        set: onModeChange
                    )
                ) {
                    Text(String(localized: .recordsModePerSet)).tag(RecordsMode.perSet)
                    Text(String(localized: .recordsModePerDay)).tag(RecordsMode.perDay)
                }
                .pickerStyle(.segmented)

                if state.records.isEmpty {
                    Text(String(localized: .recordsEmpty))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    recordsCardView
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Фрагменты верстки

private extension RecordsScreen {
    /// Карточка рекордов: строки «название/комментарий — значение, дата»
    /// с разделителями (паритет RecordsScreen).
    var recordsCardView: some View {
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

#if DEBUG

// MARK: - Превью (locale ru; одно состояние — одно превью)

private struct RecordsScreenPreviewContainer: View {
    let state: RecordsUiState

    var body: some View {
        RecordsScreen(state: state)
    }
}

#Preview("Рекорды — за подход") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perSet, records: demoRecords))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — за день") {
    RecordsScreenPreviewContainer(state: RecordsUiState(mode: .perDay, records: demoRecords))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Рекорды — пусто") {
    RecordsScreenPreviewContainer(state: RecordsUiState())
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
