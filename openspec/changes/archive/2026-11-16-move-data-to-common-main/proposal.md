# Proposal — move-data-to-common-main (фаза 3 KMP-порта)

## Why

Фаза 2 (`move-domain-to-common-main`) сделала домен java-free и компилируемым
на iOS-таргетах, но `WorkoutDataRepository`-порт вызывается из `:app` —
реализация (`RoomWorkoutDataRepository`, Room-слой `data/db`, два DataStore)
осталась в Android-модуле, и общее KMP-ядро «домен + данные» для
SwiftUI-приложения ещё не собрано. Фаза 3 — последний слой ядра перед
iOS-конвертом (роадмап `.zcode/plans/kmp-ios-port.md`, фаза «Данные»).

## What Changes

- **Room KMP**: entities, DAOs, `Mappers`, `WorkoutDatabase` переезжают из
  `app/src/main/java/com/myworkouts/data/db/` в
  `shared/src/commonMain/kotlin/com/myworkouts/data/db/`; Room 2.8.5
  компилирует их на android- и iOS-таргетах (нативный SQLite —
  `androidx.sqlite:sqlite-bundled` в `iosMain`).
- **Транзакции**: `androidx.room.withTransaction` (room-ktx, Android-only)
  → общий KMP API room-runtime; 4 сайта в `RoomWorkoutDataRepository`.
- **FK-safety net**: catch `android.database.sqlite.SQLiteConstraintException`
  (race при удалении упражнения) → платформо-нейтральный
  `androidx.sqlite.SQLiteException` (common).
- **Фабрики БД — expect/actual**: `WorkoutDatabase.create/createInMemory`
  и prepopulate-callback разъезжаются: общий код (схема, DAO, миграция
  v3→v4, seed-логика) — в `commonMain`; построение builder'а
  (Context на Android / `BundledSQLiteDriver` + путь документа на iOS) —
  в `androidMain`/`iosMain`.
- **Стандартные упражнения**: `standardExercises(context)` (R.string +
  `ExerciseIcons`) расщепляется — шаблон набора (ключи имён, категории,
  типы измерения, номера иконок) в `commonMain`; локализация имён —
  платформенная (`androidMain` — строковые ресурсы, `iosMain` —
  en-словарь до iOS-конверта).
- **DataStore KMP**: `AppSettingsDataStore` и `ReviewCountersDataStore`
  переезжают в `commonMain` (`PreferenceDataStoreFactory.create` вместо
  android-делегата `preferencesDataStore`); путь файла настроек —
  expect/actual.
- **Репозиторий**: `RoomWorkoutDataRepository` переезжает в `commonMain`
  целиком (реализация порта `WorkoutDataRepository` рядом с портом).
- **:app** — только удаление переезженного и вызов expect/actual-фабрик
  из composition root (`MyWorkoutsApplication`); данных ~2 300 LOC
  становятся общими.
- **Гейты**: `make test` уже гоняет `:shared:testAndroidHostTest`
  (фаза 2); новый детектор android-протечек data-слоя —
  `compileKotlinIosArm64`/`compileKotlinIosSimulatorArm64` (аналог
  фазы 2). Room-тесты (DAO/репозиторий/миграции) остаются androidTest
  в `:app` — Room исполняется на android-таргете без изменений.
- Behavior, схема БД, формат бэкапа и DataStore-ключи не меняются —
  миграция пользователю прозрачна.

## Capabilities

### New Capabilities

Нет — структурный рефакторинг переноса, поведения не меняются.

### Modified Capabilities

Нет — capability-дельты не создаются (`skip_specs: true`, как в фазах
1–2 change'а `add-shared-module` / `move-domain-to-common-main`).
