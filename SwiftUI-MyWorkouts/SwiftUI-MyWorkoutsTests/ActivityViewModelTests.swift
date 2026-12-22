import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// MARK: - Активность (базовые состояния)

@MainActor
@Suite("Активность обзора — ViewModel")
struct ActivityViewModelTests {
    /// Кейс параметризации карточки серии: день последней тренировки →
    /// ожидаемый режим карточки.
    struct StreakFreshnessCase {
        let daysAgo: Int32
        let expectedState: StreakCardState
        let comment: String

        static let cases = [
            StreakFreshnessCase(daysAgo: 0, expectedState: .active, comment: "тренировка сегодня"),
            StreakFreshnessCase(daysAgo: 1, expectedState: .pending, comment: "тренировка вчера, сегодня ещё нет"),
            StreakFreshnessCase(daysAgo: 3, expectedState: .lost, comment: "стрик прерван")
        ]
    }

    @Test("Карточка серии: режим по свежести тренировок", arguments: StreakFreshnessCase.cases)
    func streakCardStateFollowsFreshness(freshness: StreakFreshnessCase) async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(
            repository,
            exercise: exercise,
            daysAgo: freshness.daysAgo,
            sets: 1,
            reps: 5
        )

        let viewModel = ActivityViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Серия построена (\(freshness.comment))") {
            viewModel.uiState.recordStreakDays == 1
        }

        #expect(viewModel.uiState.streakState == freshness.expectedState, Comment(rawValue: freshness.comment))
        #expect(
            viewModel.uiState.streakDays == (freshness.expectedState == .lost ? 0 : 1),
            "Длина текущей серии"
        )
        #expect(viewModel.uiState.recordStreakDays == 1, "Рекорд — единственная тренировка")
    }

    @Test("Хитмап: сетка заканчивается сегодня, день тренировки — уровень 1")
    func heatmapEndsTodayWithTrainedDayLevelOne() async throws {
        let repository = makeOverviewRepository()
        let catalog = await firstCatalog(for: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addOverviewEntry(repository, exercise: exercise, daysAgo: 0, sets: 1, reps: 5)

        let viewModel = ActivityViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider()
        )
        try await waitOverviewState("Хитмап построен") {
            !viewModel.uiState.heatmap.isEmpty
        }

        let last = try #require(viewModel.uiState.heatmap.last, "Сетка не пуста")
        #expect(last.date.toEpochDays() == KotlinDates.todayLocalDate().toEpochDays(), "Сетка заканчивается сегодня")
        #expect(
            viewModel.uiState.heatmap.filter { $0.level > 0 } == [last],
            "Единственный активный день — сегодня"
        )
        #expect(last.count == 1 && last.level == 1, "Одна запись дня — уровень 1")
    }

    @Test("Смена окна хитмапа обновляет период и логирует")
    func periodChangeUpdatesStateAndLogs() async throws {
        let repository = makeOverviewRepository()
        let analytics = RecordingAnalyticsProvider()
        let viewModel = ActivityViewModel(repository: repository, analyticsProvider: analytics)
        try await waitOverviewState("Первая эмиссия получена") {
            !viewModel.uiState.heatmap.isEmpty
        }

        viewModel.selectActivityPeriod(.quarter)

        try await waitOverviewState("Окно сменено") {
            viewModel.uiState.period == .quarter
        }
        #expect(
            analytics.events.contains { event in
                if case let .UserAction(logged, value) = event {
                    return logged == .SELECT_ACTIVITY_PERIOD && value == "quarter"
                }
                return false
            },
            "Аналитика SELECT_ACTIVITY_PERIOD quarter"
        )
    }

    /// Снимок каталога (первая эмиссия exercises-флоу).
    private func firstCatalog(for repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }
}
