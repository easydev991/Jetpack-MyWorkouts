import Foundation
import Observation
import SharedKit

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет (прецедент CategoryListItemRow.swift:14).
private typealias Category = SharedKit.Category

// MARK: - Календарные дни (kotlin.time.Clock в Swift не экспортирован)

/// Календарный день «сегодня» в системной зоне — Swift-эквивалент
/// `Clock.System.todayIn(TimeZone.currentSystemDefault())`: объект
/// `Clock.System` в ObjC-заголовке SharedKit не экспортирован, поэтому
/// today собирается через Instant → LocalDateTime (паритет семантики,
/// design D3).
func todayLocalDate() -> LocalDate {
    let instant = KotlinInstant.companion.fromEpochMilliseconds(
        epochMilliseconds: Int64(Date().timeIntervalSince1970 * 1000)
    )
    return instant.toLocalDateTime(timeZone: TimeZone.companion.currentSystemDefault()).date
}

// MARK: - UiState (паритет StatsUiState.kt)

/// UI State вкладки «Статистика» (паритет StatsUiState.kt, design D3 —
/// sub-state сплита OverviewViewModel). Единственный источник агрегатов —
/// карта `statsByOffset`: ключи — все смещения `0..maxOffset` без дыр,
/// окно без записей — пустой результат; отсутствующее имя категории —
/// UI берёт нейтральный цвет темы.
struct StatsUiState {
    /// Календарный период доната и легенды.
    var period: StatsPeriod = .week

    /// Видимые периоды пикера по дате самой ранней тренировки; дефолт — все.
    var visiblePeriods: [StatsPeriod] = StatsPeriod.entries

    /// Смещение текущего окна назад (0 — актуальное); прижато к глубине истории.
    var windowOffset = 0

    /// Границы текущего окна, обе включительно.
    var window = StatsPeriod.week.window(today: todayLocalDate(), offset: 0)

    /// Имя выбранной категории drill-down; `nil` — обзор по категориям.
    var selected: String?

    /// Агрегаты по окнам периода (обратный пейджинг add-stats-period-pager).
    var statsByOffset: [Int: CategoryStatsResult] = [:]

    /// Имя категории → `colorArgb` из модели (активные и архивные).
    var categoryColors: [String: Int32] = [:]
}

// MARK: - ViewModel

/// ViewModel вкладки «Статистика» — sub-state `OverviewViewModel` по design
/// D3 (сплит по вкладкам хаба overview): подписка на реактивные записи с
/// данными упражнений и каталог категорий, агрегаты окон периода — чистые
/// расчёты ядра (`ComputeCategoryStatsKt`). Выбор периода/окна/категории —
/// пользовательское состояние VM, persist не требует (паритет
/// OverviewUserState Android-VM).
@Observable
final class StatsViewModel {
    private(set) var uiState = StatsUiState()

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider

    private let entriesCollector = ReactiveFlowCollector()
    private let activeCategoriesCollector = ReactiveFlowCollector()
    private let archivedCategoriesCollector = ReactiveFlowCollector()

    /// Выбранный период статистики.
    private var statsPeriod: StatsPeriod = .week

    /// Сырой выбор свайпа окна — без прижима: прижим выполняется при
    /// построении состояния (паритет statsWindowOffset Android-VM).
    private var statsWindowOffset = 0

    /// Имя категории drill-down.
    private var selectedCategory: String?

    private var entries: [EntryWithExercise] = []
    private var activeCategories: [Category] = []
    private var archivedCategories: [Category] = []
    private var hasLoadedEntries = false
    /// Раздельные гейты списков категорий (образец 5-гейт паттерна
    /// ExercisesViewModel): общий флаг разблокировал refresh() первой
    /// эмиссией — легенда архивных категорий строилась до прихода второго
    /// списка и кратковременно окрашивалась неверно.
    private var hasLoadedActiveColors = false
    private var hasLoadedArchivedColors = false

    /// Сегодняшний день расчётов (системная зона) — фиксируется на жизнь VM
    /// (паритет `private val today` Android-VM).
    private let today: LocalDate

    init(
        repository: RoomWorkoutDataRepository,
        analyticsProvider: AnalyticsProvider
    ) {
        self.repository = repository
        self.analyticsProvider = analyticsProvider
        self.today = todayLocalDate()
        // Все свойства инициализированы — можно замыкать self.
        entriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.entries = (value as? NSArray) as? [EntryWithExercise] ?? []
            self.hasLoadedEntries = true
            refresh()
        }
        repository.entriesWithExercise().collect(collector: entriesCollector) { _ in }
        activeCategoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.activeCategories = (value as? NSArray) as? [Category] ?? []
            self.hasLoadedActiveColors = true
            refresh()
        }
        repository.categories().collect(collector: activeCategoriesCollector) { _ in }
        archivedCategoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.archivedCategories = (value as? NSArray) as? [Category] ?? []
            self.hasLoadedArchivedColors = true
            refresh()
        }
        repository.archivedCategories().collect(collector: archivedCategoriesCollector) { _ in }
        refresh()
    }

    deinit {
        entriesCollector.isStopped = true
        activeCategoriesCollector.isStopped = true
        archivedCategoriesCollector.isStopped = true
    }

    /// Меняет период «Статистики»: drill-down и смещение окна сбрасываются
    /// в актуальное окно (паритет selectStatsPeriod, design D5).
    func selectStatsPeriod(_ period: StatsPeriod) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_STATS_PERIOD,
            value: period.name.lowercased()
        ))
        statsPeriod = period
        statsWindowOffset = 0
        selectedCategory = nil
        refresh()
    }

    /// Листает окно периода назад (свайп пагера): drill-down сбрасывается,
    /// сырой выбор хранится как есть — прижим к глубине истории выполняется
    /// при построении состояния (паритет selectStatsWindow).
    func selectStatsWindow(offset: Int) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_STATS_WINDOW,
            value: String(offset)
        ))
        statsWindowOffset = offset
        selectedCategory = nil
        refresh()
    }

    /// Выбирает категорию drill-down по имени (`nil` — выход; паритет
    /// selectStatsCategory).
    func selectStatsCategory(_ category: String?) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_STATS_CATEGORY,
            value: category?.lowercased() ?? "back"
        ))
        selectedCategory = category
        refresh()
    }

    // MARK: - Приватно

    /// Состояние собирается от текущих записей (паритет combine Android-VM):
    /// видимые периоды по дате ранней тренировки, агрегаты всех окон периода
    /// одним проходом ядра, прижим смещения к глубине истории.
    private func refresh() {
        guard hasLoadedEntries, hasLoadedActiveColors, hasLoadedArchivedColors else { return }
        let zone = TimeZone.companion.currentSystemDefault()
        // Самая ранняя тренировка — минимальный календарный день записей.
        let earliest = entries
            .map { ComputeCategoryStatsKt.entryDay(entry: $0, zone: zone) }
            .min { $0.toEpochDays() < $1.toEpochDays() }
        let visibleStats = VisiblePeriodsKt.visibleStatsPeriods(earliest: earliest, today: today)
        let period = Self.clampPeriod(statsPeriod, visible: visibleStats, hasData: earliest != nil)
        // Агрегаты всех окон периода за один проход; ключ 0 есть всегда.
        let windows = (ComputeCategoryStatsKt.computeCategoryStatsWindows(
            entries: entries,
            period: period,
            today: today
        ) as? NSDictionary) as? [Int: CategoryStatsResult] ?? [:]
        // Прижим смещения к глубине истории: кламп пишется только в
        // состояние, сырой выбор — не в VM (цикл).
        let maxOffset = windows.keys.max() ?? 0
        let windowOffset = min(statsWindowOffset, maxOffset)
        let colors = (activeCategories + archivedCategories).reduce(into: [:]) { result, category in
            result[category.name] = category.colorArgb
        }
        uiState = StatsUiState(
            period: period,
            visiblePeriods: visibleStats,
            windowOffset: windowOffset,
            window: period.window(today: today, offset: Int32(windowOffset)),
            selected: selectedCategory,
            statsByOffset: windows,
            categoryColors: colors
        )
    }

    /// Выбранный период скрылся — самый длинный видимый, иначе выбор
    /// без изменений (паритет clampPeriod Android-VM).
    private static func clampPeriod(
        _ selected: StatsPeriod,
        visible: [StatsPeriod],
        hasData: Bool
    ) -> StatsPeriod {
        if !hasData || visible.contains(selected) {
            return selected
        }
        return visible.last ?? selected
    }
}
