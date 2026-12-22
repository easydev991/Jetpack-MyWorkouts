import Foundation
import Observation
import SharedKit

// MARK: - ViewModel

/// ViewModel главного экрана (вкладка «Тренировки») — паритет
/// MainViewModel.kt, design D3: тонкий @Observable над реактивным списком
/// ядра. Удаление из свайпа строки записи — три шага: requestDelete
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
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem]
    }
}
