import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// MARK: - Рекорды (базовые состояния)

@MainActor
@Suite("Рекорды обзора — ViewModel")
struct RecordsViewModelTests {
    @Test("Дефолт: режим «за подход», пустой репозиторий — без рекордов")
    func initialStateDefaultsToPerSetAndEmptyRecords() async throws {
        let repository = makeOverviewRepository()
        let viewModel = RecordsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )

        try await waitOverviewState("Первая эмиссия получена") {
            viewModel.uiState.mode == .perSet && viewModel.uiState.records.isEmpty
        }
    }

    @Test("Рекорды совпадают с ядром: лучший результат на упражнение")
    func recordsMatchKernel() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 1, sets: 3, reps: 50)
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 2, reps: 100)

        let viewModel = RecordsViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Рекорды построены") {
            !viewModel.uiState.records.isEmpty
        }

        let kernel = await ComputeExerciseRecordsKt.computeExerciseRecords(
            entries: firstEntries(of: repository),
            mode: .perSet
        )
        #expect(viewModel.uiState.records == kernel, "Строки рекордов — из ядра")
        let topRecord = try #require(viewModel.uiState.records.first, "Список рекордов не должен быть пуст")
        #expect(topRecord.value == 100, "Максимум подхода — 100")
    }

    @Test("Смена режима на «за день» пересчитывает суточные суммы и логирует")
    func perDayModeRecomputesDailyTotals() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 3, reps: 100)

        let analytics = RecordingAnalyticsProvider()
        let viewModel = RecordsViewModel(repository: repository, analyticsProvider: analytics)
        try await waitOverviewState("Рекорды построены") {
            viewModel.uiState.records.first?.value == 100
        }

        viewModel.selectRecordsMode(.perDay)

        try await waitOverviewState("Режим сменён") {
            viewModel.uiState.mode == .perDay
        }
        let dayTop = try #require(viewModel.uiState.records.first, "Список рекордов не должен быть пуст")
        #expect(dayTop.value == 300, "Суточная сумма: 3 × 100")
        #expect(
            analytics.events.contains { event in
                if case let .UserAction(logged, value) = event {
                    return logged == .SELECT_RECORDS_MODE && value == "per_day"
                }
                return false
            },
            "Аналитика SELECT_RECORDS_MODE per_day"
        )
    }

    /// Снимок каталога (первая эмиссия exercises-флоу).
    private func firstCatalog(for repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    /// Снимок записей с данными упражнений (первая эмиссия флоу).
    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryWithExercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entriesWithExercise())
        return (value as? NSArray) as? [EntryWithExercise] ?? []
    }
}
