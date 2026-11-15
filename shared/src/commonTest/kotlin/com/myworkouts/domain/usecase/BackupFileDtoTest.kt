// detekt-globs **/test/** не покрывают src/commonTest/kotlin — FunctionNaming
// подавлен осознанно: backtick-имена — стиль тестов проекта (ktlint_standard_
// function-naming отключён в .editorconfig).
@file:Suppress("FunctionNaming")

package com.myworkouts.domain.usecase

import com.myworkouts.domain.model.BackupEntry
import com.myworkouts.domain.model.BackupSettings
import com.myworkouts.domain.model.Category
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.model.OverviewTab
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

/**
 * Формат файла резервной копии (задача 1.2 change'а move-domain-to-common-main):
 * round-trip [buildBackupJson] → [parseBackupJson] и толерантный парсинг
 * недоверенного файла — страховка миграции домена на весь её срок (design D1).
 */
class BackupFileDtoTest {
    @Test
    fun `round trip сохраняет каталог и настройки`() {
        val exercises =
            listOf(
                Exercise(
                    id = 7L,
                    name = "Жим",
                    category = "PUSH",
                    isCustom = true,
                    comment = null,
                    createdAt = 1_000L
                )
            )
        val categories = listOf(Category(id = 2L, name = "Грудь", colorArgb = -65536, isCustom = false))
        val settings =
            BackupSettings(
                tabVisibility = mapOf(OverviewTab.RECORDS to false, OverviewTab.ACTIVITY to true),
                lastOverviewTab = OverviewTab.RECORDS
            )
        val entries =
            listOf(
                ExerciseEntry(
                    id = 11L,
                    exerciseId = 7L,
                    workoutId = null,
                    date = 86_400_000L,
                    sets = 4,
                    reps = 10,
                    weightKg = 12.5,
                    durationSec = null,
                    comment = "Вечер",
                    createdAt = 86_400_050L,
                    modifiedAt = 86_400_100L
                )
            )

        val json =
            buildBackupJson(
                exercises = exercises,
                entries = entries,
                settings = settings,
                categories = categories
            )
        val parsed = parseBackupJson(json)

        // Маппинг парсера (design D9): у категорий isCustom=true и id=0,
        // у упражнений id=0, связь записи с каталогом — по имени упражнения.
        assertEquals(listOf(exercises.first().copy(id = 0L)), parsed.exercises)
        assertEquals(listOf(categories.first().copy(id = 0L, isCustom = true)), parsed.categories)
        assertEquals(
            listOf(
                BackupEntry(
                    exerciseName = "Жим",
                    date = 86_400_000L,
                    sets = 4,
                    reps = 10,
                    weightKg = 12.5,
                    durationSec = null,
                    comment = "Вечер",
                    createdAt = 86_400_050L
                )
            ),
            parsed.entries
        )
        assertEquals(settings, parsed.settings)
    }

    @Test
    fun `версии 1 и 2 парсятся`() {
        val v1 = parseBackupJson(backupJson(version = 1))
        val v2 = parseBackupJson(backupJson(version = 2))
        assertEquals("Жим", v1.exercises.single().name)
        assertEquals("Жим", v2.exercises.single().name)
        assertEquals("Жим", v1.entries.single().exerciseName)
        assertEquals("Жим", v2.entries.single().exerciseName)
    }

    @Test
    fun `неподдерживаемая версия отвергается`() {
        val exception = assertFailsWith<BackupException> { parseBackupJson(backupJson(version = 3)) }
        assertEquals(BackupError.INVALID_FILE, exception.error)
    }

    @Test
    fun `неизвестные поля игнорируются`() {
        val json =
            """
            {
              "version": 1,
              "unknownTop": true,
              "exercises": [
                {
                  "name": "Жим", "category": "PUSH", "measuredBy": "REPS",
                  "isCustom": false, "createdAt": 1, "unknownExercise": "x"
                }
              ],
              "entries": [
                {"exerciseName": "Жим", "date": 2, "sets": 3, "createdAt": 4, "unknownEntry": 5}
              ],
              "categories": [
                {"name": "Грудь", "colorArgb": -65536, "isArchived": false, "unknownCategory": null}
              ]
            }
            """.trimIndent()
        val parsed = parseBackupJson(json)
        assertEquals("Жим", parsed.exercises.single().name)
        assertEquals("Грудь", parsed.categories.single().name)
        assertEquals("Жим", parsed.entries.single().exerciseName)
    }

    @Test
    fun `неверно типизированный блок settings игнорируется`() {
        val notAnObject = parseBackupJson(backupJson(version = 2, settings = "\"settings\": \"повреждено\""))
        assertNull(notAnObject.settings)

        val brokenVisibility =
            """
            "settings": {"overviewTabVisibility": "junk", "lastOverviewTab": "STATS"}
            """.trimIndent()
        val parsedBroken = parseBackupJson(backupJson(version = 2, settings = brokenVisibility))
        assertEquals(emptyMap(), parsedBroken.settings?.tabVisibility)
        assertEquals(OverviewTab.STATS, parsedBroken.settings?.lastOverviewTab)

        val nonBooleanTab =
            """
            "settings": {"overviewTabVisibility": {"STATS": "yes"}, "lastOverviewTab": "RECORDS"}
            """.trimIndent()
        val parsedNonBoolean = parseBackupJson(backupJson(version = 2, settings = nonBooleanTab))
        assertEquals(emptyMap(), parsedNonBoolean.settings?.tabVisibility)
        assertEquals(OverviewTab.RECORDS, parsedNonBoolean.settings?.lastOverviewTab)

        val objectInLastTab =
            """
            "settings": {"overviewTabVisibility": {"RECORDS": false}, "lastOverviewTab": {"x": 1}}
            """.trimIndent()
        val parsedObject = parseBackupJson(backupJson(version = 2, settings = objectInLastTab))
        assertEquals(mapOf(OverviewTab.RECORDS to false), parsedObject.settings?.tabVisibility)
        assertEquals(OverviewTab.STATS, parsedObject.settings?.lastOverviewTab)
    }

    /** Минимальный валидный файл бэкапа; settings при задании подставляется в JSON как есть. */
    private fun backupJson(
        version: Int,
        settings: String? = null
    ): String {
        val settingsBlock = settings?.let { ", $it" }.orEmpty()
        return """
            {
              "version": $version,
              "exercises": [
                {"name": "Жим", "category": "PUSH", "measuredBy": "REPS", "isCustom": false, "createdAt": 1}
              ],
              "entries": [{"exerciseName": "Жим", "date": 2, "sets": 3, "createdAt": 4}]$settingsBlock
            }
            """.trimIndent()
    }
}
