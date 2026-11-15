# Tasks

## 1. Скелет `:shared`

- [x] 1.1 `settings.gradle.kts` — `include(":shared")`; `shared/build.gradle.kts`
  с таргетами android (library, namespace `com.myworkouts.shared`,
  compileSdk 37, minSdk 26) + iosArm64/iosSimulatorArm64, source sets
  `commonMain`/`jvmDomain` (dependsOn commonMain)/`androidMain` (dependsOn
  jvmDomain)/`iosMain`; плагины ktlint и detekt (тот же
  `config/detekt/detekt.yml`, лимит не повышается; detekt-extension —
  `source.setFrom(...)` по всем наборам, включая commonTest (его каталог
  появится только в 4.1 — detekt-таск скипается по NO-SOURCE; слепая
  зона дефолтных detekt-globs в KMP и включение commonTest —
  обоснование в design.md D6); фолбэк, если настройка не сработает, —
  per-source-set таски плагина, см. 1.3), плагин и зависимость
  kotlinx-serialization, coroutines; JVM toolchain 17. Верификация:
  `./gradlew :shared:assemble` и `:shared:compileKotlinIosSimulatorArm64`
  зелёные на пустом модуле; `./gradlew :shared:tasks` — зафиксировать,
  есть ли bare `test` (в KMP-модуле с android-таргетом не гарантирован;
  гейт 1.3 от этого не зависит — он держится на unit-тест-задаче
  `:shared:testAndroidHostTest`; вариантной `testDebugUnitTest`
  single-variant KMP-плагин AGP 9 не создаёт — проверено dry-run).
- [x] 1.2 `app/build.gradle.kts` — `implementation(project(":shared"))`.
  Верификация: `make test` зелёный (app собирается с пустым `:shared`).
- [x] 1.3 Гейты покрывают новый модуль: Makefile `lint`/`format` — detekt
  для `:shared` (`app:detekt` → `app:detekt :shared:detekt`, аналогично
  autoCorrect-прогон в `format`; корневого detekt-таска нет; bare-таск
  покрывает KMP-наборы благодаря `source.setFrom` из 1.1, фолбэк —
  per-source-set таски плагина `detektCommonMainSourceSet`,
  `detektJvmDomainSourceSet`, … — точный список по `:shared:tasks`,
  <https://detekt.dev/docs/gettingstarted/type-resolution/>); ktlint
  покрывает `:shared` корневым `ktlintCheck` (плагин из 1.1); test-гейт —
  Makefile `run_tests` вызывается с задачами `test
  :shared:testAndroidHostTest` (bare `test` внутри `:shared` не
  гарантирован — KMP + android-таргет, см. 1.1; вариантной
  `testDebugUnitTest` в single-variant KMP-плагине AGP 9 нет —
  фактическая JVM unit-тест-задача именуется `testAndroidHostTest`,
  подключается opt-in `withHostTest` в androidLibrary-блоке). Второй прогон отчёта
  `scripts/test_report.py shared/build/test-results` сюда не входит —
  отложен до 4.1 (обоснование — design.md D6).
  Верификация: `make lint` прогоняет `:shared` без
  ошибок и при этом действительно сканирует его — негативная проверка:
  временно (не коммитить) внести detekt-нарушение (например
  MagicNumber) и ktlint-нарушение в `shared/src/commonMain/kotlin` и
  убедиться, что `make lint` падает на каждом, затем убрать — иначе
  «без ошибок» не отличить от «ничего не сканировал»; `make test`
  зелёный — `:shared:testAndroidHostTest`
  исполняется в прогоне (пустой модуль), отчёт остаётся только по
  `app/build/test-results`.

## 2. Guard и pre-commit — до переезда порядок коммитов существенен (см. design.md D5)

- [x] 2.1 `DomainPurityTest.findDomainDir` сканирует оба набора `:shared`
  (`commonMain` + `jvmDomain`); старые app-пути — опционально, пока
  существуют (ошибка — только если не найден ни один): коммит правки
  зелёный и до переезда (сканирует старые пути), и после (сканирует
  новые). Тест остаётся в `app/src/test`. Верификация: точечный прогон
  `DomainPurityTest` зелёный; искусственное нарушение в `jvmDomain`
  ловится (временный сценарий, не коммитится).
- [x] 2.2 Pre-commit хук: regex доменных путей в `.githooks/pre-commit`
  расширен на `shared/src/(commonMain|jvmDomain)/.../domain/`, старые
  пути сохраняются (матчат deletion'ы коммита переезда; Makefile
  `guard_domain` не меняется — рецепт запускает тот же unit-тест).
  Shortcut-комментарий хука обновляется: текущий текст описывает другую
  дыру (застейдженное нарушение при исправленном дереве; «index-based
  скан не нужен до переезда») и после переезда остаётся бы указывающим
  на несделанный апгрейд — новый комментарий синхронизируется с новым
  regex, а неисполненное обещание index-based скана прямо закрывается
  решением «вне фазы» (см. D5). Верификация: `make guard_domain` зелёный;
  сценарий хука — коммит без domain-диффа скипается, доменный коммит
  проходит guard.

## 3. Переезд домена

- [x] 3.1 `screenshot-tests/build.gradle.kts` —
  `implementation(project(":shared"))` (тест-модуль — второй потребитель
  домена; обоснование: design.md D2). Тот же коммит, что и первый переезд
  (3.2): после него классы исчезают из classpath `:app`.
- [x] 3.2 25 KMP-чистых файлов `app/src/main/java/com/myworkouts/domain/` →
  `shared/src/commonMain/kotlin/com/myworkouts/domain/...` (пакеты без
  изменений). Правило видимости (действует на 3.2 и 3.3; обоснование —
  design D4): internal-декларации, на которые ссылается `:app`,
  `app/src/test` или `app/src/androidTest`, становятся public — app,
  app-тесты и androidTest не friend-модули `:shared`, `internal` после
  переезда оттуда невидим. На этом шаге —
  тройка `buildBackupJson`/`parseBackupJson`/`BackupFileContent`: её зовут
  оставшиеся до 3.3 в `:app` use-case'ы бэкапа и golden-тесты. Верификация:
  `make test` зелёный, `:app` компилируется с зависимостью от `:shared`.
- [x] 3.3 8 `java.*`-файлов (6 статистики `java.time`, 2 use-case'а бэкапа
  `java.io`) → `shared/src/jvmDomain/kotlin/...`; `shortcut:`-комментарий в
  KDoc `jvmDomain`-набора (что переезжает в фазе 2); правило видимости 3.2
  для internal-функций этих файлов: `StatsPeriod.window` (зовут
  `OverviewUiState`/`OverviewViewModel`/`StatsScreen`), `computeStreaks`,
  `computeHeatmapLevels`, `computeCategoryStats`(+Windows),
  `percentOf`, `computeExerciseRecords`, `visibleStatsPeriods`/
  `visibleActivityPeriods`, `mergeBackup` (зовут из `app/src/test` —
  `ImportBackupUseCaseTest`), `entryDay` (зовут `OverviewViewModel`) —
  public; `BackupMergeResult` — public (тип
  возврата public-`mergeBackup`: public-сигнатура не может выставлять
  internal-тип); `HEATMAP_THRESHOLDS` без ссылок из кода — остаётся
  internal. Верификация:
  `make test` зелёный; `:shared:compileKotlinIosSimulatorArm64` зелёный —
  iOS-таргет собирается без JVM-хвоста.
- [x] 3.4 Файлы из `app/src/main/java/com/myworkouts/domain/` удалены
  (каталог пуст). Верификация: `rg --files app/src/main/java | rg '/domain/'`
  — пустой вывод (`rg -l 'domain' ...` не годится: ищет по содержимому,
  а импорты `com.myworkouts.domain.*` в `:app` остаются); сборка `:app`
  зелёная.

## 4. Тесты commonTest (после переезда DTO — раньше commonTest не компилируется)

- [ ] 4.1 ОТЛОЖЕНО на фазу 2 (решение владельца 14.11.2026 — парсер бэкапа
  будет переписан, писать DTO-тесты сейчас двойная работа; прецедент —
  перенос golden-тестов, design.md D4). Объём задачи для фазы 2:
  `shared/src/commonTest/kotlin/.../BackupFileDtoTest.kt` (`kotlin.test`)
  — round-trip `buildBackupJson → parseBackupJson`, толерантный парсинг
  (версия ∈ {1,2}, ignoreUnknownKeys, неверно типизированный блок
  `settings` игнорируется); туда же — второй прогон
  `scripts/test_report.py shared/build/test-results` в Makefile-цели
  `test` (обоснование — design.md D6). Верификация (для фазы 2):
  `./gradlew :shared:iosSimulatorArm64Test` и JVM unit-тест-задача
  `:shared:testAndroidHostTest` зелёные — вариантной `testDebugUnitTest`
  single-variant KMP-плагин AGP 9 не создаёт (проверено dry-run в
  1.1/1.3); `make test` зелёный, тест DTO виден в отчёте
  `test_report.py`.
- [x] 4.2 JVM-тесты домена остаются в `app/src/test` (golden `org.json`,
  use-case'ы на `ByteArray*Stream`, статистика `java.time`) и зелёные
  против переезженных классов — public-видимость вызываемых internal-
  функций обеспечена на 3.2/3.3 (правило в 3.2). Верификация: полный
  `make test`.

## 5. Финализация

- [x] 5.1 Полный гейт: `make format && make lint && make test`;
  `compileGithubDebugAndroidTestKotlin`; `./gradlew :screenshot-tests:assemble`
  (тест-модуль компилируется против переезженного домена — остальные
  гейты его не собирают); полный `make android-test` (интеграционные
  тесты бэкапа/репозитория против переезженного домена).
- [x] 5.2 Документация: `AGENTS.md` — структура (`:shared`, source sets,
  guard-пути); `.zcode/plans/kmp-ios-port.md` — статус фазы 1
  (локальный план, не tracked в git). Верификация:
  `markdownlint` зелёный, разделы согласованы с фактом.
