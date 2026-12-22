import SharedKit

// MARK: - UiState (паритет ActivityUiState.kt)

/// UI State вкладки «Активность» (паритет ActivityUiState.kt): серии и
/// хитмап.
struct ActivityUiState {
    /// Текущая серия тренировок, дней.
    let streakDays: Int32

    /// Рекордная серия, дней.
    let recordStreakDays: Int32

    /// Режим отображения карточки серии.
    let streakState: StreakCardState

    /// Окно хитмапа.
    let period: ActivityPeriod

    /// Видимые периоды пикера по дате самой ранней тренировки; дефолт — все.
    let visiblePeriods: [ActivityPeriod]

    /// Ячейки хитмапа (уровни 0..4), старт на понедельнике.
    let heatmap: [HeatmapDayData]

    init(
        streakDays: Int32 = 0,
        recordStreakDays: Int32 = 0,
        streakState: StreakCardState = .active,
        period: ActivityPeriod = .month,
        visiblePeriods: [ActivityPeriod] = ActivityPeriod.entries,
        heatmap: [HeatmapDayData] = []
    ) {
        self.streakDays = streakDays
        self.recordStreakDays = recordStreakDays
        self.streakState = streakState
        self.period = period
        self.visiblePeriods = visiblePeriods
        self.heatmap = heatmap
    }
}
