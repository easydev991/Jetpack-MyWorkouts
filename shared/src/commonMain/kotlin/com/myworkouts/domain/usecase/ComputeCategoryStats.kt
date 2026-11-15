package com.myworkouts.domain.usecase

import com.myworkouts.domain.model.EntryWithExercise
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.daysUntil
import kotlinx.datetime.toLocalDateTime
import kotlin.math.roundToInt
import kotlin.time.Instant

/** Доля категории в донате: сумма подходов её записей за период. */
data class CategoryTotal(
    val category: String,
    val totalSets: Int = 0
)

/**
 * Суммы одного упражнения для легенды drill-down — те же единицы, что у
 * [CategoryTotal]; доля и сортировка — по `totalSets`.
 */
data class ExerciseTotal(
    val exerciseName: String,
    val totalSets: Int = 0
)

/** Записи одного дня drill-down. */
data class DrillDateGroup(
    val date: LocalDate,
    val entries: List<EntryWithExercise>
)

/**
 * Полный расчёт вкладки «Статистика» за период (overview-screen, design
 * Decision 4 + overview-stats-time-support Decision 1–2): доли категорий,
 * суммы упражнений по категориям и записи каждой категории по датам.
 *
 * @property categoryTotals Категории с подходами > 0, убывание подходов
 * @property exerciseTotals Упражнения категории с подходами > 0, убывание
 * @property drillGroups Все записи категории (оба типа измерения) по датам, убывание
 */
data class CategoryStatsResult(
    val categoryTotals: List<CategoryTotal>,
    val exerciseTotals: Map<String, List<ExerciseTotal>>,
    val drillGroups: Map<String, List<DrillDateGroup>>
)

/**
 * Календарный день записи (epoch millis → LocalDate), паттерн
 * `groupEntriesByDate` главного экрана. [Instant] — `kotlin.time.Instant`:
 * тайпалиас `kotlinx.datetime.Instant` в 0.7.1 deprecated (в 0.8.0 удалён),
 * extensions kotlinx-datetime объявлены на актуальном типе (design D3).
 */
fun entryDay(
    entry: EntryWithExercise,
    zone: TimeZone
): LocalDate = Instant.fromEpochMilliseconds(entry.date).toLocalDateTime(zone).date

/**
 * Процент строки легенды от базы её уровня (overview-periods-and-shares,
 * design D6): целое, округление до ближайшего целого (`roundToInt`);
 * сумма процентов строк может отличаться от 100 % — это допустимо по
 * спеке и не «чинится». База — сумма `totalSets` отображаемых строк
 * уровня: у уровня категорий — общая, в drill-down — своя у каждой
 * категории. Вырожденная нулевая база (строки не показываются) — 0.
 */
@Suppress("MagicNumber") // 100.0 — перевод доли в процент (overview-periods-and-shares, design D6)
fun percentOf(
    totalSets: Int,
    baseSets: Int
): Int = if (baseSets <= 0) 0 else (totalSets * 100.0 / baseSets).roundToInt()

/**
 * Рассчитывает вкладку «Статистика» (overview-screen, design Decision 4
 * + overview-stats-time-support Decision 1): чистая функция, `today` —
 * параметром. Доли доната и сортировка — по сумме подходов, TIME- и
 * REPS-записи наравне. Актуальное окно периода — смещение 0
 * (add-stats-period-pager, design D2): делегирует [computeCategoryStatsWindows].
 */
fun computeCategoryStats(
    entries: List<EntryWithExercise>,
    period: StatsPeriod,
    today: LocalDate
): CategoryStatsResult = computeCategoryStatsWindows(entries, period, today).getValue(0)

/**
 * Агрегаты вкладки «Статистика» по окнам периода одним проходом
 * (add-stats-period-pager, design D2): окна — непересекающаяся разбивка
 * прошлого, поэтому запись с отставанием `k` календарных дней от сегодня
 * принадлежит ровно одному окну — смещению `k / [StatsPeriod.days]`
 * (целочисленное деление). Записи с датой позже сегодня отбрасываются до
 * раскладки — как фильтр `day > today`: иначе отрицательное
 * отставание («завтра») при делении дало бы смещение 0 и попало бы в
 * актуальное окно. Ключи карты — все смещения `0..maxOffset` включительно
 * (`maxOffset` — максимальное смещение среди записей ≤ today): окно без
 * записей даёт пустой [CategoryStatsResult], а не отсутствующий ключ; если
 * записей с датой ≤ today нет — карта содержит единственный ключ `0` с
 * пустым результатом, чтобы делегирование актуального окна всегда находило
 * запись карты. Внутри корзины доли и сортировки — как в
 * [computeCategoryStats] до делегирования (общий хелпер
 * [aggregateCategoryStats]).
 */
fun computeCategoryStatsWindows(
    entries: List<EntryWithExercise>,
    period: StatsPeriod,
    today: LocalDate
): Map<Int, CategoryStatsResult> {
    val zone = TimeZone.currentSystemDefault()
    val buckets = mutableMapOf<Int, MutableList<EntryWithExercise>>()
    for (entry in entries) {
        val day = entryDay(entry, zone)
        if (day > today) continue
        val offset = day.daysUntil(today) / period.days
        buckets.getOrPut(offset) { mutableListOf() }.add(entry)
    }
    val maxOffset = buckets.keys.maxOrNull() ?: 0
    return (0..maxOffset).associateWith { offset ->
        aggregateCategoryStats(buckets[offset].orEmpty(), zone)
    }
}

/**
 * Агрегация одной корзины (одного окна) — общий хелпер
 * [computeCategoryStatsWindows], тело прежнего [computeCategoryStats]:
 * доли категорий, суммы упражнений по категориям и записи каждой категории
 * по датам. Доли и сортировки не менялись.
 */
private fun aggregateCategoryStats(
    entries: List<EntryWithExercise>,
    zone: TimeZone
): CategoryStatsResult {
    val categoryTotals =
        entries
            .groupBy { it.category }
            .map { (category, list) ->
                CategoryTotal(
                    category = category,
                    totalSets = list.sumOf { it.sets }
                )
            }.filter { it.totalSets > 0 }
            .sortedWith(compareByDescending<CategoryTotal> { it.totalSets }.thenBy { it.category })
    val exerciseTotals =
        entries
            .groupBy { it.category }
            .mapValues { (_, list) ->
                list
                    .groupBy { it.exerciseName }
                    .map { (name, perExercise) ->
                        ExerciseTotal(
                            exerciseName = name,
                            totalSets = perExercise.sumOf { it.sets }
                        )
                    }.filter { it.totalSets > 0 }
                    .sortedWith(
                        compareByDescending<ExerciseTotal> { it.totalSets }
                            .thenBy { it.exerciseName }
                    )
            }
    val drillGroups =
        entries
            .groupBy { it.category }
            .mapValues { (_, categoryEntries) ->
                categoryEntries
                    .groupBy { entryDay(it, zone) }
                    .map { (day, dayEntries) ->
                        DrillDateGroup(
                            date = day,
                            entries = dayEntries
                        )
                    }.sortedByDescending { it.date }
            }
    return CategoryStatsResult(categoryTotals, exerciseTotals, drillGroups)
}
