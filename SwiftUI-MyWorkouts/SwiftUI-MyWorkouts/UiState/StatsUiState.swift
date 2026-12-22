import SharedKit

// MARK: - UiState (паритет StatsUiState.kt)

/// UI State вкладки «Статистика» (паритет StatsUiState.kt, design D3 —
/// sub-state сплита OverviewViewModel). Единственный источник агрегатов —
/// карта `statsByOffset`: ключи — все смещения `0..maxOffset` без дыр,
/// окно без записей — пустой результат; отсутствующее имя категории —
/// UI берёт нейтральный цвет темы.
struct StatsUiState {
    /// Календарный период доната и легенды.
    let period: StatsPeriod

    /// Видимые периоды пикера по дате самой ранней тренировки; дефолт — все.
    let visiblePeriods: [StatsPeriod]

    /// Смещение текущего окна назад (0 — актуальное); прижато к глубине истории.
    let windowOffset: Int

    /// Границы текущего окна, обе включительно.
    let window: StatsWindow

    /// Имя выбранной категории drill-down; `nil` — обзор по категориям.
    let selected: String?

    /// Агрегаты по окнам периода (обратный пейджинг add-stats-period-pager).
    let statsByOffset: [Int: CategoryStatsResult]

    /// Имя категории → `colorArgb` из модели (активные и архивные).
    let categoryColors: [String: Int32]

    init(
        period: StatsPeriod = .week,
        visiblePeriods: [StatsPeriod] = StatsPeriod.entries,
        windowOffset: Int = 0,
        window: StatsWindow = StatsPeriod.week.window(
            today: KotlinDates.todayLocalDate(),
            offset: 0
        ),
        selected: String? = nil,
        statsByOffset: [Int: CategoryStatsResult] = [:],
        categoryColors: [String: Int32] = [:]
    ) {
        self.period = period
        self.visiblePeriods = visiblePeriods
        self.windowOffset = windowOffset
        self.window = window
        self.selected = selected
        self.statsByOffset = statsByOffset
        self.categoryColors = categoryColors
    }
}
