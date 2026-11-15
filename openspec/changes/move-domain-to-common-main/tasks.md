# Tasks

## 1. commonTest и отчёт домена (долг 4.1 фазы 1)

Тесты этого раздела — по навыку `kmp-testing` (`.agents/skills/kmp-testing`).

- [ ] 1.1 Инфраструктура `commonTest`: зависимость `kotlin-test` в
  `shared/build.gradle.kts` (общая для таргетов); detekt
  `source.setFrom` уже включает `src/commonTest/kotlin` (NO-SOURCE-скип
  перестанет срабатывать — каталог появится в 1.2); заодно обновить
  устаревший комментарий о NO-SOURCE-скипе у detekt `source.setFrom`
  в `shared/build.gradle.kts` (снятие `failOnNoDiscoveredTests` — не
  здесь, а в 1.2: до первого теста флаг держит пустой
  `:shared:testAndroidHostTest` зелёным, `make test` между 1.1 и 1.2
  не должен краснеть).
- [ ] 1.2 `shared/src/commonTest/kotlin/.../BackupFileDtoTest.kt`
  (`kotlin.test`): round-trip `buildBackupJson → parseBackupJson`;
  толерантный парсинг (версия ∈ {1,2}, `ignoreUnknownKeys`, неверно
  типизированный блок `settings` игнорируется); здесь же — снятие
  `failOnNoDiscoveredTests` в `shared/build.gradle.kts` (появился
  первый тест) и обновление/удаление его комментария о «4.1» фазы 1.
- [ ] 1.3 Makefile: второй вызов макроса `run_tests` в цели `test` —
  второй прогон
  `scripts/test_report.py shared/build/test-results` (перенос обещания
  из задачи 4.1 фазы 1; обоснование — design.md D6 архивного change'а).
- [ ] 1.4 Сборка с `kotlinx-io`: `kotlinx-io-core` в
  `gradle/libs.versions.toml` (запись каталога создаётся здесь) и
  `commonMain.dependencies` (ранний шаг, чтобы сигнатуры п.2
  компилировались сразу). Верификация: `./gradlew
  :shared:iosSimulatorArm64Test` и `./gradlew :shared:testAndroidHostTest`
  зелёные; `make test` зелёный, тест DTO виден в отчёте `test_report.py`.

## 2. Бэкап-стримы на kotlinx-io (design D2)

- [ ] 2.1 `ExportBackupUseCase`: `openStream: suspend () -> Sink?`
  (вместо `OutputStream?`); запись JSON через `kotlinx.io` API;
  файл переезжает `jvmDomain → commonMain`.
  **BREAKING** — сигнатура публичного API `:shared`.
- [ ] 2.2 `ImportBackupUseCase`: `openStream: suspend () -> Source?`
  (вместо `InputStream?`); чтение через `kotlinx.io`; файл переезжает
  `jvmDomain → commonMain`. **BREAKING**.
- [ ] 2.3 Зависимость `kotlinx-io-core` в `:app` (каталог-запись — уже
  из 1.4; `implementation` в `app/build.gradle.kts` — implementation-зависимость
  `:shared` наружу не экспортируется; симметрично
  `kotlinx-datetime` в задаче 3.1). Вызывающие в `:app`: платформенные
  стримы (SAF) оборачиваются `asSink()`/`asSource()` в местах вызова
  экспорта/импорта.
- [ ] 2.4 Тесты JVM (`app/src/test`): golden-тесты — `ByteArray*Stream` →
  `Source`-вход, эталонная сверка с `org.json` сохраняется;
  use-case-тесты `ExportBackupUseCaseTest`/`ImportBackupUseCaseTest` —
  на `Buffer()`/`Source`-вход, mockk-инъекции ошибок `stream.write`
  (отмена, сбой записи) заменяются на kotlinx.io-эквивалент (design D2:
  «тесты на `ByteArray*Stream` заменяются на `Buffer()`»);
  `AppDataViewModelTest` — invoke-матчеры
  `any<suspend () -> OutputStream?>()`/`any<suspend () -> InputStream?>()`
  → `Sink?`/`Source?` (моки ContentResolver `openOutputStream`/
  `openInputStream` не меняются — VM-сторона не переезжает). Навык для
  JVM-тестов: `kotlin-testing` (`.agents/skills/kotlin-testing`).
- [ ] 2.5 Верификация: `make test` зелёный (golden + use-case'ы);
  `./gradlew :shared:compileKotlinIosSimulatorArm64` зелёный.

## 3. Статистика на kotlinx-datetime (design D3/D4)

- [ ] 3.1 Зависимость `kotlinx-datetime` в `gradle/libs.versions.toml`
  (запись каталога создаётся здесь), `commonMain.dependencies`
  и `:app`.
- [ ] 3.2 6 файлов: `ComputeStreaks`, `ComputeHeatmapLevels`,
  `ComputeExerciseRecords`, `ComputeCategoryStats(+Windows)`,
  `VisiblePeriods`/`StatsWindow` — `LocalDate`/`Instant`/`TimeZone`
  (kotlinx); переезд файлов `jvmDomain → commonMain` по мере готовности
  (правило видимости фазы 1 уже выполнено — все вызываемые
  декларации public).
- [ ] 3.3 Адаптация вызывающих: `OverviewViewModel` (`today`,
  `entryDay(it, TimeZone...)`), цепочка `OverviewUiState`/`StatsScreen`;
  `StatsWindowFormatter` и `ActivityScreen` остаются на `java.time` —
  точечная конвертация kotlinx → java на границе вызова
  (обоснование — design D3); androidTest `ActivityScreenTest` (`heatmapOf`
  строит `HeatmapDayData(date = ...)`) и `StatsScreenTest` (фикстуры
  `window(LocalDate.now(), offset)` и дат на `LocalDate`);
  существующие JVM-тесты
  вызывателей — 7 файлов `app/src/test/.../domain/usecase/`
  (`Compute*Test`, `VisiblePeriodsTest`, `StatsWindowTest`),
  `StatsWindowFormatterTest` и `OverviewViewModelTest`
  (java.time-импорты/аргументы → kotlinx) — по факту компиляции.
  Навыки: JVM-часть — `kotlin-testing`, androidTest-часть
  (`ActivityScreenTest`/`StatsScreenTest`) — `kotlin-ui-testing`
  (`.agents/skills/…`).
- [ ] 3.4 JVM-тесты границы суток (design D4): запись 23:59:59/00:00:01,
  `today` относительно последней записи, полночь в `window`
  (навык `kotlin-testing`).
- [ ] 3.5 Верификация: `make test` зелёный; точечные JVM-тесты
  статистики; `./gradlew :shared:compileKotlinIosSimulatorArm64` зелёный.

## 4. Расформирование jvmDomain (design D5)

- [ ] 4.1 `shared/build.gradle.kts`: удалить source set `jvmDomain`
  (каталог, `dependsOn`, комментарий); detekt `source.setFrom` без
  `jvmDomain`; убедиться, что warning hierarchy template исчез
  (дефолтный шаблон применён, `iosMain` создан KGP).
- [ ] 4.2 Guard: `DomainPurityTest` — сканирует только
  `shared/src/commonMain/.../domain/` (старые app-пути и `jvmDomain`
  убрать); pre-commit regex — без ветки `jvmDomain`; Makefile
  `guard_domain` не меняется.
- [ ] 4.3 Негативная проверка guard: временное нарушение в
  `commonMain` ловится `make guard_domain` (не коммитится).
- [ ] 4.4 `AGENTS.md`: source sets `:shared` (commonMain/androidMain/
  iosMain/commonTest), guard-пути; Project Structure — убрать абзац о
  `jvmDomain` («8 `java.*`-файлов», «iOS-таргету недоступен»,
  «переезд в `commonMain`… фаза 2») и обновить счётчик KMP-чистых
  файлов `commonMain`; Conventions «Чистота домена» —
  убрать фразу «`java.*` разрешён до миграции на `kotlinx-datetime`»
  (домен становится java-free). Верификация: `markdownlint` зелёный.

## 5. Финализация

- [ ] 5.1 Полный гейт: `make format && make lint && make test`;
  `compileGithubDebugAndroidTestKotlin`; `./gradlew
  :screenshot-tests:assemble`; полный `make android-test`
  (навык `kotlin-ui-testing`; правила прогонов —
  `.opencode/rules/test-execution.md`).
- [ ] 5.2 iOS-гейт всего домена: `./gradlew
  :shared:compileKotlinIosArm64 :shared:compileKotlinIosSimulatorArm64`
  — домен без `java.*` собирается на обоих iOS-таргетах.
- [ ] 5.3 Документация: статус фазы 2 в `.zcode/plans/kmp-ios-port.md`.
  Верификация: разделы согласованы с фактом.
