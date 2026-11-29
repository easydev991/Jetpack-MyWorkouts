import Foundation
import Observation
import SharedKit

// MARK: - Интероп-помощники Flow (без SKIE, design D3)

/// Коллектор «первого значения» Flow (паритет Kotlin `flow.first()`):
/// Room/DataStore-флоу сами не завершаются, поэтому после первого значения
/// сбор останавливается sentinel-ошибкой из emit — collect завершается,
/// корутина не висит. Критерий успеха — didEmit.
final nonisolated class FlowFirstValueCollector: NSObject, FlowCollector {
    static let stop = NSError(domain: "com.myworkouts.ios.flow-first-value", code: 0)

    private(set) var didEmit = false
    private(set) var value: Any?

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        self.value = value
        didEmit = true
        completionHandler(Self.stop)
    }
}

/// Первое значение Flow или `nil`, если поток не эмитил (сбой сбора).
func firstFlowValue(of flow: any Flow) async -> Any? {
    await withCheckedContinuation { continuation in
        let collector = FlowFirstValueCollector()
        flow.collect(collector: collector) { _ in
            continuation.resume(returning: collector.didEmit ? collector.value : nil)
        }
    }
}

/// Постоянный коллектор реактивного потока: каждая эмиссия уходит в
/// `onValue` на MainActor (обновление @Observable-состояния VM).
/// `isStopped` (best effort при deinit VM) останавливает Kotlin-сбор на
/// следующей эмиссии — прямой отмены collect из Swift без SKIE нет.
final nonisolated class ReactiveFlowCollector: NSObject, FlowCollector {
    static let stop = NSError(domain: "com.myworkouts.ios.flow-reactive", code: 0)

    /// Обработчик эмиссий; выставляется VM сразу после создания — замыкание
    /// на self возможно только после инициализации всех свойств.
    var onValue: ((Any?) -> Void)?

    var isStopped = false

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        if isStopped {
            completionHandler(Self.stop)
            return
        }
        let value = value
        Task { @MainActor in self.onValue?(value) }
        completionHandler(nil)
    }
}

// MARK: - UiState (паритет MainUiState.kt)

/// UI State главного экрана. Sealed-иерархия `Loading`/`Success` без
/// `Error` — единственный источник — офлайн Room-Flow. Пустое состояние
/// вычисляется из `entries.isEmpty()` на use site.
enum MainUiState {
    /// Начальное состояние до первой эмиссии репозитория.
    case loading

    /// Загруженное состояние: записи (по дате убыванием — сортировка на
    /// стороне SQL) и id записи с открытым алертом удаления (`nil` — закрыт).
    case success(entries: [EntryListItem], pendingDeleteId: Int64?)
}

// MARK: - ViewModel

/// ViewModel главного экрана (вкладка «Тренировки») — паритет
/// MainViewModel.kt, design D3: тонкий @Observable над реактивным списком
/// ядра. Удаление через long-press меню — три шага: requestDelete
/// выставляет `pendingDeleteId` (UI показывает алерт), confirmDelete
/// удаляет через репозиторий (список обновляется сам), cancelDelete
/// очищает pending без удаления.
///
/// Review-авто-запрос на iOS живёт в save() EntryCreateViewModel
/// (через `ReviewAutoRequestCoordinator`) — VM главного экрана им не владеет.
@Observable
final class MainViewModel {
    /// `loading` до первой эмиссии репозитория, затем `success`.
    private(set) var uiState: MainUiState = .loading

    private let repository: RoomWorkoutDataRepository
    private let entriesCollector = ReactiveFlowCollector()

    // Источники состояния (MainActor) — паритет combine(pendingDeleteId, entries):
    // обновление списка не сбрасывает открытый алерт до подтверждения/отмены.
    private var entries: [EntryListItem] = []
    private var pendingDeleteId: Int64?
    private var hasLoaded = false

    init(repository: RoomWorkoutDataRepository) {
        self.repository = repository
        // Все свойства инициализированы — можно замыкать self.
        entriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.hasLoaded = true
            self.entries = (value as? NSArray) as? [EntryListItem] ?? []
            refreshUiState()
        }
        // Room-Flow не завершается штатно: collect живёт до остановки
        // коллектора, комплит — только при sentinel-остановке/ошибке.
        repository.entries().collect(collector: entriesCollector) { _ in }
    }

    deinit {
        entriesCollector.isStopped = true
    }

    /// Запрашивает удаление записи: выставляет её id в `pendingDeleteId`,
    /// UI открывает алерт подтверждения (design Decision 4).
    func requestDelete(item: EntryListItem) {
        pendingDeleteId = item.id
        refreshUiState()
    }

    /// Подтверждает удаление текущего `pendingDeleteId`; при успехе pending
    /// очищается, при провале остаётся для повтора (паритет onFailure).
    /// Бокс kotlin.Result непрозрачен (DatabaseInteropSmokeTests.swift:44-48) —
    /// успех проверяется реактивно: id исчез из свежего снимка списка.
    func confirmDelete() {
        guard let id = pendingDeleteId else { return }
        repository.deleteEntry(id: id) { [weak self] _, error in
            Task { @MainActor in
                guard let self, error == nil else { return }
                let remaining = await self.firstEntries()
                if let remaining, !remaining.contains(where: { $0.id == id }) {
                    self.pendingDeleteId = nil
                    self.refreshUiState()
                }
            }
        }
    }

    /// Отменяет удаление: очищает `pendingDeleteId`, репозиторий не трогается.
    func cancelDelete() {
        pendingDeleteId = nil
        refreshUiState()
    }

    // MARK: - Приватно

    /// Успешное состояние собирается из списка и pending; до первой эмиссии
    /// остаёмся в `Loading` (паритет initialValue stateIn).
    private func refreshUiState() {
        guard hasLoaded else { return }
        uiState = .success(entries: entries, pendingDeleteId: pendingDeleteId)
    }

    /// Свежий снимок реактивного списка (первая эмиссия нового collect).
    private func firstEntries() async -> [EntryListItem]? {
        let value = await firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem]
    }
}
