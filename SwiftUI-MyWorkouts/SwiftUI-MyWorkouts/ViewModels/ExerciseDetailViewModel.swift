import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет ExerciseDetailUiState.kt)

/// UI State экрана деталей упражнения (exercise-detail-screen, design D4):
/// взаимоисключающие визуальные состояния.
enum ExerciseDetailUiState {
    /// До первой эмиссии репозитория — пустой контент.
    case loading

    /// Упражнение найдено в каталоге — детали на экране.
    case success(data: Exercise)

    /// Упражнение исчезло из каталога (удалено/заархивировано извне) —
    /// заглушка «не найдена».
    case error
}

// MARK: - ViewModel

/// ViewModel экрана деталей упражнения (exercise-detail-screen, паритет
/// ExerciseDetailViewModel.kt, design D4/D6/D7): реактивный экран просмотра
/// поверх общего каталога `repository.exercises("")` с фильтром по id
/// (обновление упражнения приходит следующей эмиссией без пере-подписки;
/// отсутствие id — `error`, design D4). Удаление — трёхшаговое: пре-чек
/// `exerciseIdsWithLinkedEntries` в requestDelete (есть записи — one-shot
/// снекбар HasLinkedEntries без алерта), иначе — алерт; confirmDelete
/// удаляет через репозиторий, failure маппится в типизированный снекбар
/// идентично ExercisesViewModel; cancelDelete снимает pending без удаления.
///
/// Тексты снекбара на экране — общий маппер (design D6): VM оперирует
/// типизированным `DeleteExerciseError`. Телеметрия — порты из
/// `AppDependencies` (constructor-injection): UserAction DELETE на
/// подтверждении, AppError на сбое удаления, failure-ветка — в
/// crash-репортер (design D7).
@Observable
final class ExerciseDetailViewModel {
    /// `loading` до первой эмиссии, `success(data:)` с упражнением,
    /// `error` — id отсутствует в каталоге.
    private(set) var uiState: ExerciseDetailUiState = .loading

    /// Транзитное: алерт подтверждения удаления открыт (паритет
    /// `pendingDelete: StateFlow<Boolean>`).
    private(set) var pendingDelete = false

    /// Типизированная причина для one-shot снекбара: пре-чек [requestDelete]
    /// или failure [confirmDelete]; сбрасывается [onErrorShown] после
    /// показа (design D6).
    private(set) var deleteError: DeleteExerciseError?

    private let repository: RoomWorkoutDataRepository
    private let exerciseId: Int64
    private let analyticsProvider: AnalyticsProvider
    private let crashReporter: CrashReporter

    /// Реактивный pre-check кеш id упражнений со связанными записями
    /// (паритет Eagerly stateIn с initialValue пусто).
    private var exerciseIdsWithLinkedEntries: Set<Int64> = []

    private let catalogCollector = ReactiveFlowCollector()
    private let linkedIdsCollector = ReactiveFlowCollector()

    init(
        repository: RoomWorkoutDataRepository,
        exerciseId: Int64,
        analyticsProvider: AnalyticsProvider,
        crashReporter: CrashReporter
    ) {
        self.repository = repository
        self.exerciseId = exerciseId
        self.analyticsProvider = analyticsProvider
        self.crashReporter = crashReporter

        // Все свойства инициализированы — можно замыкать self. Отсутствие id
        // в каталоге — `error` (design D4: различаем `loading` и заглушку).
        catalogCollector.onValue = { [weak self] value in
            guard let self else { return }
            let catalog = (value as? NSArray) as? [Exercise] ?? []
            if let exercise = catalog.first(where: { $0.id == self.exerciseId }) {
                self.uiState = .success(data: exercise)
            } else {
                self.uiState = .error
            }
        }
        // Room-Flow не завершается штатно: collect живёт до остановки
        // коллектора, комплит — только при sentinel-остановке/ошибке.
        repository.exercises(query: "").collect(collector: catalogCollector) { _ in }

        linkedIdsCollector.onValue = { [weak self] value in
            guard let self else { return }
            // Kotlin Set бриджится как NSSet (прецедент ExercisesViewModel).
            let set = value as? NSSet ?? NSSet()
            self.exerciseIdsWithLinkedEntries = Set(set.compactMap { ($0 as? NSNumber)?.int64Value })
        }
        repository.exerciseIdsWithLinkedEntries().collect(collector: linkedIdsCollector) { _ in }
    }

    deinit {
        catalogCollector.isStopped = true
        linkedIdsCollector.isStopped = true
    }

    /// Запрашивает удаление: если у упражнения есть записи — one-shot
    /// снекбар HasLinkedEntries без алерта, иначе — алерт подтверждения
    /// (синхронное решение по pre-check кешу, design D6).
    func requestDelete() {
        if exerciseIdsWithLinkedEntries.contains(exerciseId) {
            deleteError = DeleteExerciseError.HasLinkedEntries.shared
            return
        }
        pendingDelete = true
    }

    /// Закрывает алерт подтверждения удаления без удаления.
    func cancelDelete() {
        pendingDelete = false
    }

    /// Подтверждает удаление: `deleteExercise` через ядро; pending
    /// сбрасывается при любом исходе. Успех — `onDeleted` (навигация назад,
    /// каталог обновляется реактивно у списка); failure — маппинг
    /// идентично ExercisesViewModel.confirmDelete (design D6):
    /// типизированный снекбар + лог/crash/телеметрия. Действие DELETE
    /// логируется на вызове операции, до/независимо от исхода (design D7).
    /// Бокс kotlin.Result непрозрачен (DatabaseInteropSmokeTests.swift:44-48) —
    /// исход дискриминируется через `CoreOutcome`.
    func confirmDelete(onDeleted: @escaping () -> Void) {
        analyticsProvider.log(event: .UserAction(action: .DELETE, value: nil))
        repository.deleteExercise(id: exerciseId) { [weak self] value, error in
            Task { @MainActor in
                guard let self else { return }
                self.pendingDelete = false
                let outcome = CoreOutcome(error: error, outcome: value)
                if let mapped = Self.deleteExerciseError(outcome: outcome) {
                    let throwable = outcome.throwable
                    self.crashReporter.logException(throwable: throwable, message: "Удаление упражнения")
                    self.analyticsProvider.log(
                        event: .AppError(operation: .DELETE_EXERCISE, throwable: throwable)
                    )
                    NSLog(
                        "Не удалось удалить упражнение id=\(self.exerciseId): \(outcome.exceptionDescription)"
                    )
                    self.deleteError = mapped
                } else {
                    self.deleteError = nil
                    onDeleted()
                }
            }
        }
    }

    /// Сбрасывает one-shot снекбар после показа (design D6).
    func onErrorShown() {
        deleteError = nil
    }

    // MARK: - Приватно

    /// Маппинг failure-ветки deleteExercise (копия `ExercisesViewModel`
    /// — его хелпер private, свой файл не трогаем): LinkedEntries →
    /// HasLinkedEntries, Standard → StandardExercise, LastActive →
    /// LastActive, прочий failure → Other; success → nil.
    private static func deleteExerciseError(outcome: CoreOutcome) -> DeleteExerciseError? {
        if outcome.isException(named: "LinkedEntriesDeletionException") {
            return DeleteExerciseError.HasLinkedEntries.shared
        }
        if outcome.isException(named: "StandardExerciseDeletionException") {
            return DeleteExerciseError.StandardExercise.shared
        }
        if outcome.isException(named: "LastActiveExerciseException") {
            return DeleteExerciseError.LastActive.shared
        }
        if outcome.isFailure {
            return DeleteExerciseError.Other.shared
        }
        return nil
    }
}
