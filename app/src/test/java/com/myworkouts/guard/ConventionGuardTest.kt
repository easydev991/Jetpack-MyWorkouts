package com.myworkouts.guard

import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.io.File

/**
 * Guard-тест конвенций: каждое правило из [ConventionRules] проверяется
 * на реальном дереве репозитория и падает одним списком
 * `файл:строка — сообщение` (этап 4 плана lint-contour). Карта правок
 * при регрессии — сам список нарушений.
 */
class ConventionGuardTest {
    @Test
    fun preview_annotation_attributes_on_real_tree() {
        guard("preview_annotation_attributes", previewAnnotationAttributes(projectFiles()))
    }

    @Test
    fun preview_light_dark_pair_on_real_tree() {
        guard("preview_light_dark_pair", previewLightDarkPair(projectFiles()))
    }

    @Test
    fun preview_coverage_on_real_tree() {
        guard("preview_coverage", previewCoverage(projectFiles()))
    }

    @Test
    fun junit4_not_in_jvm_tests_on_real_tree() {
        guard("junit4_not_in_jvm_tests", junit4NotInJvmTests(projectFiles()))
    }

    @Test
    fun sealed_class_without_state_on_real_tree() {
        guard("sealed_class_without_state", sealedClassWithoutState(projectFiles()))
    }

    @Test
    fun no_bang_bang_on_real_tree() {
        guard("no_bang_bang", noBangBang(projectFiles()))
    }

    @Test
    fun sharing_started_default_on_real_tree() {
        guard("sharing_started_default", sharingStartedDefault(projectFiles()))
    }

    @Test
    fun thread_sleep_in_android_test_on_real_tree() {
        guard("thread_sleep_in_android_test", threadSleepInAndroidTest(projectFiles()))
    }

    @Test
    fun backtick_test_names_on_real_tree() {
        guard("backtick_test_names", backtickTestNames(projectFiles()))
    }

    @Test
    fun log_messages_in_russian_on_real_tree() {
        guard("log_messages_in_russian", logMessagesInRussian(projectFiles()))
    }

    private companion object {
        /** Все Kotlin source set'ы правил: main, flavor-наборы, тесты, ядро. */
        val sourceDirs =
            listOf(
                "app/src/main",
                "app/src/github",
                "app/src/rustore",
                "app/src/test",
                "app/src/testRustore",
                "app/src/androidTest",
                "shared/src/commonMain",
                "shared/src/commonTest"
            )

        /**
         * Все .kt перечисленных source set'ов: путь — от корня репо с `/`,
         * текст — как есть. Корень ищется walk-up от рабочего каталога,
         * как в DomainPurityTest: тесты могут запускаться воркером из app/.
         */
        fun projectFiles(): List<SourceFile> {
            val root = findRepoRoot()
            return sourceDirs
                .map { File(root, it) }
                .filter { it.isDirectory }
                .flatMap { dir ->
                    dir
                        .walkTopDown()
                        .filter { it.isFile && it.extension == "kt" }
                        .map { SourceFile(it.relativeTo(root).path.slashPath(), it.readText()) }
                }.toList()
        }

        fun findRepoRoot(): File {
            var dir: File? = File(System.getProperty("user.dir"))
            while (dir != null) {
                if (File(dir, "app/src/main/java/com/myworkouts").isDirectory) return dir
                dir = dir.parentFile
            }
            error("Корень репозитория не найден вверх от " + System.getProperty("user.dir"))
        }

        fun String.slashPath(): String = replace(File.separatorChar, '/')

        /** Падение одним списком нарушений правила. */
        fun guard(
            ruleId: String,
            violations: List<Violation>
        ) {
            assertTrue(violations.isEmpty()) {
                "Правило $ruleId: ${violations.size} нарушений\n" +
                    violations.sorted().joinToString(separator = "\n") { "  $it" }
            }
        }
    }
}
