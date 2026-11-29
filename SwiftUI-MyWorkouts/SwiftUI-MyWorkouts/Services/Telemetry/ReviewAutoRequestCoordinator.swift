import Foundation
import SharedKit

/// Swift-seam над хранилищем счётчиков review-майлстоунов: производственная
/// реализация — [DataStoreReviewCountersStore] (мост к Kotlin
/// `ReviewCountersDataStore`), тесты — in-memory фейк (Kotlin-класс
/// не мокается: финальный, DataStore-фикстуры из Swift не собираются —
/// PreferenceDataStoreFactory не экспортирована). Сигнатуры async с
/// `Error?` — паритет completion-мостов без SKIE.
protocol ReviewCountersStoring: AnyObject {
    /// Атомарный инкремент счётчика созданных записей.
    func incrementCreatedEntriesCount() async -> (any Error)?

    /// Одноразовый снимок счётчиков; `nil` — сбой чтения.
    func readCountersSnapshot() async -> ReviewCounters?

    /// Отметка майлстоуна пройденным (атомарно со снятием совпадающего pending).
    func markMilestonePassed(milestone: Int32) async -> (any Error)?
}

/// Производственный мост [ReviewCountersStoring] над Kotlin
/// `ReviewCountersDataStore`: completion-боксы suspend-методов без SKIE,
/// снимок счётчиков — `firstFlowValue` (паритет Kotlin `counters.first()`).
final class DataStoreReviewCountersStore: ReviewCountersStoring {
    private let dataStore: ReviewCountersDataStore

    init(dataStore: ReviewCountersDataStore) {
        self.dataStore = dataStore
    }

    func incrementCreatedEntriesCount() async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.incrementCreatedEntriesCount { continuation.resume(returning: $0) }
        }
    }

    func readCountersSnapshot() async -> ReviewCounters? {
        let value = await FlowCollectors.firstFlowValue(of: dataStore.counters)
        return value as? ReviewCounters
    }

    func markMilestonePassed(milestone: Int32) async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.markMilestonePassed(milestone: milestone) {
                continuation.resume(returning: $0)
            }
        }
    }
}

/// Оркестратор запроса оценки приложения (перенос триггера из показа
/// главного экрана в сохранение записи — паритет хука planReviewMilestone
/// Android EntryCreateViewModel): единственная точка запуска review-флоу —
/// ветка успеха СОЗДАНИЯ записи. Последовательность: инкремент счётчика →
/// снимок счётчиков → решение ReviewMilestoneDecider с сессионным гейтом
/// ReviewSessionHolder → при Plan: закрытие флага сессии ДО запуска,
/// отметка milestone пройденным, запуск лаунчера, лог исхода
/// review_auto_request. Сбой хранилища — тихий лог (паритет
/// catch IOException в Android save): сохранённая запись не отменяется,
/// экран закрывается как обычно. Показ главного экрана триггером больше
/// не является — запрос без создания записи не инициируется никогда.
final class ReviewAutoRequestCoordinator {
    private let countersStore: any ReviewCountersStoring
    private let decider: ReviewMilestoneDecider
    private let sessionHolder: ReviewSessionHolder
    private let launcher: any ReviewFlowLauncher
    private let analytics: any AnalyticsProvider
    private let crashReporter: any CrashReporter

    /// Контекст тихого лога сбоя хранилища счётчиков — общий с Kotlin-портом
    /// (design D5), паритет REVIEW_COUNTERS_FAILURE_CONTEXT в Android-VM.
    private static let reviewCountersFailureContext =
        ReviewCountersDataStore.companion.REVIEW_COUNTERS_FAILURE_CONTEXT as String

    init(
        countersStore: any ReviewCountersStoring,
        decider: ReviewMilestoneDecider,
        sessionHolder: ReviewSessionHolder,
        launcher: any ReviewFlowLauncher,
        analytics: any AnalyticsProvider,
        crashReporter: any CrashReporter
    ) {
        self.countersStore = countersStore
        self.decider = decider
        self.sessionHolder = sessionHolder
        self.launcher = launcher
        self.analytics = analytics
        self.crashReporter = crashReporter
    }

    /// Review-хук ветки успеха создания записи: по счётчикам решает, пора
    /// ли запросить оценку, и запускает флоу. Вызывается из
    /// EntryCreateViewModel.save (через seam planReviewMilestone) до
    /// закрытия экрана.
    func requestReviewIfNeeded() async {
        #if DEBUG
        // Гейт UI-тестов: системный диалог оценки съедает тапы XCUITest —
        // на iOS 27 его кнопка в иерархию SpringBoard не экспонируется.
        // Гейт жил в MainScreen.onAppear — триггер переехал в сохранение,
        // гейт переехал вместе с ним.
        guard !UiTestConfigurator.isEnabled else { return }
        #endif
        let incrementError = await countersStore.incrementCreatedEntriesCount()
        if let incrementError {
            logCountersFailure(incrementError)
            return
        }
        guard let counters = await countersStore.readCountersSnapshot() else {
            logCountersFailure(nil)
            return
        }
        let decision = decider.decide(
            counters: counters,
            hasSessionAutoRequestRun: sessionHolder.hasAutoRequestRun
        )
        guard let plan = decision as? ReviewMilestoneDecisionPlan else { return }
        await launchFlow(milestone: plan.milestone)
    }

    /// Запуск флоу (паритет runReviewFlow Android MainViewModel): закрытие
    /// флага сессии ДО запуска, отметка milestone пройденным атомарно со
    /// снятием совпадающего pending (сбой — тихий выход без запуска),
    /// запуск лаунчера и лог исхода.
    private func launchFlow(milestone: Int32) async {
        sessionHolder.hasAutoRequestRun = true
        let markError = await countersStore.markMilestonePassed(milestone: milestone)
        if let markError {
            logCountersFailure(markError)
            return
        }
        let outcome: ReviewFlowOutcome? = await withCheckedContinuation { continuation in
            launcher.launch { outcome, _ in continuation.resume(returning: outcome) }
        }
        guard let outcome else { return }
        analytics.log(event: reviewAutoRequestEvent(outcome: outcome))
    }

    /// Собирает событие review_auto_request по исходу запуска флоу
    /// (паритет reviewAutoRequestEvent Android MainViewModel).
    private func reviewAutoRequestEvent(outcome: ReviewFlowOutcome) -> AnalyticsEvent {
        if let error = outcome as? ReviewFlowOutcomeError {
            return AnalyticsEvent.ReviewAutoRequest(outcome: .ERROR, errorType: error.errorType)
        }
        return AnalyticsEvent.ReviewAutoRequest(outcome: .SHOWN, errorType: nil)
    }

    /// Тихий лог сбоя хранилища счётчиков (паритет
    /// `logException(e, REVIEW_COUNTERS_FAILURE_CONTEXT)` в Android-VM).
    private func logCountersFailure(_ error: (any Error)?) {
        let detail = error?.localizedDescription ?? "нет описания"
        crashReporter.logException(
            throwable: KotlinThrowable(message: "\(Self.reviewCountersFailureContext): \(detail)"),
            message: Self.reviewCountersFailureContext
        )
    }
}
