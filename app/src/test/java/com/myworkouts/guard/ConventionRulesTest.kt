package com.myworkouts.guard

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/**
 * Юнит-тесты правил конвенций на фикстурах: у каждого правила фикстура
 * с нарушением и чистая фикстура (этап 4 плана lint-contour).
 * Проверка правил на реальном дереве — [ConventionGuardTest].
 */
class ConventionRulesTest {
    // ---------- preview_annotation_attributes ----------

    @Test
    fun preview_annotation_attributes_accepts_complete_annotation() {
        // Given — аннотация с обоими атрибутами и файл вне области правила
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Foo.kt",
                    "@Preview(showBackground = true, locale = \"ru\")\n@Composable\nfun F() {}\n"
                ),
                SourceFile("shared/src/commonTest/Gone.kt", "@Preview\nfun G() {}\n")
            )
        // When
        val violations = previewAnnotationAttributes(files)
        // Then — вне области правила упоминание @Preview не ловится
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun preview_annotation_attributes_reports_missing_attributes() {
        // Given — аннотация без showBackground и locale
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Foo.kt",
                    "@Preview(\n    name = \"Foo\"\n)\n@Composable\nfun F() {}\n"
                )
            )
        // When
        val violations = previewAnnotationAttributes(files)
        // Then — по нарушению на каждый отсутствующий атрибут, строка аннотации
        assertEquals(2, violations.size) { "$violations" }
        assertEquals(listOf(1, 1), violations.map { it.line }) { "$violations" }
        assertTrue(violations.any { "showBackground" in it.message }) { "$violations" }
        assertTrue(violations.any { "locale" in it.message }) { "$violations" }
    }

    // ---------- preview_light_dark_pair ----------

    @Test
    fun preview_light_dark_pair_accepts_stack_and_named_pair() {
        // Given — пара стеком из двух аннотаций и пара по именам в одном файле
        val content =
            """
            @Preview(showBackground = true, locale = "ru")
            @Preview(uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true, locale = "ru")
            @Composable
            fun APreview() {}

            @Preview(name = "B — Light", showBackground = true, locale = "ru")
            @Composable
            fun BLightPreview() {}

            @Preview(uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true, locale = "ru")
            @Composable
            fun BDarkPreview() {}
            """.trimIndent()
        val files = listOf(SourceFile("app/src/main/java/com/myworkouts/Foo.kt", content))
        // When
        val violations = previewLightDarkPair(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun preview_light_dark_pair_reports_unpaired_preview() {
        // Given — одиночное превью: одна аннотация, имя без Light/Dark
        val content =
            """
            @Preview(showBackground = true, locale = "ru")
            @Composable
            fun LonePreview() {}
            """.trimIndent()
        val files = listOf(SourceFile("app/src/main/java/com/myworkouts/Foo.kt", content))
        // When
        val violations = previewLightDarkPair(files)
        // Then
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
        assertTrue("LonePreview" in violations[0].message) { "$violations" }
    }

    // ---------- preview_coverage ----------

    @Test
    fun preview_coverage_accepts_call_in_preview_file_and_own_previews() {
        // Given — компонент без @Preview, вызываемый в файле с превью,
        // и файл с собственным @Preview
        val component =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/components/Foo.kt",
                "@Composable\ninternal fun FooBar(text: String) {}\n"
            )
        val previewFile =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/screens/FooPreview.kt",
                "@Preview(showBackground = true, locale = \"ru\")\n" +
                    "@Composable\nfun FooPreview() {\n    FooBar(\"x\")\n}\n"
            )
        val withOwn =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/screens/Own.kt",
                "@Preview(showBackground = true, locale = \"ru\")\n@Composable\nfun OwnPreview() {}\n"
            )
        // When
        val violations = previewCoverage(listOf(component, previewFile, withOwn))
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun preview_coverage_accepts_helper_and_allowlist() {
        // Given — вызов через хелпер внутри превью-файла и файл из allowlist
        val component =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/components/Bar.kt",
                "@Composable\nfun Bar() {}\n"
            )
        val previewFile =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/screens/BarPreview.kt",
                "private fun PreviewHelper() {\n    Bar()\n}\n\n" +
                    "@Preview(showBackground = true, locale = \"ru\")\n" +
                    "@Composable\nfun BarPreview() {\n    PreviewHelper()\n}\n"
            )
        val allowlisted =
            SourceFile(
                "app/src/main/java/com/myworkouts/ui/screens/root/RootScreen.kt",
                "@Composable\nfun RootScreen() {}\n"
            )
        // When
        val violations = previewCoverage(listOf(component, previewFile, allowlisted))
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun preview_coverage_reports_uncovered_composable() {
        // Given — неприватный @Composable без своего @Preview и без вызова в превью
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/ui/screens/more/Lone.kt",
                    "@Composable\ninternal fun LoneWidget(flag: Boolean) {}\n\n" +
                        "@Composable\nprivate fun Hidden() {}\n"
                )
            )
        // When
        val violations = previewCoverage(files)
        // Then — private не ловится, нарушение на первом composable файла
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
        assertTrue("LoneWidget" in violations[0].message) { "$violations" }
    }

    // ---------- junit4_not_in_jvm_tests ----------

    @Test
    fun junit4_not_in_jvm_tests_accepts_junit5() {
        // Given — только jupiter и kotlin.test в обеих областях правила
        val files =
            listOf(
                SourceFile(
                    "app/src/test/java/com/myworkouts/ModernTest.kt",
                    "import org.junit.jupiter.api.Test\nimport org.junit.jupiter.api.Assertions.assertEquals\n"
                ),
                SourceFile(
                    "shared/src/commonTest/kotlin/com/myworkouts/CoreTest.kt",
                    "import kotlin.test.Test\nimport kotlin.test.assertEquals\n"
                )
            )
        // When
        val violations = junit4NotInJvmTests(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun junit4_not_in_jvm_tests_reports_junit4_import() {
        // Given — импорты org.junit.Test и org.junit.Assert рядом с jupiter
        val files =
            listOf(
                SourceFile(
                    "app/src/test/java/com/myworkouts/OldTest.kt",
                    "import org.junit.Assert.assertEquals\nimport org.junit.Test\n" +
                        "import org.junit.jupiter.api.Test\nimport kotlin.test.assertEquals\n"
                )
            )
        // When
        val violations = junit4NotInJvmTests(files)
        // Then — ровно два JUnit4-импорта, jupiter и kotlin.test не тронуты
        assertEquals(2, violations.size) { "$violations" }
        assertEquals(listOf(1, 2), violations.map { it.line }) { "$violations" }
        assertTrue(violations.all { "JUnit 4" in it.message }) { "$violations" }
    }

    // ---------- sealed_class_without_state ----------

    @Test
    fun sealed_class_without_state_accepts_constructor_and_allowlist() {
        // Given — sealed class с конструктором и allowlist-типы Swift-границы
        val content =
            """
            sealed class WithCtor(
                val id: Int
            )

            sealed interface Fine
            """.trimIndent()
        val allowlisted =
            "sealed class DeleteCategoryError {\n    data object X : DeleteCategoryError()\n}\n"
        val files =
            listOf(
                SourceFile("app/src/main/java/com/myworkouts/Nav.kt", content),
                SourceFile(
                    "shared/src/commonMain/kotlin/com/myworkouts/domain/model/DeleteCategoryError.kt",
                    allowlisted
                )
            )
        // When
        val violations = sealedClassWithoutState(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun sealed_class_without_state_reports_plain_sealed_class() {
        // Given — sealed class без конструктора, сразу с телом
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Bad.kt",
                    "sealed class Bad {\n    data object X : Bad()\n}\n"
                )
            )
        // When
        val violations = sealedClassWithoutState(files)
        // Then
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
        assertTrue("Bad" in violations[0].message) { "$violations" }
    }

    // ---------- no_bang_bang ----------

    @Test
    fun no_bang_bang_reports_operator() {
        // Given — `!!` в коде
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Foo.kt",
                    "val s: String? = null\nval n = s!!.length\n"
                )
            )
        // When
        val violations = noBangBang(files)
        // Then
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(2, violations[0].line) { "$violations" }
    }

    @Test
    fun no_bang_bang_ignores_comments_and_strings() {
        // Given — `!!` только в KDoc и в строковом литерале
        val files =
            listOf(
                SourceFile(
                    "app/src/test/java/com/myworkouts/FooTest.kt",
                    "/** чтение без `!!` */\nval msg = \"без !!\"\nval ok = 1\n"
                )
            )
        // When
        val violations = noBangBang(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    // ---------- sharing_started_default ----------

    @Test
    fun sharing_started_default_accepts_helper_and_allowlisted_eagerly() {
        // Given — стандарт через хелпер и Eagerly из allowlist ExercisesViewModel
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/ui/viewmodel/EntryViewModel.kt",
                    "import kotlinx.coroutines.flow.SharingStarted\n\n" +
                        "val state = SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs())\n"
                ),
                SourceFile(
                    "app/src/main/java/com/myworkouts/ui/viewmodel/ExercisesViewModel.kt",
                    "val preCheck = SharingStarted.Eagerly\n"
                )
            )
        // When
        val violations = sharingStartedDefault(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun sharing_started_default_reports_deviation() {
        // Given — Lazily вместо стандарта
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/ui/viewmodel/OtherViewModel.kt",
                    "val state = SharingStarted.Lazily\n"
                )
            )
        // When
        val violations = sharingStartedDefault(files)
        // Then
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
    }

    // ---------- thread_sleep_in_android_test ----------

    @Test
    fun thread_sleep_in_android_test_reports_call() {
        // Given — Thread.sleep в коде androidTest
        val files =
            listOf(
                SourceFile(
                    "app/src/androidTest/java/com/myworkouts/FooTest.kt",
                    "while (busy) {\n    Thread.sleep(100)\n}\n"
                )
            )
        // When
        val violations = threadSleepInAndroidTest(files)
        // Then
        assertEquals(1, violations.size) { "$violations" }
        assertEquals(2, violations[0].line) { "$violations" }
    }

    @Test
    fun thread_sleep_in_android_test_ignores_comments_and_other_sets() {
        // Given — упоминание в комментариях и в app/src/test (вне области)
        val files =
            listOf(
                SourceFile(
                    "app/src/androidTest/java/com/myworkouts/FooTest.kt",
                    "// не Thread.sleep\n/* Thread.sleep(1) */\n * строка KDoc про Thread.sleep(\nval ok = 1\n"
                ),
                SourceFile(
                    "app/src/test/java/com/myworkouts/FooTest.kt",
                    "Thread.sleep(5)\n"
                )
            )
        // When
        val violations = threadSleepInAndroidTest(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    // ---------- backtick_test_names ----------

    @Test
    fun backtick_test_names_reports_backtick_fun() {
        // Given — backtick-имя в каждой из трёх областей правила
        val files =
            listOf(
                SourceFile("app/src/test/java/com/myworkouts/FooTest.kt", "fun `мое имя`() {}\n"),
                SourceFile("app/src/androidTest/java/com/myworkouts/BarTest.kt", "fun `plain name`() {}\n"),
                SourceFile("shared/src/commonTest/kotlin/com/myworkouts/Baz.kt", "fun `v1 parses`() {}\n")
            )
        // When
        val violations = backtickTestNames(files)
        // Then
        assertEquals(3, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
    }

    @Test
    fun backtick_test_names_ignores_snake_case_comments_and_other_sets() {
        // Given — snake_case имена, упоминание backtick в комментарии и в main
        val files =
            listOf(
                SourceFile(
                    "shared/src/commonTest/kotlin/com/myworkouts/Baz.kt",
                    "// fun `в комментарии`\nfun snake_case_name() {}\n"
                ),
                SourceFile("app/src/main/java/com/myworkouts/Foo.kt", "fun `вне области`() {}\n")
            )
        // When
        val violations = backtickTestNames(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    // ---------- log_messages_in_russian ----------

    @Test
    fun log_messages_in_russian_reports_latin_literal() {
        // Given — Log.x со строковым литералом без кириллицы (второй аргумент)
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Foo.kt",
                    "Log.e(TAG, \"delete failed for id=\$id\", error)\n"
                ),
                SourceFile("app/src/main/java/com/myworkouts/Bar.kt", "Log.w(TAG, \"plain\")\n")
            )
        // When
        val violations = logMessagesInRussian(files)
        // Then
        assertEquals(2, violations.size) { "$violations" }
        assertEquals(1, violations[0].line) { "$violations" }
    }

    @Test
    fun log_messages_in_russian_ignores_cyrillic_interpolation_and_comments() {
        // Given — кириллица, литерал с интерполяции, не-литерал, комментарий
        // и файл вне области правила
        val files =
            listOf(
                SourceFile(
                    "app/src/main/java/com/myworkouts/Foo.kt",
                    "Log.e(TAG, \"Не удалось удалить: \${error.message}\")\n" +
                        "Log.e(TAG, \"\$logMessage, \${error.message}\")\n" +
                        "Log.e(TAG, logMessage)\n" +
                        "// Log.e(TAG, \"latin in comment\")\n"
                ),
                SourceFile("app/src/test/java/com/myworkouts/FooTest.kt", "Log.e(TAG, \"latin\")\n")
            )
        // When
        val violations = logMessagesInRussian(files)
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    // ---------- dynamic_resources_kept ----------

    @Test
    fun dynamic_resources_kept_accepts_glob_covered_name_keys() {
        // Given — getIdentifier в androidMain и nameKey-литералы, покрытые glob-паттерном
        val files =
            listOf(
                SourceFile(
                    "shared/src/androidMain/java/com/myworkouts/Foo.kt",
                    "val id = context.resources.getIdentifier(key, \"string\", pkg)\n"
                ),
                SourceFile(
                    "shared/src/commonMain/java/com/myworkouts/Template.kt",
                    "StandardExerciseTemplate(nameKey = \"exercise_pullups\", iconNumber = 13)\n" +
                        "StandardExerciseTemplate(nameKey = \"exercise_squats\", iconNumber = 18)\n"
                )
            )
        // When
        val violations = dynamicResourcesKept(files, listOf("@string/exercise_*"))
        // Then
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }

    @Test
    fun dynamic_resources_kept_reports_missing_keep_file() {
        // Given — getIdentifier используется, keep-паттернов нет (keep.xml отсутствует)
        val files =
            listOf(
                SourceFile(
                    "shared/src/androidMain/java/com/myworkouts/Foo.kt",
                    "val id = context.resources.getIdentifier(key, \"string\", pkg)\n"
                )
            )
        // When
        val violations = dynamicResourcesKept(files, keepPatterns = emptyList())
        // Then — нарушение в keep.xml с упоминанием resource shrinker
        assertEquals(1, violations.size) { "$violations" }
        assertEquals("app/src/main/res/raw/keep.xml", violations[0].file) { "$violations" }
        assertTrue("shrinker" in violations[0].message) { "$violations" }
    }

    @Test
    fun dynamic_resources_kept_reports_uncovered_name_key() {
        // Given — один ключ покрыт точным паттерном, второй не покрыт ни одним
        val files =
            listOf(
                SourceFile(
                    "shared/src/androidMain/java/com/myworkouts/Foo.kt",
                    "val id = context.resources.getIdentifier(key, \"string\", pkg)\n"
                ),
                SourceFile(
                    "shared/src/commonMain/java/com/myworkouts/Template.kt",
                    "StandardExerciseTemplate(nameKey = \"exercise_pullups\", iconNumber = 13)\n" +
                        "StandardExerciseTemplate(nameKey = \"exercise_squats\", iconNumber = 18)\n"
                )
            )
        // When
        val violations =
            dynamicResourcesKept(files, listOf("@string/exercise_pullups", "@string/icon_*"))
        // Then — нарушение ровно по непокрытому ключу
        assertEquals(1, violations.size) { "$violations" }
        assertTrue("exercise_squats" in violations[0].message) { "$violations" }
    }

    @Test
    fun dynamic_resources_kept_ignores_files_without_get_identifier() {
        // Given — динамического резолва нет; getIdentifier в комментарии замаскирован
        val files =
            listOf(
                SourceFile(
                    "shared/src/androidMain/java/com/myworkouts/Foo.kt",
                    "// getIdentifier(key, \"string\", pkg)\nval id = 0\n"
                ),
                SourceFile(
                    "shared/src/commonMain/java/com/myworkouts/Template.kt",
                    "StandardExerciseTemplate(nameKey = \"exercise_pullups\", iconNumber = 13)\n"
                )
            )
        // When
        val violations = dynamicResourcesKept(files, keepPatterns = emptyList())
        // Then — правило молчит: без динамического резолва keep не требуется
        assertTrue(violations.isEmpty()) { "Чистая фикстура дала нарушения: $violations" }
    }
}
