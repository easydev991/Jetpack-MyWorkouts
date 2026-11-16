# Design — move-data-to-common-main (фаза 3 KMP-порта)

## D1 — порядок этапов: Room KMP сначала в `:shared`, потом DataStore, потом репозиторий

Порядок продиктован зависимостями: сначала в `:shared` переезжает
стандартный набор (tasks 1.3/1.4), затем Room-слой одним компилируемым
шагом — entities/DAOs/`Mappers`/`WorkoutDatabase` вместе с
expect/actual-фабрикой и правкой composition root (task 2.1) →
DataStore → `RoomWorkoutDataRepository`. Фабрика `WorkoutDatabase`
ссылается на entities/DAOs и seed-callback с типом `StandardExercise`,
а `:shared` не может ссылаться на классы `:app` — поэтому фабрика
переезжает одним шагом с Room-классами, не раньше них. Data-слой
переезжает как единая
страта, но по шагам, чтобы каждый шаг верифицировался компиляцией и
`make test` (тот же принцип страховки, что в фазе 2: зелёный гейт между
шагами). Репозиторий — последним: он «склеивает» Room и домен-порт,
его переезд требует обоих.

## D2 — Room KMP: таргеты, драйвер, компилятор

Room 2.8.5 уже в каталоге (в `:app`); для `:shared` подключаются
`room-runtime` (commonMain), `room-compiler` через KSP на android- и
iOS-таргетах и `androidx.sqlite:sqlite-bundled` в `iosMain` (нативный
SQLite, зашитый в бинарник). Транзакции — общий API room-runtime:
`useWriterConnection` + `Transactor.immediateTransaction`
(extension `RoomDatabase.withTransaction` — только androidMain;
room-ktx остаётся Android-артефактом совместимости; после
переезда `:app` от room-ktx отказывается, если явных пользователей
не осталось). Версия Room не бампается — 2.8.5 KMP-ready и проверена
на Android. Новая каталог-запись здесь одна —
`androidx.sqlite:sqlite-bundled`; room-записи уже в каталоге
(`gradle/libs.versions.toml:75–78`) — только подключаются в
`:shared` (задача 1.1).

Ключевая верификация транзакций — общего API `useWriterConnection` +
`Transactor.immediateTransaction` (extension `RoomDatabase.withTransaction`
— только androidMain, см. выше), FK-исключений,
`RoomDatabase.Callback`, `Migration`-оверлоадов и
`RoomDatabaseConstructor` в KMP builder'е — ранний спайк в задаче
инфраструктуры: компиляция общего `useWriterConnection` +
`immediateTransaction`,
catch `androidx.sqlite.SQLiteException`, `addCallback` с
`RoomDatabase.Callback` и `Migration.migrate` на
`SQLiteConnection`-оверлоадах (см. D3), `@ConstructedBy` +
`expect object : RoomDatabaseConstructor<WorkoutDatabase>` на обоих
таргетах ДО массового переезда
(fallback для catch — если общий catch не ловит android
`SQLiteConstraintException` на реальном android-рантайме:
транслирующий wrapper в `androidMain`; fallback для Callback —
prepopulate проверкой `count==0` после build, см. D3). Рантайм-кейсы
catch-дискриминации исполняются androidTest'ом на
устройстве/эмуляторе — на JVM-хосте android.jar — заглушки, host-часть
спайка только компилирует (D6/D7).

## D3 — фабрики БД: expect/actual, prepopulate остаётся callback'ом

`WorkoutDatabase.create(context, standardExercises)` / `createInMemory`
делятся на: общий код — `commonMain`: объявление `@Database` с
`@ConstructedBy` + `expect object :
RoomDatabaseConstructor<WorkoutDatabase>` (требование Room KMP для
iosMain-фабрики, строящей БД reified
`Room.databaseBuilder<WorkoutDatabase>(path)`), DAOs, `MIGRATION_3_4` и
seed-логика callback'а — с переносом с Android-only
`SupportSQLiteDatabase`-оверлоадов (текущие `Migration.migrate(db)` и
`Callback.onCreate(db)`) на KMP-варианты
`migrate(connection: SQLiteConnection)` /
`onCreate(connection: SQLiteConnection)`; тело переносимо — `execSQL` и
транзакции есть в общем API androidx.sqlite; построение builder'а —
`expect fun workoutDatabaseBuilder(context: PlatformContext, name:
String, inMemory: Boolean): RoomDatabase.Builder<WorkoutDatabase>`:
`androidMain` —
`Room.databaseBuilder/inMemoryDatabaseBuilder(context…)`,
`iosMain` — builder по пути документа + `BundledSQLiteDriver()`.
Контекст доставляется платформо-нейтрально: `expect class
PlatformContext` — в `androidMain` `actual typealias` на
`android.content.Context`, в `iosMain` — маркерный тип; параметр
приходит из composition root `MyWorkoutsApplication` (manual DI —
Context передаётся явно, глобального контекст-холдера в проекте нет).
`addCallback(seedCallback(standardExercises))` остаётся в общем коде
`WorkoutDatabase` (Callback доступен в KMP builder'е 2.8.5; верификация —
тот же ранний спайк D2; fallback — prepopulate проверкой `count==0`
после build, откат семантики «только первое создание» оговаривается
отдельно). `:app` вызывает платформенную фабрику-обёртку с тем же
контрактом (`WorkoutDatabaseFactory.create(context, standardExercises)` и
`createInMemory(context, standardExercises)` для androidTest-фикстур,
tasks 2.2) — composition root `MyWorkoutsApplication` меняется точечно.

## D4 — стандартные упражнения: шаблон в commonMain, имена — платформенные

`StandardExercise`/`StandardCategory` (чистые data-классы) и шаблон
набора — 13 позиций (ключ имени, категория, тип измерения, номер иконки)
и 5 категорий (имя-ключ, `colorArgb`) — в `commonMain` без иконок и
ресурсов. `androidMain`: `standardExercises(context)` резолвит ключи
по имени — `context.resources.getIdentifier(key, "string",
context.packageName)`; строковые ресурсы `exercise_*` остаются в
`:app` — `:shared` не может ссылаться на `R` класс `:app`
(зависимость однонаправленная `app→shared`), res-каталогов у `:shared`
нет. Поведение прежнее — локализация фиксируется при первом запуске;
расхождение ключа шаблона и ресурса (getIdentifier → 0 при опечатке
ключа) ловит рантайм-тест `StandardExercisesLocalizationTest`;
контракт-тест 1.3 проверяет только структуру шаблона (ключи без
резолва в ресурсы). `iosMain`: временный en-словарь
ключ → английское название (контракт набора — спецификация для него,
а не тест-покрытие: полнота en-словаря рантаймно в этой фазе не
проверяется — JVM-тест 1.3 исполняется на android-варианте, iOS-гейты
1.5/5.2 — только компиляция; верификация полноты — на iOS-конверте
(первый инструментальный прогон) или отдельным iosTest; локализация
iOS-ресурсами — там же). `ExerciseIcons` остаётся в `ui/` `:app`: иконки —
ui-слой, в data идёт только `iconNumber: Int`. Контракт «13 записей
без дублей» — новый JVM-тест задачи 1.3 (сегодня он закреплён только
androidTest'ами — `WorkoutDatabaseTest`,
`StandardExercisesLocalizationTest`); размещение теста, проверка
commonMain после переезда и нетронутый `StandardCategoriesTest` —
см. D7. Номера иконок шаблона после расщепления —
литеральные `Int` в commonMain: компилятор не связывает их с
`ExerciseIcons.byNumber`, а `resolve` при неизвестном номере молча
возвращает `null` (задокументированный MVP-выбор) — рассинхрон
«шаблон ↔ таблица иконок» стал бы невидимым (`ExerciseIconsTest`
покрывает только `resolve`, не набор). Единый источник номеров —
**контракт-тест** (задача 1.3): каждый `iconNumber` шаблона обязан
присутствовать в `ExerciseIcons.byNumber` — громкий фейл вместо
тихого исчезновения иконки. Перенос констант в `:shared` отклонён:
drawable-маппинг не уезжает из `:app`, единого компилируемого
источника всё равно не будет, а data-слой получает словарь ui-иконок
— связь в неправильную сторону.

## D5 — DataStore KMP: PreferenceDataStoreFactory, путь файла — actual

`AppSettingsDataStore` (339 LOC) и `ReviewCountersDataStore` (142 LOC)
переезжают в `commonMain`: ключи, логика `edit`/flow — без изменений;
android-делегат `preferencesDataStore` (singleton по Context) заменяется
на `PreferenceDataStoreFactory.createWithPath(scope, produceFile)` — `produceFile`
(путь к файлу настроек) — expect/actual над тем же `PlatformContext`
(D3): `androidMain` — `File(context.filesDir,
"datastore/<name>.preferences_pb")` — тот же путь, что даёт делегат
`Context.preferencesDataStoreFile(name)` (datastore-preferences 1.3.0
кладёт файл в подкаталог `datastore/` внутри filesDir; файл прямо в
filesDir молча сбросил бы настройки и счётчики ревью существующих
пользователей); `iosMain` — документная директория NSDocumentDirectory
(путь свободный — пользователей iOS-версии пока нет).
Scope DataStore создаётся на стороне `:app` (composition root), как и
сейчас создается singleton, — паттерн фабрики `create(...)` сохраняется,
сигнатура дополняется scope-параметром от composition root
(tasks 3.1/3.2). Имена файлов настроек (`*.preferences_pb`) не меняются —
существующие настройки пользователей читаются как есть.

## D6 — репозиторий: переезд целиком, FK-safety net платформо-нейтрален

`RoomWorkoutDataRepository` переезжает в `commonMain` без изменения
контракта порта: DAO-поля, `Flow.map`-цепочки, валидация, транзакции —
как есть, кроме двух содержательных правок. Первая — `recoverCatching`
в `deleteExercise`: catch расширяется с
`android.database.sqlite.SQLiteConstraintException` до common
`androidx.sqlite.SQLiteException` (androidx.sqlite 2.5+; на Android —
typealias на android-класс, поэтому общий catch шире текущего: ловит
и не-констрейнт SQLite-сбои — диск/повреждение БД). Расширение не
меняет семантику только при дискриминации констрейнта (парсинг
сообщений на Android отвергнут — edit-delete-exercise, design
Decision 8): дискриминатор —
expect/actual; androidMain — после общего catch проверка
`is android.database.sqlite.SQLiteConstraintException` (иначе rethrow
исходного исключения), iosMain — message-чек
(`"constraint" in e.message`: Room бросает common тип с тем же
сообщением ограничения, дискриминатор только сообщение).
Не-констрейнт сбои не маппятся в `LinkedEntriesDeletionException` —
семантика «race между pre-check и deleteById» сохраняется. Спайк D2
верифицирует дискриминацию рантаймно androidTest'ом на
устройстве/эмуляторе (typealias-путь, включая негативный кейс:
не-констрейнт SQLiteException не маппится); на JVM-хосте
(testAndroidHostTest) рантайм-кейсы неисполнимы — android.jar там
заглушки, host-часть спайка — только компиляция (см. D2); на iOS
спайк ограничен компиляцией —
рантайм-верификация message-дискриминатора откладывается на
iOS-конверт (первый инструментальный прогон репозитория на iOS; при
несовпадении сообщений — fallback-дискриминатор, оговаривается на
конверте).

Вторая правка — источник времени: 4 сайта `System.currentTimeMillis()`
в репозитории (`updateEntry`, `addCategory`, restore-путь
импорта, восстановление стандартного набора после `deleteAllData`) —
JVM-only API (`java.lang.System`): в commonMain не компилируется, при
этом импорта не требует (java.lang резолвится на JVM неявно), поэтому
ни белый список импортов (task 2.1), ни fallback-списки D2/D6 его не
видят — ловит только iOS-компиляция таргетов (гейты 4.3/5.2).
Замена — `kotlin.time.Clock` из stdlib (Kotlin 2.4.21,
`gradle/libs.versions.toml:20`) — единственный вариант: в
kotlinx-datetime 0.8.0, подключённом в `:shared`, `Instant` и `Clock`
из основного артефакта удалены (0.8.0-rc02: «published without
`Instant` and `Clock`», их содержит отдельный compatibility-артефакт;
класса `kotlinx.datetime.Clock` в jar нет — проверено javap) — без
compatibility-артефакта альтернативы нет, deprecated API в проекте
не используется. Тот же шаг для 2 сайтов
в `WorkoutDatabase`
(миграция и seed, строки 89 и 158) — см. D3 и task 2.1. Прецедент в
проекте: `ImportBackupUseCase` в commonMain уже обходится без
`System.currentTimeMillis()` (комментарий, строка 299).

## D7 — тесты: Room-тесты остаются в `:app` androidTest

DAO/репозиторий/миграция тестируются instrumented-тестами
(`app/src/androidTest`, Room на устройстве, `MigrationTestHelper`) —
они не переезжают: Room KMP unit-инфраструктуры на android-хосте
(Robolectric) в проекте нет, заведение её — вне объёма. Существующий
`StandardCategoriesTest` (контракт категорий) остаётся в JVM
`app/src/test` без изменений; контракт набора «13 записей без дублей»
закрепляется новым TDD-тестом задачи 1.3 там же (tasks 1.3/1.4).
Оба после переезда кода проверяют commonMain `standardCategories` и
шаблон через android-вариант `:shared`. Чистые функции,
поддающиеся host-тесту без Room
(шаблон набора), при переезде получают JVM-тест в `app/src/test` по
TDD. iOS-компиляция всего data-слоя — главный детектор
android-протечек (аналог фазы 2); commonTest для data-кода не
заводится до iOS-конверта (хост-исполнение тестов `:shared`,
`testAndroidHostTest` из фазы 2, — задел под него).

## D8 — гейты и правки `:app`

Гейт этапов — `make test` (первый вызов `run_tests` покрывает
JVM-тесты `:app`, второй — `:shared:testAndroidHostTest`)+ точечный
`compileKotlinIosSimulatorArm64`; финальный гейт — `make check`,
`compileGithubDebugAndroidTestKotlin` (androidTest-фикстуры собираются
против переезженного кода), полный `make android-test`, iOS-компиляция
обоих таргетов. `:app` правится только удалением переезженного и
тонкой адаптацией composition root и вызывателей
(`AppDataViewModel` — провайдеры стримов уже на kotlinx.io; без
сигнатурных правок). Guard-архитектура не расширяется: чистота
data-слоя детектится компиляцией iOS-таргетов (D7), `DomainPurityTest`
продолжает сканировать только `domain/`. Detekt-бюджет не растёт
(`maxIssues: 5`), новые предупреждения исправляются по ходу.
