import SharedKit

// MARK: - UiState (паритет RecordsUiState.kt)

/// UI State вкладки «Рекорды» (паритет RecordsUiState.kt): строки —
/// доменные `ExerciseRecordData`, дата убывание.
struct RecordsUiState {
    /// Режим значения: подход или сутки.
    let mode: RecordsMode

    /// Лучший результат каждого упражнения.
    let records: [ExerciseRecordData]

    init(mode: RecordsMode = .perSet, records: [ExerciseRecordData] = []) {
        self.mode = mode
        self.records = records
    }
}
