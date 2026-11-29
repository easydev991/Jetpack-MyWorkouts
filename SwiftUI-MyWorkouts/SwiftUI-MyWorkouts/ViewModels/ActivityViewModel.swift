import Foundation
import Observation
import SharedKit

// MARK: - Состояние карточки серии (паритет StreakCardState.kt)

/// Режим отображения карточки серии во вкладке «Активность» (паритет
/// StreakCardState.kt): `active` — стрик идёт (тренировка сегодня),
/// `pending` — вчера была тренировка, сегодня ещё не продлили, `lost` —
/// день без тренировки уже прошёл, стрик сломан.
enum StreakCardState {
    case active
    case pending
    case lost
}

// MARK: - UiState (паритет ActivityUiState.kt)

/// UI State вкладки «Активность» (паритет ActivityUiState.kt): серии и
/// хитмап.
struct ActivityUiState {
    /// Текущая серия тренировок, дней.
    var streakDays: Int32 = 0

    /// Рекордная серия, дней.
    var recordStreakDays: Int32 = 0

    /// Режим отображения карточки серии.
    var streakState: StreakCardState = .active

    /// Окно хитмапа.
    var period: ActivityPeriod = .month

    /// Видимые периоды пикера по дате самой ранней тренировки; дефолт — все.
    var visiblePeriods: [ActivityPeriod] = ActivityPeriod.entries

    /// Ячейки хитмапа (уровни 0..4), старт на понедельнике.
    var heatmap: [HeatmapDayData] = []
}

// MARK: - ViewModel

/// ViewModel вкладки «Активности» — sub-state `OverviewViewModel` по design
/// D3: серии и уровни хитмапа считаются ядром (`ComputeStreaksKt` /
/// `ComputeHeatmapLevelsKt`) от реактивного списка записей, окно хитмапа —
/// пользовательское состояние VM.
@Observable
final class ActivityViewModel {
    private(set) var uiState = ActivityUiState()

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider

    private let entriesCollector = ReactiveFlowCollector()

    private var activityPeriod: ActivityPeriod = .month
    private var entries: [EntryWithExercise] = []
    private var hasLoaded = false

    /// Сегодняшний день расчётов (системная зона) — фиксируется на жизнь VM.
    private let today: LocalDate

    init(
        repository: RoomWorkoutDataRepository,
        analyticsProvider: AnalyticsProvider
    ) {
        self.repository = repository
        self.analyticsProvider = analyticsProvider
        self.today = KotlinDates.todayLocalDate()
        // Все свойства инициализированы — можно замыкать self.
        entriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.entries = (value as? NSArray) as? [EntryWithExercise] ?? []
            self.hasLoaded = true
            refresh()
        }
        repository.entriesWithExercise().collect(collector: entriesCollector) { _ in }
        refresh()
    }

    deinit {
        entriesCollector.isStopped = true
    }

    /// Меняет окно хитмапа (аналитика `month|quarter|halfyear|year`, паритет
    /// selectActivityPeriod).
    func selectActivityPeriod(_ period: ActivityPeriod) {
        analyticsProvider.log(event: .UserAction(
            action: .SELECT_ACTIVITY_PERIOD,
            value: period.name.lowercased()
        ))
        activityPeriod = period
        refresh()
    }

    // MARK: - Приватно

    /// Состояние собирается от текущих записей (паритет combine Android-VM).
    private func refresh() {
        guard hasLoaded else { return }
        // Зона одна на весь пересчёт: на iOS каждый вызов
        // currentSystemDefault перечитывает TZif-файл с диска.
        let zone = TimeZone.companion.currentSystemDefault()
        let visibleActivity = VisiblePeriodsKt.visibleActivityPeriods(
            earliest: entries
                .map { ComputeCategoryStatsKt.entryDay(entry: $0, zone: zone) }
                .min { $0.toEpochDays() < $1.toEpochDays() },
            today: today
        )
        let period = Self.clampPeriod(activityPeriod, visible: visibleActivity, hasData: !entries.isEmpty)
        let streaks = ComputeStreaksKt.computeStreaks(entries: entries, today: today)
        let streakState: StreakCardState = if streaks.currentStreak == 0 {
            .lost
        } else if streaks.workedOutToday {
            .active
        } else {
            .pending
        }
        uiState = ActivityUiState(
            streakDays: streaks.currentStreak,
            recordStreakDays: streaks.recordStreak,
            streakState: streakState,
            period: period,
            visiblePeriods: visibleActivity,
            heatmap: ComputeHeatmapLevelsKt.computeHeatmapLevels(
                entries: entries,
                period: period,
                today: today
            )
        )
    }

    /// Выбранный период скрылся — самый длинный видимый, иначе выбор
    /// без изменений (паритет clampPeriod Android-VM).
    private static func clampPeriod(
        _ selected: ActivityPeriod,
        visible: [ActivityPeriod],
        hasData: Bool
    ) -> ActivityPeriod {
        if !hasData || visible.contains(selected) {
            return selected
        }
        return visible.last ?? selected
    }
}
