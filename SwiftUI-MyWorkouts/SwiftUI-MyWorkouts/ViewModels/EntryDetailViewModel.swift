import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет EntryDetailUiState.kt)

/// UI State экрана деталей записи (паритет EntryDetailUiState.kt, design
/// Decision 3): взаимоисключающие визуальные состояния.
enum EntryDetailUiState {
    /// До первой эмиссии репозитория — пустой контент.
    case loading

    /// Запись найдена — детали записи на экране.
    case success(data: EntryListItem)

    /// Запись отсутствует (`nil` от `entryById`) — заглушка «не найдена».
    case error
}

// MARK: - ViewModel

/// ViewModel экрана деталей записи — паритет EntryDetailViewModel.kt,
/// design D3: тонкий @Observable над реактивным потоком `entryById`
/// (обновление/удаление записи приходит следующей эмиссией без
/// пере-подписки; `nil` потока и `loading` различаются состояниями —
/// design Decision 3). Удаление — трёхшаговое, как в MainViewModel:
/// requestDelete открывает алерт, confirmDelete удаляет через репозиторий
/// (при успехе — `onDeleted`, навигация «назад»), cancelDelete снимает
/// pending без удаления.
///
/// Телеметрия — порты из `AppDependencies` (параметры с дефолтами для
/// тестируемости, паритет конструктора Android-VM): UserAction DELETE на
/// вызове удаления (design D10), failure-ветка — в crash-репортер.
@Observable
final class EntryDetailViewModel {
    /// `loading` до первой эмиссии, `success(data:)` с записью,
    /// `error` — запись не найдена.
    private(set) var uiState: EntryDetailUiState = .loading

    /// Транзитное: алерт подтверждения удаления открыт (паритет
    /// `pendingDelete: StateFlow<Boolean>`).
    private(set) var pendingDelete = false

    private let repository: RoomWorkoutDataRepository
    private let entryId: Int64
    private let analyticsProvider: AnalyticsProvider
    private let crashReporter: CrashReporter
    private let entryCollector = ReactiveFlowCollector()

    init(
        repository: RoomWorkoutDataRepository,
        entryId: Int64,
        analyticsProvider: AnalyticsProvider,
        crashReporter: CrashReporter
    ) {
        self.repository = repository
        self.entryId = entryId
        self.analyticsProvider = analyticsProvider
        self.crashReporter = crashReporter
        // Все свойства инициализированы — можно замыкать self. `nil`-эмиссия
        // («запись не найдена») и не-запись — `error` (design Decision 3).
        entryCollector.onValue = { [weak self] value in
            guard let self else { return }
            if let item = value as? EntryListItem {
                self.uiState = .success(data: item)
            } else {
                self.uiState = .error
            }
        }
        // Room-Flow не завершается штатно: collect живёт до остановки
        // коллектора, комплит — только при sentinel-остановке/ошибке.
        repository.entryById(id: entryId).collect(collector: entryCollector) { _ in }
    }

    deinit {
        entryCollector.isStopped = true
    }

    /// Запрашивает удаление записи: открывает алерт подтверждения
    /// (design Decision 4).
    func requestDelete() {
        pendingDelete = true
    }

    /// Подтверждает удаление: вызывает `deleteEntry` и при успехе —
    /// `onDeleted` (навигация «назад», design Decision 4). Бокс kotlin.Result
    /// в комплите непрозрачен (прецедент MainViewModel.confirmDelete) —
    /// успех проверяется реактивно: свежий снимок `entryById` — `nil`.
    /// Провал не виден в UI (алерт остаётся для повтора), сбой уходит в
    /// crash-репортер — как в Android-паритете.
    func confirmDelete(onDeleted: @escaping () -> Void) {
        // Действие на вызове операции, до/независимо от исхода (design D10)
        analyticsProvider.log(event: .UserAction(action: .DELETE, value: nil))
        repository.deleteEntry(id: entryId) { [weak self] _, error in
            Task { @MainActor in
                guard let self, error == nil else { return }
                let item = await FlowCollectors.firstFlowValue(of: self.repository.entryById(id: self.entryId))
                if item == nil {
                    self.pendingDelete = false
                    onDeleted()
                } else {
                    self.crashReporter.logException(
                        throwable: KotlinThrowable(
                            message: "Удаление записи: id=\(self.entryId), снимок не пуст"
                        ),
                        message: "Удаление записи"
                    )
                }
            }
        }
    }

    /// Отменяет удаление: закрывает алерт, репозиторий не трогается.
    func cancelDelete() {
        pendingDelete = false
    }
}
