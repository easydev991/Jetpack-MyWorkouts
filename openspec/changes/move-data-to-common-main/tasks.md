# Tasks

## 1. Room KMP-инфраструктура и стандартный набор :shared (design D2/D3/D4)

- [x] 1.1 Зависимости в `gradle/libs.versions.toml` и
  `shared/build.gradle.kts`: `room-runtime` в `commonMain.dependencies`;
  `ksp(libs.androidx.room.compiler)` на android- и iOS-таргетах (плагин
  `alias(libs.plugins.ksp)` применён только в `:app`,
  app/build.gradle.kts:11; каталог-запись есть,
  gradle/libs.versions.toml:94 — в `:shared` добавить); `androidx.sqlite:sqlite-bundled` в `iosMain.dependencies` —
  единственная новая каталог-запись (room-записи уже в каталоге,
  `gradle/libs.versions.toml:75–78` — только подключаются в
  `:shared`). KSP-аргумент `room.schemaLocation`
  для `:shared` (каталог схем `shared/schemas`) — после переезда
  Room-классов экспорт JSON обязателен (конвенция AGENTS.md для
  будущих миграций; сейчас аргумент стоит в `:app`,
  app/build.gradle.kts). Верификация: `./gradlew :shared:testAndroidHostTest`
  и `:shared:compileKotlinIosSimulatorArm64` зелёные (без кода —
  только граф зависимостей).
- [x] 1.2 Спайк design D2 (не коммитится — результат фиксируется в
  задаче 2.1): временный общий файл с `withTransaction {}`,
  `catch (e: androidx.sqlite.SQLiteException)`, `addCallback` c
  `RoomDatabase.Callback`, `Migration.migrate` на
  `SQLiteConnection`-оверлоаде и `@ConstructedBy` +
  `expect object : RoomDatabaseConstructor<…>` компилируется на
  android- и iOS-таргетах;
  поведение catch — рантайм-кейсы на реальном android-рантайме,
  временный androidTest на эмуляторе (`make android-test`): catching
  common-типа ловит android
  `SQLiteConstraintException` (typealias androidx.sqlite 2.5+) и
  негативный кейс: не-констрейнт `androidx.sqlite.SQLiteException`
  (диск/повреждение БД) в `LinkedEntriesDeletionException` не
  маппится — проверка дискриминации констрейнта (design D6;
  на JVM-хосте неисполнимо — android.jar заглушки, design D7).
  Fallback при несовпадении — трансляция в `androidMain`, пометка в
  design D6; fallback для Callback — prepopulate `count==0` (design D3).
- [x] 1.3 JVM-тест шаблона стандартных упражнений (TDD, design D4):
  `app/src/test` — контракт «13 записей, без дублей, категории из
  `standardCategories`, TIME — бег/планка/скакалка» против
  commonMain-шаблона (ключи имён без локализации); в том же тесте —
  контракт иконок: каждый `iconNumber` шаблона присутствует в
  `ExerciseIcons.byNumber` (design D4 — единый источник через
  контракт-тест, не перенос констант); навык `kotlin-testing`.
- [x] 1.4 Переезд `StandardExercise`/`StandardCategory`/`standardCategories`
  в commonMain (чистые data-классы — как есть); шаблон набора (ключи имён,
  категории, `measuredBy`, `iconNumber`) — commonMain;
  `androidMain standardExercises(context)` — резолв ключей по имени через
  `context.resources.getIdentifier(key, "string", context.packageName)`
  (строки `exercise_*` остаются в `:app`; текущее поведение — локализация
  фиксируется при первом запуске); `iosMain` — en-словарь ключ → название
  (design D4).
  Тест 1.3 зелёный после переезда.
- [x] 1.5 Верификация секции: `make test` зелёный; точечный
  `./gradlew :shared:compileKotlinIosSimulatorArm64` зелёный
  (оба таргета — финальный гейт 5.2, design D8).

## 2. Room-слой и фабрика БД в commonMain (design D3/D4)

- [x] 2.1 Переезд entities, DAOs, `Mappers` и `WorkoutDatabase` в
  `shared/src/commonMain/.../data/db/` (аннотации Room KMP-ready 2.8.5;
  импорты только androidx.room/androidx.sqlite/kotlinx/domain —
  ориентир, а не детектор: критерий чистоты — сама iOS-компиляция
  (гейты 2.3/5.2), она ловит и протечки без импорта — java.lang
  резолвится на JVM неявно, напр. `System.currentTimeMillis()`):
  `@Database` с `@ConstructedBy` +
  `expect object : RoomDatabaseConstructor<WorkoutDatabase>` (design D3),
  DAO-ссылки, `MIGRATION_3_4` и seed-callback на
  SQLiteConnection-оверлоадах (`migrate(connection)` /
  `onCreate(connection)` вместо Android-only
  `SupportSQLiteDatabase`-вариантов) — в общем классе; 2 сайта
  `System.currentTimeMillis()` → платформо-нейтральный источник
  времени (design D6). Один компилируемый шаг: `WorkoutDatabase` ссылается
  на entities/DAOs/шаблон, а `:app`-копии удаляются только вместе с
  правкой composition root. Expect/actual-фабрика (design D3):
  `expect fun workoutDatabaseBuilder(context: PlatformContext, name:
  String, inMemory: Boolean): RoomDatabase.Builder<WorkoutDatabase>`;
  `androidMain`-actual через
  `Room.databaseBuilder/inMemoryDatabaseBuilder(context…)`, `iosMain` —
  путь документа + `BundledSQLiteDriver()`. Спайк-вывод 1.2 (Callback
  в KMP builder'е / fallback prepopulate) применён здесь.
  Создаётся платформенная фабрика-обёртка `WorkoutDatabaseFactory`
  (контракт D3, поверх `workoutDatabaseBuilder`):
  `create(context, standardExercises)` и
  `createInMemory(context, standardExercises)` — вход для
  androidTest-фикстур. `WorkoutDatabase.create/createInMemory` в
  `:app` → вызов платформенной фабрики из `androidMain` (composition
  root `MyWorkoutsApplication` — точечная правка); адаптация фикстур —
  task 2.2.
- [x] 2.2 androidTest-фикстуры `:app` (`WorkoutDatabaseTest`,
  `MigrationTest`, DAO-тесты) — правки только на фабричные вызовы
  (контракты тестов не меняются); `MigrationTestHelper` остаётся
  androidTest. Историю схем перенести до перенаправления ассетов:
  `git mv app/schemas/com.myworkouts.data.db.WorkoutDatabase/` →
  `shared/schemas/…` (1.json–4.json) — без переноса
  `MigrationTest.createDatabase(TEST_DB, 3)` в редиректнутых ассетах
  не найдёт 3.json. После переноса sourceSet androidTest-ассетов
  `:app` перенаправить на каталог схем `:shared` (сейчас
  `app/schemas`, app/build.gradle.kts:107–109) — иначе
  `MigrationTestHelper` не найдёт экспортированный JSON. Навык
  `kotlin-ui-testing` (Room createInMemory-gotcha).
- [x] 2.3 Верификация: `make test` зелёный; точечные androidTest DAO/БД
  классов на эмуляторе; `:shared:compileKotlinIosSimulatorArm64` зелёный.

## 3. DataStore KMP (design D5)

- [x] 3.1 `AppSettingsDataStore` и `ReviewCountersDataStore` → commonMain:
  ключи и логика `edit`/flow без изменений; `PreferenceDataStoreFactory.create`
  вместо android-делегата `preferencesDataStore`; `expect`-путь файла
  настроек над `PlatformContext` (design D3; `androidMain` —
  `Context.preferencesDataStoreFile(name)`:
  `File(context.filesDir, "datastore/<name>.preferences_pb")` — путь
  делегата, иначе настройки существующих пользователей сбросятся;
  `iosMain` — NSDocumentDirectory); scope —
  параметр фабрики от composition root
  (`MyWorkoutsApplication`). Имена файлов не меняются.
  Подключить `implementation(libs.androidx.datastore.preferences)` в
  `commonMain.dependencies` `:shared` — без него секция не
  компилируется (каталог-запись уже есть, `libs.versions.toml`; 1.1
  datastore не подключает). После переезда в main-коде `:app`
  datastore-импортов не остаётся (импортируют только два переезжаемых
  файла) — no-op `implementation(libs.androidx.datastore.preferences)`
  (app/build.gradle.kts:130) понизить до `testImplementation`, если
  адаптированные JVM-тесты (3.2) сохранят datastore-типы, либо удалить
  (симметрично зачистке Room в 4.1).
- [x] 3.2 Вызыватели `:app` — фабричный вызов с Context/scope из
  composition root; JVM-тесты `AppDataViewModelTest` — matcher-ы на
  DataStore не меняются (VM-сторона не переезжает). Судьба JVM-тестов,
  строящих переезжаемые хранилища напрямую (`rg -ln "androidx.datastore"
  app/src/test` — 4 файла: `AppSettingsDataStoreTest`,
  `ReviewCountersDataStoreTest`, `MainViewModelTest`,
  `EntryCreateViewModelTest`) оговорена здесь: все строят реальный стор
  поверх `PreferenceDataStoreFactory.create(produceFile = { tempFile })`
  (@TempDir) и создают хранилище конструктором с инъекцией базового
  `DataStore<Preferences>` — проверить, переживает ли этот шов новую
  фабричную сигнатуру (scope от composition root, expect-путь над
  `PlatformContext`); при необходимости адаптировать шов (сохранить
  инъекцию базового DataStore в конструкторе) или перенести/переписать
  тесты; при затрагивании — TDD-порядок по AGENTS.md.
- [x] 3.3 Верификация: `make test` зелёный; точечный androidTest
  `AppDataScreenTest`; `:shared:compileKotlinIosSimulatorArm64` зелёный.

## 4. Репозиторий в commonMain (design D6)

- [x] 4.1 `RoomWorkoutDataRepository` → commonMain целиком: контракт
  порта без изменений; 4 сайта `withTransaction` на общий API
  `useWriterConnection` + `Transactor.immediateTransaction` (D2);
  4 сайта `System.currentTimeMillis()` → платформо-нейтральный источник
  времени — `kotlin.time.Clock` (stdlib, design D6);
  `recoverCatching` в `deleteExercise` — catch
  `androidx.sqlite.SQLiteException` с дискриминацией констрейнта
  (design D6; expect/actual-дискриминатор: androidMain — тип-чек
  `SQLiteConstraintException` с rethrow прочих SQLite-сбоев,
  iosMain — message-чек; спайк 1.2; fallback из D6 при
  необходимости). No-op-остатки Room в `app/build.gradle.kts` удалить,
  если явных пользователей не осталось: `room-ktx`, ставший пустым
  `ksp(libs.androidx.room.compiler)` (app/build.gradle.kts:147) и
  `ksp { arg("room.schemaLocation", …) }` (app/build.gradle.kts:197–199 —
  после переезда Room-классов в `:shared` в `:app` не остаётся
  Room-аннотаций, а экспорт схем уходит в `:shared`, задача 1.1).
- [x] 4.2 androidTest репозитория (`RoomWorkoutDataRepositoryTest`,
  `...DataManagementTest`) — правки только на импорты/фабрику;
  контракты тестов не меняются.
- [x] 4.3 Верификация: `make test` зелёный; точечные androidTest
  репозитория; `:shared:compileKotlinIosSimulatorArm64` зелёный
  (весь data-слой собирается на iOS; оба таргета — финальный гейт
  5.2, design D8).

## 5. Финализация

- [x] 5.1 Полный гейт: `make format && make lint && make check`
  (`check` = `build` + `test` + линтеры + iOS-компиляция обоих
  таргетов, Makefile:205-210 — design D8);
  `compileGithubDebugAndroidTestKotlin`; `./gradlew
  :screenshot-tests:assemble`; полный `make android-test` (навык
  `kotlin-ui-testing`; правила прогонов — `.opencode/rules/test-execution.md`).
- [x] 5.2 iOS-гейт data-слоя (явное перечисление iOS-компиляции,
  уже входящей в `make check` шага 5.1): `./gradlew
  :shared:compileKotlinIosArm64 :shared:compileKotlinIosSimulatorArm64`
  — домен + данные без `android.*` собираются на обоих таргетах.
- [x] 5.3 Документация: `AGENTS.md` — Project Structure (data-слой в
  `:shared`, состав `data/db`/`data/preferences`/`data/repository`),
  Quirks/Conventions при затрагивании; статус фазы 3 в
  `.zcode/plans/kmp-ios-port.md`. Верификация: `markdownlint` зелёный.
