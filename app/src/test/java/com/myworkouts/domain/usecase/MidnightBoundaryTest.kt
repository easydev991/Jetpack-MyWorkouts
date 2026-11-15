package com.myworkouts.domain.usecase

import com.myworkouts.domain.model.EntryWithExercise
import com.myworkouts.domain.model.ExerciseMeasuredBy
import kotlinx.datetime.DateTimeUnit
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalTime
import kotlinx.datetime.TimeZone
import kotlinx.datetime.atTime
import kotlinx.datetime.minus
import kotlinx.datetime.plus
import kotlinx.datetime.toInstant
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/**
 * Граница суток (design D4): страховка ±1 дня при переезде статистики на
 * kotlinx-datetime — конвертация epoch millis → календарный день в
 * системной зоне должна совпадать с прежним java.time-поведением.
 * Записи 23:59:59 / 00:00:01 — соседние дни (серия непрерывна, корзины
 * окон раздельны), `today` на дне после последней записи — серия ещё
 * жива (Pending), окно периода корректно пересекает полночь и границу
 * месяца.
 */
class MidnightBoundaryTest {
    private val zone = TimeZone.currentSystemDefault()
    private val today = LocalDate(2026, 9, 14)

    /** Epoch millis записи в заданное время даты (23:59:59, 00:00:01). */
    private fun millis(
        date: LocalDate,
        time: LocalTime
    ): Long =
        date
            .atTime(time)
            .toInstant(zone)
            .toEpochMilliseconds()

    private fun entry(
        id: Long,
        date: Long
    ): EntryWithExercise =
        EntryWithExercise(
            id = id,
            exerciseId = 1L,
            exerciseName = "Подтягивания",
            category = "PULL",
            measuredBy = ExerciseMeasuredBy.REPS,
            sets = 3,
            reps = 10,
            durationSec = null,
            date = date
        )

    @Test
    fun entryDay_splits_2359_and_0001_into_adjacent_days() {
        // Given — записи в последнюю секунду дня и первую секунду следующего
        val beforeMidnight = entry(1L, millis(LocalDate(2026, 9, 13), LocalTime(23, 59, 59)))
        val afterMidnight = entry(2L, millis(LocalDate(2026, 9, 14), LocalTime(0, 0, 1)))
        // When — календарные дни обеих записей
        val dayBefore = entryDay(beforeMidnight, zone)
        val dayAfter = entryDay(afterMidnight, zone)
        // Then — дни различны и соседние, не сливаются в один
        assertEquals(LocalDate(2026, 9, 13), dayBefore)
        assertEquals(LocalDate(2026, 9, 14), dayAfter)
        assertEquals(LocalDate(2026, 9, 13).plus(1, DateTimeUnit.DAY), dayAfter)
    }

    @Test
    fun streak_spans_midnight_without_gap() {
        // Given — тренировки вчера в 23:59:59 и сегодня в 00:00:01
        val entries =
            listOf(
                entry(1L, millis(today.minus(1, DateTimeUnit.DAY), LocalTime(23, 59, 59))),
                entry(2L, millis(today, LocalTime(0, 0, 1)))
            )
        // When
        val result = computeStreaks(entries, today)
        // Then — дни соседние: серия 2 без разрыва, сегодня тренировка есть
        assertEquals(2, result.currentStreak)
        assertEquals(2, result.recordStreak)
        assertTrue(result.workedOutToday)
    }

    @Test
    fun today_on_next_day_after_last_entry_keeps_streak_pending() {
        // Given — последняя запись вчера в 23:59:59, today — следующий день
        val entries = listOf(entry(1L, millis(today.minus(1, DateTimeUnit.DAY), LocalTime(23, 59, 59))))
        // When
        val result = computeStreaks(entries, today)
        // Then — серия жива (вчерашний день ещё не «пропущен»), сегодня
        // тренировки нет — карточка Pending
        assertEquals(1, result.currentStreak)
        assertEquals(1, result.recordStreak)
        assertFalse(result.workedOutToday)
    }

    @Test
    fun window_crosses_midnight_month_boundary() {
        // Given — окно недели, today — первый день марта: окно пересекает
        // полночь и границу месяца
        val marchFirst = LocalDate(2026, 3, 1)
        // When
        val current = StatsPeriod.WEEK.window(marchFirst)
        // Then — старт в феврале, конец сегодня, обе границы включительно
        assertEquals(LocalDate(2026, 2, 23), current.start)
        assertEquals(LocalDate(2026, 3, 1), current.end)
        assertEquals(LocalDate(2026, 2, 23).plus(6, DateTimeUnit.DAY), current.end)
    }

    @Test
    fun stats_windows_split_entries_straddling_midnight() {
        // Given — записи вокруг полуночи (вчера 23:59:59, сегодня 00:00:01),
        // период «день»: записи обязаны попасть в разные окна
        val entries =
            listOf(
                entry(1L, millis(today.minus(1, DateTimeUnit.DAY), LocalTime(23, 59, 59))),
                entry(2L, millis(today, LocalTime(0, 0, 1)))
            )
        // When
        val windows = computeCategoryStatsWindows(entries, StatsPeriod.DAY, today)
        // Then — ключи 0..1 без дыр, запись после полуночи — в актуальном окне
        assertEquals(setOf(0, 1), windows.keys)
        val todayBucket = windows.getValue(0)
        val yesterdayBucket = windows.getValue(1)
        assertEquals(
            LocalDate(2026, 9, 14),
            todayBucket.drillGroups
                .getValue("PULL")
                .single()
                .date
        )
        assertEquals(
            LocalDate(2026, 9, 13),
            yesterdayBucket.drillGroups
                .getValue("PULL")
                .single()
                .date
        )
        assertEquals(
            listOf(2L),
            todayBucket.drillGroups
                .getValue("PULL")
                .flatMap { it.entries }
                .map { it.id }
        )
        assertEquals(
            listOf(1L),
            yesterdayBucket.drillGroups
                .getValue("PULL")
                .flatMap { it.entries }
                .map { it.id }
        )
    }
}
