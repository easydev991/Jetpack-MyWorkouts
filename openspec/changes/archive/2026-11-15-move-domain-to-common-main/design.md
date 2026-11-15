# Design

## D1 — порядок этапов: страховка перед переписыванием

Порядок строго: commonTest (долг 4.1) → `kotlinx-io` в бэкапе →
`kotlinx-datetime` в статистике → расформирование `jvmDomain`. DTO-тесты
(п.1) пишутся ДО переписывания стримового ввода/вывода бэкапа (п.2):
формат бэкапа не меняется,
round-trip-тест остаётся зелёным через всю миграцию и служит страховкой;
golden-тесты `org.json` остаются в `app/src/test` как независимый эталон
(наследие design D4 фазы 1).

## D2 — `kotlinx-io`: типы стримов и обёртки в `:app`

`openStream`-лямбды меняют тип: `suspend () -> OutputStream?` →
`suspend () -> Sink?`, `suspend () -> InputStream?` →
`suspend () -> Source?` (`kotlinx.io`). Оба use-case-файла при этом
переезжают из `jvmDomain` в `commonMain` — замена `java.io` на
`kotlinx.io` снимает единственную преграду для iOS-компиляции.
Вызывающие в `:app` продолжают
открывать платформенные стримы (SAF/ContentResolver) и оборачивают их
JVM-extensions `asSink()`/`asSource()` — правки точечные, только в
местах вызова экспорта/импорта. Для обёрток `:app` подключает
`kotlinx-io-core` как зависимость — implementation-зависимость `:shared`
наружу не экспортируется (наследие design D2 фазы 1; симметрично
`kotlinx-datetime` в D3). Внутри use-case'ов чтение/запись идут
через `kotlinx.io` API; тесты на `ByteArray*Stream` заменяются на
`Buffer()` (in-memory `Source`/`Sink`), чтение байтов —
`Source.readByteArray()`. Golden-тесты остаются JVM и
переходят на `Source`-вход — эталонная сверка с `org.json` сохраняется.

## D3 — `kotlinx-datetime`: сигнатуры и зоны

Замены по 6 файлам статистики: `java.time.LocalDate` →
`kotlinx.datetime.LocalDate`, `java.time.Instant` →
`kotlinx.datetime.Instant`, `ZoneId.systemDefault()` →
`TimeZone.currentSystemDefault()` (`kotlinx.datetime.TimeZone`).
Модели уже KMP-чистые (`ExerciseEntry.date` — epoch millis `Long`),
поэтому java-time-поверхность — только сигнатуры compute-функций
(`computeStreaks(entries, today: LocalDate)`, extension
`StatsPeriod.window` из файла `StatsWindow.kt`,
`entryDay`) и их вызовах (`mergeBackup` java.time не касается). Вызывающие адаптируются
точечно: `OverviewViewModel` (`today = LocalDate.now()` →
`Clock.System.todayIn(TimeZone.currentSystemDefault())`,
`entryDay(it, ZoneId.systemDefault())` → `TimeZone`-вариант), цепочка
`OverviewUiState`/`StatsScreen`, `StatsWindowFormatter` (читает
`StatsWindow.start/end` java.time-членами — `format(DateTimeFormatter)`,
`month.getDisplayName(TextStyle, Locale)`; kotlinx-типов этого API
нет — файл остаётся на `java.time`, конвертация kotlinx → java
точечно на границе вызова), `ActivityScreen` (`YearMonth.from(it.date)`
в `MonthsHeader`, demo-конструкции `singleTrainingHeatmap`/`demoHeatmap`
— остаётся на `java.time`, конвертация kotlinx → java и обратно
точечно на границе), androidTest `ActivityScreenTest` (`heatmapOf`
строит `HeatmapDayData(date = ...)`) и `StatsScreenTest` (фикстуры
`window(LocalDate.now(), offset)` и дат на `LocalDate`) —
существующие JVM-тесты вызывателей — 7 файлов
`app/src/test/.../domain/usecase/` (`Compute*Test`,
`VisiblePeriodsTest`, `StatsWindowTest`), плюс
`StatsWindowFormatterTest` и `OverviewViewModelTest` — по
факту компиляции. `:app` подключает `kotlinx-datetime` как зависимость;
ui-уровень с `java.time` не мигрирует (объём — см. proposal, What
Changes) — его срок придёт с переездом VM (решение 14.11: VM сначала
на Swift).

## D4 — риск ±1 дня на границе суток

Семантика зон сохраняется: обе стороны (`ZoneId.systemDefault()` и
`TimeZone.currentSystemDefault()`) — системная зона устройства, конвертация
epoch millis → календарный день идентична. «До» миграции страховкой
служит существующий набор JVM-тестов статистики; после миграции —
новые JVM-тесты границы суток (задача 3.4, пишутся уже на
kotlinx-типах): запись в 23:59:59 и 00:00:01,
`today` на другом дне относительно последней записи, переход через
полночь в `window`. Достаточно JVM-прогона `:app` (дата-логика не
зависит от платформы); iOS-прогон commonTest добавляется задачей 1.

## D5 — расформирование `jvmDomain` и hierarchy template

После переезда файлов удаляется source set `jvmDomain` — вместе с ним
исчезают последние ручные `dependsOn`, и дефолтный hierarchy template
применится сам: warning «Not Applied Correctly» уходит, `iosMain`
создаётся KGP автоматически (пустой; содержимое — на iOS-конверте).
Это предпочтительнее явного `applyDefaultHierarchyTemplate=false`:
конфигурация возвращается к конвенции KMP без лишнего флага.
detekt `source.setFrom` — без `jvmDomain` (+ `commonTest` остаётся,
NO-SOURCE-скип не нужен — каталог появится в задаче 1).

## D6 — гейты и отчёты

`make test` остаётся на `:shared:testAndroidHostTest` — commonTest
исполняется на android-таргете (вариантной `testDebugUnitTest` в
single-variant KMP-плагине AGP 9 нет); в цели `test` макрос `run_tests`
получает второй вызов — прогон `test_report.py` по
`shared/build/test-results`.
`failOnNoDiscoveredTests` снимается в задаче 1. iOS-гейт
(`:shared:compileKotlinIosArm64/…SimulatorArm64`) после расформирования
`jvmDomain` компилирует весь домен — главный детектор `java.*`-протечек.
Detekt-лимит `maxIssues: 5` не повышается; новые предупреждения
исправляются по ходу.

## D7 — правки `:app` санкционированы объёмом фазы

В отличие от фазы 1 (design D2: «:app правится только удалением», с
одним исключением для `RecordsScreen`), фаза 2 сознательно правит `:app`
точечно: адаптация вызовов переезженных API (бэкап-стримы, compute-цепочка)
и их тестов. Граница: не трогать логику, не переезжающую в этом change
(ui-уровень, репозиторий, Room); guard-архитектура не меняется — меняются
только пути в `DomainPurityTest`/pre-commit regex (commonMain-only).
