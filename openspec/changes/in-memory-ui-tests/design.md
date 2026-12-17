# Design

## Context

Продуктовые решения зафиксированы владельцем (16.12.2026) и отражены в
дельте спеки; design описывает только техническую реализацию.

Текущее состояние (проверено по коду на момент создания change):
`MyWorkoutsApplication` — composition root с process-singleton'ами:
lazy `database` (`WorkoutDatabaseFactory.create(this, standardList)`) и
рядом lazy `repository` — точка сида тестов. Полный стек UI-тестов —
**13 классов** androidTest с реальной `MainActivity` через
`createAndroidComposeRule`: `EntryListLiveUpdateIntegrationTest`,
`ExerciseCreateLiveUpdateIntegrationTest`, `LauncherShortcutTest`,
`EntryDetailScreenTest`, `ExerciseDetailScreenTest`,
`ExerciseDetailTapNavigationTest`, `ExercisePickerScreenTest`,
`ExercisesCategoriesTabRecreateTest`, `ExercisesCategoriesTabTest`,
`MainScreenDetailCardRecreateTest`, `MainScreenSectionsTest`,
`MemoryLeakRegressionTest`, `RootScreenTest`. `RootScreenTest` и
`MainScreenDetailCardRecreateTest` уже сидят через `app.repository`;
два `*LiveUpdate*`-класса создают второй файловый инстанс
(`Room.databaseBuilder(context, WorkoutDatabase::class.java,
DATABASE_NAME)` в приватных хелперах) — на файловой БД это работало
(два инстанса на одном файле), на in-memory приложения станет тихой
потерей данных. `WorkoutDatabaseFactory.createInMemory` уже существует:
та же конфигурация и seedCallback, без `addMigrations` — свежая БД
текущей версии (то же, что первый запуск приложения). Раннер —
дефолтный `androidx.test.runner.AndroidJUnitRunner`
(`app/build.gradle.kts`); у `:screenshot-tests` свой раннер-конфиг.

## Goals / Non-Goals

- Goals: герметичность полного стека (независимость от состояния БД
  эмулятора, без данных тестов в production-БД); минимальный дифф
  прод-кода; TDD для гварда; обновление документации агента в рамках
  change.
- Non-Goals: экран-scoped тесты, `:screenshot-tests`, файловые
  data-layer фикстуры, файловый DataStore (ограничение — см. D6),
  миграции БД, новые тест-зависимости.

## Decisions

### D1. Scope — только классы полного стека

Переводятся все 13 классов из Context (список фиксирован проверкой по
коду; `ExercisePickerScreenTest` — новейший, тоже полный стек).
Экран-scoped тесты на `createComposeRule` (`EntryCreateScreenTest`,
`ExercisesScreenTest`, `ExercisesContextMenuPositionTest` и т.п.) уже
герметичны. Файловые фикстуры `WorkoutDatabaseTest`, `MigrationTest`
намеренно тестируют файловый путь/миграции — не трогаются.

### D2. Шов — кастомный раннер + internal-флаг

`MyWorkoutsTestRunner : AndroidJUnitRunner` в
`app/src/androidTest/java/com/myworkouts/`:

```kotlin
override fun callApplicationOnCreate(app: Application) {
    (app as MyWorkoutsApplication).useInMemoryDatabase = true
    super.callApplicationOnCreate(app)
}
```

Флаг — `internal var useInMemoryDatabase = false` на
`MyWorkoutsApplication` (KDoc: internal — тестовая точка расширения
androidTest source set'а; для release недостижим — запись только из
тестового раннера, lazy-ветка с флагом — dead code; без
`@VisibleForTesting`, чтобы не тянуть аннотацию в прод-класс).
Регистрация — `testInstrumentationRunner` в `app/build.gradle.kts`
(строка общего конфига `defaultConfig` — действует на github и
rustore). Порядок критичен: флаг ставится до `super`, то есть до
`Application.onCreate` и его первого касания lazy `database` — БД
создаётся сразу in-memory, переключения «на ходу» нет. Без Hilt и
рефлексии.

### D3. Сид только через process-singleton

Все сиды тестов полного стека — через
`(context.applicationContext as MyWorkoutsApplication).repository`
(образец — `MainScreenDetailCardRecreateTest`). Хелперы вставки вторым
инстансом обоих `*LiveUpdate*`-классов (`insertExerciseIntoAppDatabase`
и лямбда-обобщённый `insertIntoAppDatabase`) переписываются на
`app.repository` (второй файловый инстанс удаляется):
in-memory БД приложения и файловый инстанс — разные миры, вставка
второго не видна ни UI, ни ассертам — тесты бы падали (или хуже,
проходили на пустом списке после убранного ожидания).

### D4. Без cleanup-кода

`deleteAllData` в `@Before` не добавляется: in-memory БД создаётся
свежей на каждый процесс прогона, seedCallback кладёт стандартный
набор; уникальные имена сида на прогон сохраняются. Меньше кода —
меньше точек расхождения.

### D5. Screenshot-tests вне scope

`:screenshot-tests` имеет свой runner-конфиг и герметичен
(`deleteAllData` в setup). Перевод — возможный отдельный change.

### D6. DataStore остаётся файловым — limitation

Настройки и счётчики review переживают прогоны (файловый DataStore) —
известный пробел герметичности. Осознанно отложен: отдельное решение
вне этого change, в proposal не обещается.

### D7. Flavors без доп. настройки

`testInstrumentationRunner` в общем `defaultConfig` — раннер действует
на github и rustore автоматически; rustore-прогон обязателен перед
архивацией (полный `make android-test FLAVOR=rustore`, по одному
flavor за прогон).

### D8. Проверка факта переключения

Один smoke-тест в androidTest (`InMemoryDatabaseSmokeTest`): после
запуска Activity и загрузки экрана файл
`context.getDatabasePath(WorkoutDatabase.DATABASE_NAME)` не существует.
Остаточный файл удаляется внешним правилом ДО запуска Activity
(`RuleChain.outerRule` с
`deleteDatabase(WorkoutDatabase.DATABASE_NAME)` вокруг
`createAndroidComposeRule`; тот же паттерн, что в tearDown
`WorkoutDatabaseTest`). В `@Before` удалять нельзя: compose-правило
запускает Activity в своём `before()`, раньше `@Before` — на
дефолтном раннере приложение успевает создать файл, и удаление его
`@Before` самого теста делало бы ассерт зелёным (SQLite не
пересоздаёт главный файл из уже открытого fd), красный прогон не
получился бы. Удаление до запуска всё равно нужно: иначе красный
прогон на дефолтном раннере оставит файл на эмуляторе, зелёный прогон
на кастомном раннере увидит его и упадёт — результат был бы
недетерминирован (то же на любом эмуляторе с остаточной
production-БД, а это мотив change). Ассерт — после `waitUntil` по
контенту экрана: БД фактически открыта приложением, на дефолтном
раннере файл точно создан (без ожидания красный прогон
недетерминирован в обратную сторону — файл мог не успеть создаться).
TDD: тест пишется до раннера и на дефолтном раннере падает (файл
создаётся обычным путём) — гвардит, что раннер реально подключён, а не
«тесты просто прошли».

### D9. Документация агента — в рамках change

Доки, описывающие старый подход (полный стек на файловой БД),
обновляются этим change, отдельным шагом задач:

- `.agents/skills/kotlin-ui-testing/SKILL.md` — Overview-буллет
  «Интеграционные тесты»: «полный стек … и production-DI» и список из
  5 классов — заменить на описание тестового раннера/in-memory и
  актуальный состав; сверить раздел «Запуск тестов» и
  `references/activity-integration.md`, `references/room-repository.md`,
  `references/EXAMPLE.md` (упоминание `deleteAllData`/сидов файловой
  БД; в EXAMPLE.md — разбор-«исключение из правила in-memory» с
  `Room.databaseBuilder(... DATABASE_NAME)`).
- `AGENTS.md` (раздел Tests) — одно предложение: androidTest полного
  стека исполняются на in-memory БД приложения (тестовый раннер),
  файловые data-layer фикстуры — отдельно.
- Grep-проверка остальных правил/навыков (`.agents/rules/`,
  `.agents/skills/`) на описания «файловая БД в androidTest» — править
  только фактические упоминания подхода; `android-emulator.md` и
  `test-execution.md` таких описаний не содержат (проверено).

## Risks / Trade-offs

- [Порядок lazy-инициализации] флаг ставится до `super` — любое
  будущее касание `database` из конструктора/`attachBaseContext`
  сломало бы шов; гвардится smoke-тестом D8 (упадёт при регрессии).
- [In-memory без миграций] свежая БД текущей версии — для тестов
  эквивалентно первому запуску (тот же seedCallback); файловые
  фикстуры продолжают покрывать миграции.
- [DataStore негерметичен] см. D6 — осознанный limitation.
- [`MemoryLeakRegressionTest`] обязан проходить: in-memory БД живёт в
  Application как и файловая, утечек не добавляет; полный прогон
  `make memory-check` перед архивацией.

## Migration Plan

Прод-данные не затрагиваются (схема и формат не меняются). Откат —
revert коммита (флаг+ветвление, раннер, две тестовые фикстуры, доки).

## Open Questions

Нет: продуктовые решения зафиксированы владельцем (см. proposal и
дельту), технические — выше.
