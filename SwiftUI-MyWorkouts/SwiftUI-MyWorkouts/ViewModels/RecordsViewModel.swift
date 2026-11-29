import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет RecordsUiState.kt)

/// UI State вкладки «Рекорды» (паритет RecordsUiState.kt): строки —
/// доменные `ExerciseRecordData`, дата убывание.
struct RecordsUiState {
    /// Режим значения: подход или сутки.
    var mode: RecordsMode = .perSet

    /// Лучший результат каждого упражнения.
    var records: [ExerciseRecordData] = []
}

// MARK: - ViewModel

/// ViewModel вкладки «Рекордов» — sub-state `OverviewViewModel` по design
/// D3: рекорды считаются ядром (`ComputeExerciseRecordsKt`) от реактивного
/// списка записей, режим значения — пользовательское состояние VM.
@Observable
final class RecordsViewModel {
    private(set) var uiState = RecordsUiState()

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider

    private let entriesCollector = ReactiveFlowCollector()

    private var recordsMode: RecordsMode = .perSet
    private var entries: [EntryWithExercise] = []
    private var hasLoaded = false

    init(
        repository: RoomWorkoutDataRepository,
        analyticsProvider: AnalyticsProvider
    ) {
        self.repository = repository
        self.analyticsProvider = analyticsProvider
        // Все свойства инициализированы — можно замыкать self.
        entriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.entries = (value as? NSArray) as? [EntryWithExercise] ?? []
            self.hasLoaded = true
            refresh()
        }
        repository.entriesWithExercise().collect(collector: entriesCollector) { _ in }
        refresh()
    }

    deinit {
        entriesCollector.isStopped = true
    }

    /// Меняет режим рекордов (аналитика `per_set|per_day`, паритет
    /// selectRecordsMode).
    func selectRecordsMode(_ mode: RecordsMode) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_RECORDS_MODE,
            value: mode.name.lowercased()
        ))
        recordsMode = mode
        refresh()
    }

    // MARK: - Приватно

    /// Рекорды пересчитываются ядром на каждую эмиссию записей (расчёты
    /// дешёвые, паритет design D9).
    private func refresh() {
        guard hasLoaded else { return }
        uiState = RecordsUiState(
            mode: recordsMode,
            records: ComputeExerciseRecordsKt.computeExerciseRecords(entries: entries, mode: recordsMode)
        )
    }
}
