import SharedKit

/// Демо-данные превью экранов «Обзора» (namespace со static-функциями,
/// паритет DurationFormatter): детерминированные состояния без ViewModel —
/// переиспользуются превью контейнера OverviewScreen. Не для рантайма.
enum OverviewDemoData {
    /// Демо-состояние «Статистики» для превью: доли категорий по подходам,
    /// суммы упражнений и записи drill-down — донат, легенда и списки
    /// рендерятся как в рантайме; ключи карты 0..windowOffset без дыр
    /// (контракт D2).
    static func demoStatsState(
        period: StatsPeriod,
        selected: String? = nil,
        visiblePeriods: [StatsPeriod] = StatsPeriod.entries,
        windowOffset: Int = 0
    ) -> StatsUiState {
        let today = KotlinDates.todayLocalDate()
        let dayMillis = { (date: LocalDate) in Int64(date.toEpochDays()) * 86_400_000 }
        let colors = StandardCategoriesKt.standardCategories.reduce(into: [:]) { result, category in
            result[category.name] = category.colorArgb
        }
        let demoTotals: [CategoryTotal] = [
            CategoryTotal(category: "PUSH", totalSets: 6),
            CategoryTotal(category: "CORE", totalSets: 5),
            CategoryTotal(category: "PULL", totalSets: 4),
            CategoryTotal(category: "CARDIO", totalSets: 2)
        ]
        let demoExerciseTotals: [String: [ExerciseTotal]] = [
            "PUSH": [
                ExerciseTotal(exerciseName: "Отжимания", totalSets: 3),
                ExerciseTotal(exerciseName: "Отжимания на брусьях", totalSets: 3)
            ],
            "CORE": [
                ExerciseTotal(exerciseName: "Скручивания", totalSets: 3),
                ExerciseTotal(exerciseName: "Планка", totalSets: 2)
            ],
            "PULL": [ExerciseTotal(exerciseName: "Подтягивания", totalSets: 4)],
            "CARDIO": [ExerciseTotal(exerciseName: "Бег", totalSets: 2)]
        ]
        let demoDrillGroups: [String: [DrillDateGroup]] = [
            "PUSH": [
                DrillDateGroup(
                    date: today,
                    entries: [demoEntry(id: 1, name: "Отжимания", category: "PUSH", measurement: (3, 15, nil), dayMillis: dayMillis(today))]
                ),
                DrillDateGroup(
                    date: today.minus(value: 1, unit: DateTimeUnit.companion.DAY),
                    entries: [demoEntry(
                        id: 2,
                        name: "Отжимания на брусьях",
                        category: "PUSH",
                        measurement: (3, 10, nil),
                        dayMillis: dayMillis(today) - 86_400_000
                    )]
                )
            ],
            "PULL": [
                DrillDateGroup(
                    date: today,
                    entries: [demoEntry(
                        id: 3,
                        name: "Подтягивания",
                        category: "PULL",
                        measurement: (4, 10, nil),
                        dayMillis: dayMillis(today)
                    )]
                )
            ],
            "CORE": [
                DrillDateGroup(
                    date: today,
                    entries: [
                        demoEntry(id: 4, name: "Скручивания", category: "CORE", measurement: (3, 12, nil), dayMillis: dayMillis(today)),
                        demoEntry(id: 5, name: "Планка", category: "CORE", measurement: (2, nil, 90), dayMillis: dayMillis(today))
                    ]
                )
            ],
            "CARDIO": [
                DrillDateGroup(
                    date: today,
                    entries: [demoEntry(id: 6, name: "Бег", category: "CARDIO", measurement: (2, nil, 1800), dayMillis: dayMillis(today))]
                )
            ]
        ]
        return StatsUiState(
            period: period,
            visiblePeriods: visiblePeriods,
            windowOffset: windowOffset,
            window: period.window(today: today, offset: Int32(windowOffset)),
            selected: selected,
            statsByOffset: (0 ... windowOffset).reduce(into: [:]) { result, offset in
                result[offset] = offset == windowOffset
                    ? CategoryStatsResult(
                        categoryTotals: demoTotals,
                        exerciseTotals: demoExerciseTotals,
                        drillGroups: demoDrillGroups
                    )
                    : CategoryStatsResult(categoryTotals: [], exerciseTotals: [:], drillGroups: [:])
            },
            categoryColors: colors
        )
    }

    /// Детерминированная волна уровней 0..4, окно заканчивается сегодня.
    static func demoHeatmap(period: ActivityPeriod) -> [HeatmapDayData] {
        let today = KotlinDates.todayLocalDate()
        return (0 ..< period.days).map { index in
            let level = Int32((abs(sin(Double(index) * 0.7 + 1.3)) * 5).rounded(.down)).clampedToHeatmapLevel()
            return HeatmapDayData(
                date: today.minus(value: period.days - 1 - index, unit: DateTimeUnit.companion.DAY),
                count: level,
                level: level
            )
        }
    }

    /// Демо-запись drill-down: REPS при [measurement.reps], иначе TIME по
    /// [measurement.durationSec].
    private static func demoEntry(
        id: Int64,
        name: String,
        category: String,
        measurement: (sets: Int32, reps: Int32?, durationSec: Int32?),
        dayMillis: Int64
    ) -> EntryWithExercise {
        let (sets, reps, durationSec) = measurement
        return EntryWithExercise(
            id: id,
            exerciseId: id,
            exerciseName: name,
            iconNumber: nil,
            category: category,
            measuredBy: reps != nil ? ExerciseMeasuredBy.reps : ExerciseMeasuredBy.time,
            exerciseComment: nil,
            sets: sets,
            reps: reps.map { KotlinInt(int: $0) },
            durationSec: durationSec.map { KotlinInt(int: $0) },
            weightKg: nil,
            comment: nil,
            date: dayMillis
        )
    }
}

private extension Int32 {
    /// Уровень хитмапа 0..4.
    func clampedToHeatmapLevel() -> Int32 {
        self < 0 ? 0 : (self > 4 ? 4 : self)
    }
}
