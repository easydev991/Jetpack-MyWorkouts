import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

// MARK: - Тесты

/// Unit-тесты review-триггера (перенос запроса оценки в сохранение
/// записи): запрос инициируется ТОЛЬКО из ветки успеха создания записи,
/// когда декайдер по счётчикам говорит «пора»; показ главного экрана
/// запрос не инициирует никогда (баг: диалог всплывал при старте
/// приложения из MainScreen.onAppear). Оркестратор — реальный
/// ReviewAutoRequestCoordinator над фейками (декайдер — реальный, из
/// ядра SharedKit).
@MainActor
struct ReviewMilestoneTriggerTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    /// Координатор над фейками: декайдер — реальный (пороги 1/5/15).
    private func makeCoordinator(
        store: FakeReviewCountersStore,
        session: ReviewSessionHolder,
        launcher: FakeReviewLauncher
    ) -> ReviewAutoRequestCoordinator {
        ReviewAutoRequestCoordinator(
            countersStore: store,
            decider: ReviewMilestoneDecider(),
            sessionHolder: session,
            launcher: launcher,
            analytics: RecordingReviewAnalytics(),
            crashReporter: RecordingCountersCrashReporter()
        )
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Comment,
        timeout: TimeInterval = ReviewMilestoneTriggerTests.timeout
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(condition(), message)
    }

    // MARK: - Триггер в сохранении записи

    @Test("Успешное сохранение при достижении майлстоуна инициирует запрос оценки ровно один раз")
    func saveAtMilestoneRequestsReviewExactlyOnce() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let store = FakeReviewCountersStore()
        let session = ReviewSessionHolder()
        let launcher = FakeReviewLauncher()
        let coordinator = makeCoordinator(store: store, session: session, launcher: launcher)
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: { await coordinator.requestReviewIfNeeded() }
        )

        viewModel.onExerciseChange(exercise: exercise)
        viewModel.onRepsChange(text: "10")

        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }
        await waitUntil({ onSavedCalled }, "Успешное сохранение закрывает экран")

        #expect(launcher.launchCount == 1, "Запрос оценки инициирован ровно один раз")
        #expect(store.incrementCount == 1, "Счётчик созданных записей инкрементирован одним сохранением")
        #expect(store.markPassedCount == 1, "Майлстоун закрыт — повторного запроса по нему не будет")
        #expect(session.hasAutoRequestRun, "Сессионный флаг закрыт до запуска флоу")
        #expect(!viewModel.uiState.isSaveError, "Сохранение прошло без ошибки")
    }

    @Test("Сохранение без достижения майлстоуна не инициирует запрос оценки")
    func saveBelowMilestoneSkipsReviewRequest() async throws {
        let repository = TestRepositories.makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let store = FakeReviewCountersStore()
        // Порог 1 уже пройден: первая запись (count=1) нового порога
        // (5/15) не достигает — декайдер решает «не требуется».
        store.passedSeed = [KotlinInt(int: 1)]
        let session = ReviewSessionHolder()
        let launcher = FakeReviewLauncher()
        let coordinator = makeCoordinator(store: store, session: session, launcher: launcher)
        let viewModel = EntryCreateViewModel(
            repository: repository,
            planReviewMilestone: { await coordinator.requestReviewIfNeeded() }
        )

        viewModel.onExerciseChange(exercise: exercise)
        viewModel.onRepsChange(text: "10")

        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }
        await waitUntil({ onSavedCalled }, "Сохранение проходит как обычно")

        #expect(launcher.launchCount == 0, "Майлстоун не достигнут — запрос не инициируется")
        #expect(store.incrementCount == 1, "Счётчик инкрементируется независимо от решения")
        #expect(store.markPassedCount == 0, "Нечего закрывать — майлстоун не отмечается")
        #expect(!session.hasAutoRequestRun, "Сессионный флаг остаётся открытым")
    }

    @Test("Повторный запрос в сессии не выполняется — гейт ReviewSessionHolder")
    func sessionGateBlocksRepeatRequest() async {
        let store = FakeReviewCountersStore()
        let session = ReviewSessionHolder()
        session.hasAutoRequestRun = true
        let launcher = FakeReviewLauncher()
        let coordinator = makeCoordinator(store: store, session: session, launcher: launcher)

        await coordinator.requestReviewIfNeeded()

        #expect(launcher.launchCount == 0, "Авто-запрос в сессии уже выполнялся — повторного нет")
        #expect(store.incrementCount == 1, "Инкремент счётчика выполняется независимо от гейта (паритет Android)")
        #expect(store.markPassedCount == 0, "Майлстоун не закрывается без запуска флоу")
    }

    // MARK: - Показ главного экрана

    @Test("Показ главного экрана не инициирует запрос оценки")
    func mainScreenShownDoesNotRequestReview() async {
        let repository = TestRepositories.makeRepository()
        let store = FakeReviewCountersStore()
        // Pending уже запланирован: старый путь «показ главного экрана»
        // по нему запускал диалог прямо при старте приложения.
        store.pendingSeed = KotlinInt(int: 1)
        let session = ReviewSessionHolder()
        let launcher = FakeReviewLauncher()
        _ = makeCoordinator(store: store, session: session, launcher: launcher)

        let viewModel = MainViewModel(repository: repository)
        await waitUntil(
            {
                if case .success = viewModel.uiState {
                    return true
                }
                return false
            },
            "Главный экран показан: записи загружены"
        )

        #expect(launcher.launchCount == 0, "Показ главного экрана не инициирует запрос оценки")
        #expect(store.incrementCount == 0, "Показ главного экрана не трогает счётчики")
        #expect(!session.hasAutoRequestRun, "Показ главного экрана не закрывает сессионный флаг")
    }
}
