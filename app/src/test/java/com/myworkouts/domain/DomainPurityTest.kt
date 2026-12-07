package com.myworkouts.domain

import com.myworkouts.guard.CommentStripper
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.io.File

/**
 * Guard-тест чистоты домена (образец — JetpackDays `f45c78da`).
 *
 * **СТАТУС: зелёный**: домен не зависит от
 * `android`/`androidx`/`data`/`crash`/`analytics`/`ui`/`navigation`/`R`/
 * `BuildConfig`. Вспыхнувшее при регрессии падение служит картой работ.
 *
 * Сканирует текст всех `.kt` в `domain/` на запрещённые зависимости —
 * и `import X`, и голое FQN (`android.util.Log.e(...)` без import),
 * поэтому сканируется текст файла, а не только import-строки.
 * Комментарии (включая KDoc) и содержимое строковых литералов вырезаются —
 * упоминания платформенных типов там легальны или ложноположительны.
 *
 * Каталог домена: `commonMain` `:shared` — переезд домена в `:shared`
 * завершён (change move-domain-to-common-main, design D5).
 *
 * Список запрещённых префиксов ниже должен оставаться синхронным
 * с правилом чистоты домена в `AGENTS.md`.
 */
class DomainPurityTest {
    @Test
    fun domain_does_not_depend_on_android_and_app_layers() {
        // Given
        val domainDirs = findDomainDirs()
        // When
        val violations =
            domainDirs
                .flatMap { domainDir ->
                    domainDir
                        .walkTopDown()
                        .filter { it.isFile && it.extension == "kt" }
                        .flatMap { file -> violationsIn(file, domainDir) }
                }.toList()
        // Then
        assertTrue(violations.isEmpty()) {
            "Домен протекает платформенными зависимостями: ${violations.size} нарушений\n" +
                violations.sorted().joinToString(separator = "\n") { "  $it" }
        }
    }

    private companion object {
        /**
         * Запрещённые префиксы в тексте доменных исходников — и как `import X`,
         * и как голое FQN. `kotlin*`/`kotlinx*`/`java.*`/`com.myworkouts.domain.*`
         * разрешены (см. план, роадмап фазы 2). Слои `data/`, `crash/`,
         * `analytics/`, `ui/`, `navigation/`, `di/` запрещены — домен не знает
         * ни о платформенных зависимостях, ни о слоях приложения.
         */
        val forbiddenPrefixes =
            listOf(
                "android.",
                "androidx.",
                "com.myworkouts.BuildConfig",
                "com.myworkouts.R",
                "com.myworkouts.data.",
                "com.myworkouts.crash.",
                "com.myworkouts.analytics.",
                "com.myworkouts.ui.",
                "com.myworkouts.navigation.",
                "com.myworkouts.di."
            )

        /**
         * Каталог домена `domain/` вверх от рабочего каталога: shared-путь
         * commonMain; walk-up нужен, когда тесты запускаются воркером из
         * `app/` (cwd не корень репо). Ошибка — если каталог не найден.
         */
        fun findDomainDirs(): List<File> {
            val candidates = LinkedHashSet<File>()
            val relativePath = "shared/src/commonMain/kotlin/com/myworkouts/domain"
            var dir: File? = File(System.getProperty("user.dir"))
            while (dir != null) {
                File(dir, relativePath)
                    .takeIf { it.isDirectory }
                    ?.let { candidates.add(it) }
                dir = dir.parentFile
            }
            if (candidates.isEmpty()) {
                error(
                    "Каталог domain/ не найден вверх от " +
                        System.getProperty("user.dir")
                )
            }
            return candidates.toList()
        }

        fun violationsIn(
            file: File,
            domainDir: File
        ): List<String> {
            val stripped = CommentStripper().strip(file.readText())
            val relativePath = file.relativeToDomain(domainDir)
            return stripped
                .lines()
                .flatMapIndexed { lineIndex, line ->
                    forbiddenPrefixes.flatMap { prefix ->
                        matchPositions(line, prefix).map { "$relativePath:${lineIndex + 1}" }
                    }
                }
        }

        private fun File.relativeToDomain(domainDir: File): String =
            relativeTo(domainDir).path.replace(File.separatorChar, '/')

        /**
         * Позиции вхождения [prefix], не являющиеся частью более длинного имени:
         * `kotlinx.android.` не должен ловиться как `android.`, поэтому вхождение
         * пропускается, если перед ним буква/цифра/`_`/`.`. Правая граница
         * (после префикса не буква/цифра/`_`) применяется только к префиксам
         * без хвостовой точки — защита от `com.myworkouts.R` → `…Repository`;
         * префиксы с хвостовой точкой матчатся как есть (после точки в реальном
         * коде всегда идентификатор).
         */
        fun matchPositions(
            line: String,
            prefix: String
        ): List<Int> {
            val checkRightBoundary = !prefix.endsWith(".")
            val positions = mutableListOf<Int>()
            var index = line.indexOf(prefix)
            while (index >= 0) {
                val prev = if (index == 0) ' ' else line[index - 1]
                val next = line.getOrElse(index + prefix.length) { ' ' }
                val insideLongerName = isIdentifierChar(prev) || prev == '.'
                val rightOk = !checkRightBoundary || !isIdentifierChar(next)
                if (!insideLongerName && rightOk) positions.add(index)
                index = line.indexOf(prefix, index + 1)
            }
            return positions
        }

        private fun isIdentifierChar(c: Char): Boolean = c.isLetterOrDigit() || c == '_'
    }
}
