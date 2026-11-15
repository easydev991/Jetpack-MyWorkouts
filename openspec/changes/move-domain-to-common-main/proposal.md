# Proposal

## Why

Фаза 2 роадмапа порта на iOS (`.zcode/plans/kmp-ios-port.md`): временный
source set `jvmDomain` держит 8 файлов с `java.*` (6 статистики —
`java.time`, 2 use-case'а бэкапа — `java.io`), поэтому iOS-таргет
компилирует только часть домена, а фаза 3 (Room/DataStore в
`commonMain`) и iOS-конверт заблокированы. Кроме того, change закрывает
долг фазы 1 — задачу 4.1 (commonTest для DTO + второй прогон отчёта),
отложенную на фазу 2 решением владельца 15.11.2026.

## What Changes

- Инфраструктура `commonTest` в `:shared` (kotlin.test) + DTO-тесты
  бэкапа (round-trip, толерантный парсинг) — долг задачи 4.1 фазы 1;
  второй вызов макроса `run_tests` в Makefile-цели `test`
  (второй прогон `scripts/test_report.py`);
  снятие `failOnNoDiscoveredTests`.
- **BREAKING** (публичный API `:shared`): `ExportBackupUseCase` /
  `ImportBackupUseCase` — `openStream`-лямбды меняют
  `java.io.OutputStream/InputStream` на `kotlinx.io.Sink/Source`;
  `:app` оборачивает платформенные стримы через `asSink()`/`asSource()`.
- **BREAKING** (публичный API `:shared`): статистика —
  `java.time.LocalDate/Instant/ZoneId` → `kotlinx.datetime.LocalDate/Instant/TimeZone`
  в сигнатурах `computeStreaks`, `computeHeatmapLevels`,
  `computeExerciseRecords`, `computeCategoryStats(+Windows)`,
  `visibleStatsPeriods`/`visibleActivityPeriods`, `StatsPeriod.window`
  (extension, файл `StatsWindow.kt`),
  `entryDay`; вызывающие в `:app` — `OverviewViewModel` и цепочка
  `OverviewUiState`/`StatsScreen` переходят на `kotlinx.datetime`;
  `StatsWindowFormatter` и `ActivityScreen` остаются на `java.time`
  (точечная конвертация kotlinx → java на границе; обоснование —
  design D3). Их JVM-тесты (`Compute*Test`, `VisiblePeriodsTest`,
  `StatsWindowTest`, `StatsWindowFormatterTest`, `OverviewViewModelTest`)
  и androidTest (`StatsScreenTest`, `ActivityScreenTest`)
  адаптируются точечно. Остальной `ui/`-уровень (19 файлов
  с `java.time` на момент планирования; после точечной адаптации
  цепочки из п. 3.3 остаётся ~16, включая `StatsWindowFormatter` и
  `ActivityScreen`)
  не мигрирует — переедет при переезде
  VM.
- Расформирование `jvmDomain`: source set удаляется, guard
  (`DomainPurityTest` + pre-commit regex) — только commonMain-пути;
  после удаления ручных `dependsOn` дефолтный hierarchy template
  применится сам (warning уйдёт, `iosMain` создастся автоматически).
- Обновление `AGENTS.md` (source sets, guard-пути; Conventions
  «Чистота домена» — фраза «`java.*` разрешён до миграции на
  `kotlinx-datetime`» становится устаревшей) и статуса плана.

Структурный рефактор: ни одна из 20 capability спек не тронута
(доменные модели — уже epoch-millis `Long`, формат бэкапа не меняется).

## Capabilities

### New Capabilities

Нет — структурный рефактор, `skip_specs: true`.
