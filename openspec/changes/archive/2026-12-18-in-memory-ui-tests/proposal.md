# Proposal

## Why

UI-тесты полного стека (`androidTest`, запускающие реальную
`MainActivity` через `createAndroidComposeRule`) работают на файловой
БД приложения:
прогон зависит от состояния БД на эмуляторе (класс флейка «no such
table» после кривой установки/удаления APK) и оставляет данные тестов в
production-БД. In-memory БД в инструментальном прогоне снимает обе
проблемы.

## What Changes

- Новый `MyWorkoutsTestRunner : AndroidJUnitRunner` (androidTest source
  set): перед созданием приложения ставит internal-флаг на
  `MyWorkoutsApplication`; lazy `database` ветвится на
  `WorkoutDatabaseFactory.createInMemory` (та же конфигурация и
  seedCallback, без миграций — свежая БД текущей версии). Регистрация —
  `testInstrumentationRunner` в `app/build.gradle.kts`; без Hilt и
  рефлексии.
- Продакшен-поведение приложения не меняется: флаг недостижим вне
  инструментального прогона (release-сборка — dead code), фабрики и
  схема БД не меняются.
- Полный стек UI-тестов (13 классов с реальной `MainActivity`, включая
  `ExercisePickerScreenTest`) исполняется на in-memory БД; сид — только
  через process-singleton `app.repository`. Вторые файловые инстансы БД
  в `EntryListLiveUpdateIntegrationTest` и
  `ExerciseCreateLiveUpdateIntegrationTest` переводятся на
  `app.repository` — с in-memory БД приложения второй файловый инстанс
  невидим, данные молча терялись бы.
- Smoke-гвард: тест, падающий на дефолтном раннере (файл БД существует)
  и зелёный на кастомном (файла нет) — проверяет, что переключение
  реально активно.
- Экран-scoped тесты на `createComposeRule` со своими in-memory
  фикстурами, файловые data-layer фикстуры (`WorkoutDatabaseTest`,
  `MigrationTest`) и модуль `:screenshot-tests` не трогаются.
- Документация, описывающая старый подход (навык `kotlin-ui-testing`,
  AGENTS.md), обновляется в рамках change.

## Capabilities

### New Capabilities

- `ui-test-infrastructure`: инфраструктура инструментальных UI-тестов —
  переключение полного стека на in-memory БД приложения через кастомный
  раннер, сид только через process-singleton, сохранение файловых
  data-layer фикстур, smoke-гвард активности переключения.

## Impact

- `app/src/main/java/com/myworkouts/MyWorkoutsApplication.kt` —
  internal-флаг + ветвление в одном lazy (минимальный дифф, без новых
  зависимостей).
- `app/build.gradle.kts` — `testInstrumentationRunner` (общий для
  github/rustore).
- Новый `app/src/androidTest/java/com/myworkouts/MyWorkoutsTestRunner.kt`.
- `EntryListLiveUpdateIntegrationTest`,
  `ExerciseCreateLiveUpdateIntegrationTest` — сид через `app.repository`
  вместо второго файлового инстанса.
- Прогон: `make android-test` по одному flavor (github, rustore),
  `make memory-check` (`MemoryLeakRegressionTest` обязан проходить —
  in-memory БД живёт в Application как и файловая).
- `.agents/skills/kotlin-ui-testing/` (SKILL.md, references),
  `AGENTS.md` — обновление описания подхода.
- Известный пробел герметичности (DataStore остаётся файловым —
  настройки/счётчики review переживают прогоны) фиксируется в design
  как limitation; решение вне этого change.
