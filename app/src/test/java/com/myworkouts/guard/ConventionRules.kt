package com.myworkouts.guard

// Правила конвенций проекта как функции: на вход — список исходников
// ([SourceFile] — путь от корня репо с `/`, полный текст), на выходе —
// список нарушений «файл, строка, сообщение». Каждое правило — одна
// небольшая функция; фикстурные тесты — [ConventionRulesTest], проверка
// на реальном дереве — [ConventionGuardTest].

/** Исходный файл для правил: путь от корня репо с `/` и полный текст. */
internal data class SourceFile(
    val path: String,
    val content: String
)

/** Нарушение конвенции: файл, строка (с 1), сообщение на русском. */
internal data class Violation(
    val file: String,
    val line: Int,
    val message: String
) : Comparable<Violation> {
    override fun toString(): String = "$file:$line — $message"

    override fun compareTo(other: Violation): Int =
        compareValuesBy(this, other, { it.file }, { it.line }, { it.message })
}

private const val PREVIEW_TOKEN = "@Preview"
private const val FUN_KEYWORD = "fun"
private const val NIGHT_MODE_MARKER = "UI_MODE_NIGHT_YES"
private const val LIGHT_SUFFIX = "LightPreview"
private const val DARK_SUFFIX = "DarkPreview"

private val WHITESPACE = Regex("\\s+")
private val JUNIT4_IMPORT =
    Regex("""import\s+org\.junit\.(?:Assert|Test|Before|After|Rule|Ignore|runner)(?:\.|\s*$)""")
private val SEALED_CLASS_WITHOUT_CTOR = Regex("""\bsealed\s+class\s+(\w+)\s*\{""")
private val COMPOSABLE_FUN =
    Regex("""@Composable(?:\s+(?:internal|public|suspend|override|expect|actual))*\s+fun\s+(\w+)""")
private val CALL_SITE = Regex("""\b(\w+)\s*\(""")
private val PREVIEW_COVERAGE_DIRS = listOf("/ui/components/", "/ui/screens/")
private val PREVIEW_COVERAGE_ALLOWLIST =
    listOf("ui/screens/root/", "ui/screens/exercises/ExerciseMenuHelpers.kt")

// Allowlist решения 5 (план lint-contour): типы потребляются Swift-стороной
// через .shared — конверсия в sealed interface меняла бы экспортируемый тип.
private val SEALED_ALLOWLIST = setOf("DeleteCategoryError", "DeleteExerciseError")

private val JVM_TEST_DIRS = listOf("app/src/test/", "shared/src/commonTest/")

// Правило dynamic_resources_kept: динамический резолв ресурсов и keep-паттерны
private val GET_IDENTIFIER_CALL = Regex("""getIdentifier\s*\(""")
private val NAME_KEY_LITERAL = Regex("""nameKey\s*=\s*"([^"]+)"""")
private const val KEEP_XML = "app/src/main/res/raw/keep.xml"

// Гейт dynamic_resources_kept смотрит только на release-исходники, к которым
// применяется resource shrinker. getIdentifier в тестах (androidTest) release
// не угрожает: без фильтра keep.xml оставался бы обязательным из-за тестов,
// даже когда main-код чист.
private val RELEASE_SOURCE_DIRS =
    listOf("app/src/main/", "app/src/github/", "app/src/rustore/", "shared/src/androidMain/")

// Области backtick_test_names: все тестовые source set'ы, включая androidTest.
private val TEST_SOURCE_DIRS =
    listOf("app/src/test/", "app/src/testRustore/", "app/src/androidTest/", "shared/src/commonTest/")
private val BACKTICK_FUN = Regex("""\bfun\s+`""")

private val BANG_BANG_DIRS =
    listOf(
        "app/src/main/",
        "app/src/github/",
        "app/src/rustore/",
        "app/src/test/",
        "app/src/testRustore/",
        "app/src/androidTest/",
        "shared/src/commonMain/",
        "shared/src/commonTest/",
        "shared/src/androidMain/"
    )

// Правило log_messages_in_russian: Log.x(тег, "литерал"...) — второй аргумент
// строковый литерал. Литералы, начинающиеся с интерполяции $…/${…}, не
// проверяются (не содержательный русский текст решает переменная).
private val LOG_CALL = Regex("""Log\.[ewidv]\(\s*[^,()]+,\s*"((?:[^"\\]|\\.)*)"([^)]|\n)*\)""")
private val CYRILLIC = Regex("""[А-Яа-яЁё]""")
private val BLOCK_COMMENT = Regex("""/\*.*?\*/""")

/**
 * `preview_annotation_attributes` (область app/src/main): каждая
 * `@Preview(` содержит `showBackground = true` и `locale = "ru"`.
 * Исходник читается как есть: атрибуты живут в строковых литералах,
 * стриппер их замаскировал бы. Форма без скобок правилом не ловится
 * (упоминания в комментариях вида `` `@Preview` `` неотличимы от кода);
 * голая аннотация в дереве отсутствует, парность ловит другое правило.
 */
internal fun previewAnnotationAttributes(files: List<SourceFile>): List<Violation> =
    files
        .filter { it.path.startsWith("app/src/main/") }
        .flatMap { file ->
            previewAnnotations(file.content, quoteAware = true)
                .filter { it.openParen }
                .flatMap { block -> missingPreviewAttributes(file, block.args, block.start) }
        }

private fun missingPreviewAttributes(
    file: SourceFile,
    args: String,
    annotationStart: Int
): List<Violation> {
    val compact = args.replace(WHITESPACE, "")
    val line = lineOf(file.content, annotationStart)
    val violations = mutableListOf<Violation>()
    if ("showBackground=true" !in compact) {
        violations += Violation(file.path, line, "в @Preview нет showBackground = true")
    }
    if ("locale=\"ru\"" !in compact) {
        violations += Violation(file.path, line, "в @Preview нет locale = \"ru\"")
    }
    return violations
}

/**
 * `preview_light_dark_pair` (область app/src/main): пара закреплена, если
 * функция содержит стек из двух аннотаций (светлая + UI_MODE_NIGHT_YES),
 * либо имя оканчивается на LightPreview/DarkPreview и в файле есть
 * противоположная пара. Работает на stripped-исходнике: нужны только
 * кодовые элементы (UI_MODE_NIGHT_YES, имена функций), упоминания
 * `@Preview` в комментариях замаскированы; номера строк стриппер сохраняет.
 */
internal fun previewLightDarkPair(files: List<SourceFile>): List<Violation> =
    files
        .filter { it.path.startsWith("app/src/main/") }
        .flatMap { file -> unpairedPreviews(file) }

private fun unpairedPreviews(file: SourceFile): List<Violation> {
    val stripped = CommentStripper().strip(file.content)
    val funs = previewFuns(stripped)
    val names = funs.mapNotNullTo(HashSet()) { it.name }
    return funs.map { f -> pairViolation(file, f, names) }.filterNotNull()
}

private fun pairViolation(
    file: SourceFile,
    f: PreviewFun,
    names: Set<String>
): Violation? =
    when {
        f.name == null -> Violation(file.path, f.line, "@Preview стоит не перед функцией")
        isStackedPair(f.argTexts) || hasNamedCounterpart(f.name, names) -> null
        else ->
            Violation(
                file.path,
                f.line,
                "у превью ${f.name} нет тёмной пары: стек из двух @Preview " +
                    "(светлая + $NIGHT_MODE_MARKER) или имена $LIGHT_SUFFIX/$DARK_SUFFIX"
            )
    }

private fun isStackedPair(argTexts: List<String>): Boolean =
    argTexts.size >= 2 && argTexts.any { NIGHT_MODE_MARKER in it }

private fun hasNamedCounterpart(
    name: String,
    names: Set<String>
): Boolean =
    when {
        name.endsWith(LIGHT_SUFFIX) -> name.removeSuffix(LIGHT_SUFFIX) + DARK_SUFFIX in names
        name.endsWith(DARK_SUFFIX) -> name.removeSuffix(DARK_SUFFIX) + LIGHT_SUFFIX in names
        else -> false
    }

/**
 * `preview_coverage` (app/src/main, ui/components и ui/screens): файл с
 * неприватными @Composable и без своего @Preview считается покрытым, если
 * хотя бы один его composable вызывается в файле с @Preview-функциями —
 * прямо или через хелпер внутри этого файла (вызов хелпера в превью
 * покрывает composable, вызываемый в теле хелпера: транзитивный разбор
 * через тела экранов не нужен). Allowlist — ui/screens/root/ (три файла
 * каркаса навигации) и ExerciseMenuHelpers.kt (ContextMenuList рендерится
 * только в long-press-меню экранов).
 */
internal fun previewCoverage(files: List<SourceFile>): List<Violation> {
    val stripped =
        files
            .filter { it.path.startsWith("app/src/main/") }
            .associate { it.path to CommentStripper().strip(it.content) }
    val callNamesInPreviewFiles =
        stripped
            .filterValues { PREVIEW_TOKEN in it }
            .values
            .flatMap { text -> CALL_SITE.findAll(text).map { it.groupValues[1] } }
            .toSet()
    return stripped.entries
        .filter { (path, _) ->
            PREVIEW_COVERAGE_DIRS.any { it in path } &&
                PREVIEW_COVERAGE_ALLOWLIST.none { path.contains(it) }
        }.flatMap { (path, text) -> uncoveredComposables(path, text, callNamesInPreviewFiles) }
}

private fun uncoveredComposables(
    path: String,
    text: String,
    callNamesInPreviewFiles: Set<String>
): List<Violation> {
    val composables = COMPOSABLE_FUN.findAll(text).toList()
    val covered =
        PREVIEW_TOKEN in text ||
            composables.isEmpty() ||
            composables.any { it.groupValues[1] in callNamesInPreviewFiles }
    if (covered) return emptyList()
    return composables.map {
        Violation(
            path,
            lineOf(text, it.range.first),
            "файл без превью: composable ${it.groupValues[1]} не вызывается ни в одном превью-файле"
        )
    }
}

/**
 * `junit4_not_in_jvm_tests` (области app/src/test, shared/src/commonTest):
 * нет импортов JUnit 4 — org.junit.Assert/Test/Before/After/Rule/Ignore/runner;
 * org.junit.jupiter разрешён.
 */
internal fun junit4NotInJvmTests(files: List<SourceFile>): List<Violation> =
    files
        .filter { file -> JVM_TEST_DIRS.any { file.path.startsWith(it) } }
        .flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            stripped.lines().flatMapIndexed { idx, line ->
                if (JUNIT4_IMPORT.containsMatchIn(line.trim())) {
                    listOf(Violation(file.path, idx + 1, "импорт JUnit 4 в JVM-тестах запрещён: ${line.trim()}"))
                } else {
                    emptyList()
                }
            }
        }

/**
 * `sealed_class_without_state` (области app/src/main, shared/src/commonMain):
 * `sealed class X {` без конструктора — нарушение; иерархии объявляются
 * `sealed interface` (см. Conventions в AGENTS.md). Allowlist — типы
 * Swift-границы, см. [SEALED_ALLOWLIST].
 */
internal fun sealedClassWithoutState(files: List<SourceFile>): List<Violation> =
    files
        .filter {
            it.path.startsWith("app/src/main/") || it.path.startsWith("shared/src/commonMain/")
        }.flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            stripped.lines().flatMapIndexed { idx, line ->
                SEALED_CLASS_WITHOUT_CTOR
                    .findAll(line)
                    .map { it.groupValues[1] }
                    .filter { it !in SEALED_ALLOWLIST }
                    .map { name ->
                        Violation(
                            file.path,
                            idx + 1,
                            "sealed class $name без состояния — используйте sealed interface"
                        )
                    }.toList()
            }
        }

/**
 * `no_bang_bang` (все Kotlin source set'ы приложения и ядра): `!!` вне
 * строковых литералов и комментариев. detekt 1.23 UnsafeCallOnNullableType
 * требует type resolution и молча пропускает `!!` — проверка живёт здесь
 * (решение владельца 08.12, перенос из этапа 3 плана lint-contour).
 */
internal fun noBangBang(files: List<SourceFile>): List<Violation> =
    files
        .filter { file -> BANG_BANG_DIRS.any { file.path.startsWith(it) } }
        .flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            stripped.lines().flatMapIndexed { idx, line ->
                if ("!!" in line) {
                    listOf(Violation(file.path, idx + 1, "`!!` запрещён — checkNotNull/?.let/?:"))
                } else {
                    emptyList()
                }
            }
        }

/**
 * `sharing_started_default` (app/src/main, пакет ui/viewmodel):
 * SharingStarted используется только как
 * WhileSubscribed(defaultSubscriptionTimeoutMs()) — хелпер
 * ui/viewmodel/SubscriptionTimeout.kt. Allowlist — ExercisesViewModel.kt
 * с двумя Eagerly и обоснованием в KDoc (решение 9 плана lint-contour).
 */
internal fun sharingStartedDefault(files: List<SourceFile>): List<Violation> =
    files
        .filter { it.path.startsWith("app/src/main/") && "/ui/viewmodel/" in it.path }
        .flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            stripped.lines().flatMapIndexed { idx, line ->
                listOfNotNull(sharingViolation(file, idx + 1, line))
            }
        }

/**
 * `thread_sleep_in_android_test` (область app/src/androidTest):
 * `Thread.sleep(` вне комментариев и строковых литералов. Ожидание в
 * UI-тестах — composeTestRule.waitUntil (правило навыка kotlin-ui-testing).
 */
internal fun threadSleepInAndroidTest(files: List<SourceFile>): List<Violation> =
    files
        .filter { it.path.startsWith("app/src/androidTest/") }
        .flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            stripped.lines().flatMapIndexed { idx, line ->
                // // и /* */ стриппер уже погасил; остаются строки-продолжения
                // KDoc, начинающиеся с `*`.
                val trimmed = line.trim()
                if (!trimmed.startsWith("*") && "Thread.sleep(" in line) {
                    listOf(
                        Violation(
                            file.path,
                            idx + 1,
                            "Thread.sleep в UI-тесте запрещён — используйте composeTestRule.waitUntil"
                        )
                    )
                } else {
                    emptyList()
                }
            }
        }

/**
 * `dynamic_resources_kept`: динамический резолв ресурсов через
 * `getIdentifier` невидим resource shrinker'у — в release
 * (`isShrinkResources = true`) такие строки вырезаются, `getIdentifier`
 * возвращает 0 и приложение падает при запуске (прецедент: краш 1.4.0
 * на `exercise_*`, [StandardExercises]). При наличии динамического
 * резолва в любом main-исходнике правило требует: (1) файл
 * `app/src/main/res/raw/keep.xml` с непустым `tools:keep`;
 * (2) каждый литерал `nameKey = "…"` покрыт хотя бы одним keep-паттерном
 * (glob с `*`). [keepPatterns] — содержимое `tools:keep` из keep.xml,
 * читает [ConventionGuardTest] с реального дерева (само правило —
 * чистая функция для фикстур).
 */
internal fun dynamicResourcesKept(
    files: List<SourceFile>,
    keepPatterns: List<String>
): List<Violation> {
    val violations = mutableListOf<Violation>()
    if (
        files.none { file ->
            RELEASE_SOURCE_DIRS.any(file.path::startsWith) &&
                GET_IDENTIFIER_CALL.containsMatchIn(CommentStripper().strip(file.content))
        }
    ) {
        return violations
    }
    if (keepPatterns.isEmpty()) {
        violations +=
            Violation(
                KEEP_XML,
                1,
                "getIdentifier используется в main-исходниках, но keep.xml с tools:keep " +
                    "не найден — resource shrinker вырежет динамические строки в release"
            )
    }
    // Скан литералов по строкам сырого исходника: комментарии отсекаются
    // (в KDoc правил встречаются примеры nameKey = "…"), литералы видны —
    // значение ключа живёт внутри строки.
    val keyViolations =
        files.flatMap { file ->
            file.content.lines().flatMapIndexed { idx, raw ->
                val line = BLOCK_COMMENT.replace(raw, "").trim()
                if (line.startsWith("//") || line.startsWith("*") || line.startsWith("/*")) {
                    emptyList()
                } else {
                    NAME_KEY_LITERAL
                        .findAll(line)
                        .map { it.groupValues[1] }
                        .filter { key -> keepPatterns.none { pattern -> globMatches(pattern, key) } }
                        .map { key ->
                            Violation(
                                file.path,
                                idx + 1,
                                "ключ nameKey=\"$key\" не покрыт ни одним tools:keep-паттерном в keep.xml"
                            )
                        }.toList()
                }
            }
        }
    violations += keyViolations
    return violations
}

/** Глоб-сопоставление keep-паттерна (`@string/exercise_*`) с ключом ресурса. */
private fun globMatches(
    pattern: String,
    value: String
): Boolean = globToRegex(pattern).matches(value)

/** Glob keep.xml (`*` — любая подстрока) → Regex по имени ресурса без типа. */
private fun globToRegex(pattern: String): Regex =
    // Regex.escape = Pattern.quote (\Q…\E): эскейпнутые части, склеенные .* —
    // звёздочки паттерна; на пустых частях \Q\E матчит пустоту
    Regex(pattern.substringAfterLast('/').split("*").joinToString(".*") { Regex.escape(it) })

/**
 * `backtick_test_names` (все тестовые source set'ы, решение 7 плана
 * lint-contour): имена функций в обратных кавычках запрещены. Kotlin/Native
 * отвергает запятые в backtick-именах, JVM принимает — единый формат
 * snake_case безопаснее для KMP (правило навыка kotlin-testing).
 */
internal fun backtickTestNames(files: List<SourceFile>): List<Violation> =
    files
        .filter { file -> TEST_SOURCE_DIRS.any { file.path.startsWith(it) } }
        .flatMap { file ->
            val stripped = CommentStripper().strip(file.content)
            BACKTICK_FUN
                .findAll(stripped)
                .map {
                    Violation(
                        file.path,
                        lineOf(stripped, it.range.first),
                        "имя теста в backticks запрещено — snake_case без кавычек"
                    )
                }.toList()
        }

/**
 * `log_messages_in_russian` (область app/src/main): второй аргумент
 * `Log.x(тег, "…")` — строковый литерал с кириллицей. Литералы, начинающиеся
 * с интерполяции `$…`/`${…}`, не проверяются — содержательный текст решает
 * переменная (как `"$logMessage, …"` в ExercisesViewModel.kt). Работает по
 * строкам сырого исходника: содержимое литералов нужно правилу, стриппер их
 * маскирует; целые строковые комментарии отсекаются.
 */
internal fun logMessagesInRussian(files: List<SourceFile>): List<Violation> =
    files
        .filter { it.path.startsWith("app/src/main/") }
        .flatMap { file ->
            file.content.lines().flatMapIndexed { idx, raw ->
                // Блочные комментарии (в т.ч. однострочные /* … */) вырезаются,
                // чтобы лог-литерал в комментарии не дал ложного срабатывания;
                // многострочные отсекаются по началу строки (/* или *).
                val stripped = BLOCK_COMMENT.replace(raw, "")
                val line = stripped.trim()
                if (line.startsWith("//") || line.startsWith("*") || line.startsWith("/*")) {
                    emptyList()
                } else {
                    LOG_CALL
                        .findAll(stripped)
                        .flatMap { match ->
                            val literal = match.groupValues[1]
                            if (literal.startsWith("$") || CYRILLIC.containsMatchIn(literal)) {
                                emptyList()
                            } else {
                                listOf(
                                    Violation(
                                        file.path,
                                        idx + 1,
                                        "сообщение Log должно быть на русском: ${match.value}"
                                    )
                                )
                            }
                        }.toList()
                }
            }
        }

private fun sharingViolation(
    file: SourceFile,
    line: Int,
    code: String
): Violation? {
    if (code.trim().startsWith("import ") || "SharingStarted." !in code) return null
    val compact = code.replace(WHITESPACE, "")
    val standard = "SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs())" in compact
    val allowlisted =
        file.path.endsWith("/ExercisesViewModel.kt") && "SharingStarted.Eagerly" in compact
    return if (!standard && !allowlisted) {
        Violation(
            file.path,
            line,
            "SharingStarted — только WhileSubscribed(defaultSubscriptionTimeoutMs()); " +
                "Eagerly — allowlist ExercisesViewModel.kt"
        )
    } else {
        null
    }
}

// ---------- Разбор @Preview-аннотаций (для правил preview_*) ----------

/**
 * Аннотация @Preview: позиция `@`, позиция после аннотации, текст аргументов
 * (пустой у аннотации без скобок), признак скобок. Предназначена для
 * stripped-исходника — упоминания @Preview в комментариях и литералах
 * уже замаскированы; для сырого исходника используется только правилом
 * атрибутов, отсекающим форму без скобок (см. KDoc правила).
 */
internal data class PreviewAnnotation(
    val start: Int,
    val end: Int,
    val args: String,
    val openParen: Boolean
)

/**
 * Все @Preview-аннотации (в том числе без скобок). [quoteAware] включает
 * пропуск строковых литералов при подсчёте скобок — нужен для сырого
 * исходника (скобки внутри литералов); на stripped-исходнике литералы
 * замаскированы, но открывающие кавычки стриппер оставляет видимыми —
 * quote-пропуск там уводит поиск за закрывающую скобку.
 */
private fun previewAnnotations(
    content: String,
    quoteAware: Boolean
): List<PreviewAnnotation> {
    val annotations = mutableListOf<PreviewAnnotation>()
    var i = 0
    while (true) {
        val start = content.indexOf(PREVIEW_TOKEN, i)
        if (start < 0) return annotations
        val afterToken = start + PREVIEW_TOKEN.length
        if (isIdentifierPart(content.getOrNull(afterToken))) {
            // @PreviewParameter и прочие имена с общим префиксом — не наша аннотация.
            i = afterToken
            continue
        }
        val open = skipWhitespace(content, afterToken)
        if (open < content.length && content[open] == '(') {
            val close = matchingParen(content, open, quoteAware)
            annotations += PreviewAnnotation(start, close + 1, content.substring(open + 1, close), true)
            i = close + 1
        } else {
            annotations += PreviewAnnotation(start, afterToken, "", false)
            i = afterToken
        }
    }
}

/** Функция с @Preview-стеком: имя (null — после стека не `fun`), строка начала стека, тексты аргументов стека. */
internal data class PreviewFun(
    val name: String?,
    val line: Int,
    val argTexts: List<String>
)

/** Группирует @Preview-аннотации по следующим за стеком функциям. */
private fun previewFuns(content: String): List<PreviewFun> {
    val funs = mutableListOf<PreviewFun>()
    var stack = mutableListOf<PreviewAnnotation>()
    var stackFun = -1
    for (annotation in previewAnnotations(content, quoteAware = false)) {
        val funIdx = funIndexAfter(content, annotation.end)
        if (stack.isNotEmpty() && funIdx == stackFun) {
            stack += annotation
        } else {
            addPreviewFun(funs, stack, stackFun, content)
            stack = mutableListOf(annotation)
            stackFun = funIdx
        }
    }
    addPreviewFun(funs, stack, stackFun, content)
    return funs
}

private fun addPreviewFun(
    funs: MutableList<PreviewFun>,
    stack: List<PreviewAnnotation>,
    funIdx: Int,
    content: String
) {
    if (stack.isEmpty()) return
    val name = if (funIdx >= 0) funNameAt(content, funIdx) else null
    funs += PreviewFun(name, lineOf(content, stack.first().start), stack.map { it.args })
}

/**
 * Позиция `fun` после стека аннотаций: пропускаются whitespace, другие
 * аннотации и модификаторы-идентификаторы (`internal`, `private`, …);
 * любой иной токен останавливает скан. -1 — `fun` не нашли.
 */
private fun funIndexAfter(
    content: String,
    from: Int
): Int {
    var k = skipWhitespace(content, from)
    var result = -1
    while (k < content.length && result < 0) {
        when {
            content[k] == '@' -> k = skipAnnotation(content, k)
            content.startsWith(FUN_KEYWORD, k) &&
                !isIdentifierPart(content.getOrNull(k + FUN_KEYWORD.length)) -> result = k
            isIdentifierPart(content[k]) -> k = skipIdentifier(content, k)
            else -> k = content.length
        }
        k = skipWhitespace(content, k)
    }
    return result
}

/** Позиция после runs идентификаторных символов с [from]. */
private fun skipIdentifier(
    content: String,
    from: Int
): Int {
    var k = from
    while (k < content.length && isIdentifierPart(content[k])) k++
    return k
}

/** Пропускает аннотацию `@Имя` с необязательными аргументами в скобках; возвращает позицию после неё. */
private fun skipAnnotation(
    content: String,
    at: Int
): Int {
    var k = at + 1
    while (k < content.length && isIdentifierPart(content[k])) k++
    val open = skipWhitespace(content, k)
    if (open < content.length && content[open] == '(') k = matchingParen(content, open, quoteAware = false) + 1
    return k
}

private fun funNameAt(
    content: String,
    funIdx: Int
): String {
    var k = skipWhitespace(content, funIdx + FUN_KEYWORD.length)
    val start = k
    while (k < content.length && isIdentifierPart(content[k])) k++
    return content.substring(start, k)
}

// ---------- Текстовые утилиты ----------

/** Номер строки (с 1) для позиции [index]. */
private fun lineOf(
    content: String,
    index: Int
): Int = content.substring(0, index.coerceAtMost(content.length)).count { it == '\n' } + 1

private fun skipWhitespace(
    content: String,
    from: Int
): Int {
    var k = from
    while (k < content.length && content[k].isWhitespace()) k++
    return k
}

/**
 * Позиция закрывающей `)` для открывающей на [open]. При [quoteAware]
 * строковые литералы пропускаются при подсчёте скобок; иначе кавычка —
 * обычный символ (stripped-исходник: открывающие кавычки литералов
 * остаются видимыми, и quote-пропуск уводил бы поиск за скобку).
 * Незакрытая скобка — до конца файла.
 */
private fun matchingParen(
    content: String,
    open: Int,
    quoteAware: Boolean
): Int {
    var depth = 0
    var k = open
    while (k < content.length) {
        when (content[k]) {
            '"' -> if (quoteAware) k = skipString(content, k)
            '(' -> depth++
            ')' -> {
                depth--
                if (depth == 0) return k
            }
        }
        k++
    }
    return content.length
}

/** Позиция закрывающей кавычки строки, открытой символом `"` на [open]; escape `\"` пропускается. */
private fun skipString(
    content: String,
    open: Int
): Int {
    var k = open + 1
    while (k < content.length) {
        when (content[k]) {
            '\\' -> k++
            '"' -> return k
        }
        k++
    }
    return content.length
}

private fun isIdentifierPart(c: Char?): Boolean = c != null && (c.isLetterOrDigit() || c == '_')
