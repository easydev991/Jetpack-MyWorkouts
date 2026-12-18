# Design: hermetic-datastore-tests

## Context

После `in-memory-ui-tests` полный стек androidTest работает на in-memory
БД: раннер `MyWorkoutsTestRunner` до `super.callApplicationOnCreate`
ставит internal-флаг `useInMemoryDatabase` на `MyWorkoutsApplication`,
lazy `database` ветвится на `createInMemory`. Preferences-DataStore при
этом остался на production-файлах: обе фабрики
(`AppSettingsDataStore.create` — «appearance_prefs»,
`ReviewCountersDataStore.create` — «review_counters») строят файл через
общий KMP-путь `preferencesDataStorePath(context, name)` (expect в
commonMain; androidMain-actual — `context.preferencesDataStoreFile(name)`
= `filesDir/datastore/<name>.preferences_pb`; iosMain —
NSDocumentDirectory). Фабрики — `createWithPath` с лямбдой
`produceFile = { preferencesDataStorePath(context, name) }`;
process-singleton — `lazy` в `MyWorkoutsApplication` (повторный create на
тот же файл бросает `IllegalStateException`).

Ограничение: флаг живёт в `:app`, а точка ветвления — в `:shared`
(`:app` зависит от `:shared`, наоборот нельзя; friend-модулей нет).
Повторить в composition root ветвление `database` нельзя: в
main-класспасе `:app` типов DataStore нет (зависимость осталась только
`testImplementation` — `app/build.gradle.kts`), сторы собирают
фабрики `:shared`.

## Goals / Non-Goals

- Goal: оба стора в инструментальном прогоне читают и пишут temp-файлы
  прогона; production-файлы не создаются и не читаются.
- Goal: гвард-расширение smoke-теста, красное на текущем коде (TDD).
- Non-Goal: `:screenshot-tests` (свой runner и сид), iOS, JVM
  unit-тесты (`app/src/test` инжектят DataStore конструктором с
  `produceFile`) — не затрагиваются.
- Non-Goal: «истинно in-memory» DataStore (кастомный Storage) — не
  требуется.

## Decisions

### D1 — Transport property тестового режима в `:shared`: JVM system property

Раннер до `super.callApplicationOnCreate` (та же точка, что флаг БД)
ставит `System.setProperty("myworkouts.testDatastore", "true")`;
androidMain-actual читает `System.getProperty(...)` при каждом вызове
`preferencesDataStorePath` и при наличии значения возвращает temp-путь.
Property — имя-флаг: значение property не читается (каталог выбирает
сам actual, D2), важен лишь факт наличия. Transport тот же, что у
принятого в репо тест-хука `myworkouts.subscription_timeout_ms`
(читает `SubscriptionTimeout.kt`, ставит `SubscriptionTimeoutRule`).

Почему не public test-seam (мутабельная `var` в `:shared`): постоянная
публичная мутабельная точка в прод-API `:shared` ради одного тестового
вызова; property живёт только в процессе прогона, в release недостижима
(никто не ставит) — ветка temp-пути dead code, как и ветка флага БД.
Чтение property — наносекунды; кэш не нужен.

Имя property — строковый литерал в двух местах (раннер и actual) с
перекрёстными KDoc: public-константу в `:shared` заводить не будем
(расширение прод-поверхности). Дрейф литералов ловит файловый гвард:
не тот ключ — property не видна — стор остаётся на production-пути, и
запись из теста (D4) создаёт production-файл — красный одиночный прогон.

### D2 — Temp-путь: один каталог на процесс, имя с UUID

`preferencesDataStorePath` вызывается по разу на стор при его создании
(`produceFile` → lazy canonical-путь в хранилище DataStore; фабрики —
process-singleton в `MyWorkoutsApplication`, то есть дважды за
процесс). Actual возвращает путь файла, а не каталог:
`File(cacheDir/datastore-test-<UUID>/<name>.preferences_pb)` — суффикс
тот же, что у `preferencesDataStoreFile` (фабрика требует расширения
`preferences_pb`), имя файла у сторов разное — из `name` (одинаковый
путь у двух сторов дал бы `IllegalStateException` «multiple DataStores
active for the same file»). На процесс кэшируется только имя каталога
— top-level `lazy`-делегат androidMain-файла, `"datastore-test-" +
UUID.randomUUID()` (потокобезопасен по умолчанию); `cacheDir` у
`context` стабилен, иного состояния не нужно. UUID исключает коллизию
параллельных процессов, уникальность пути убирает «второй инстанс на
файл» из composition-root-лени. Уникальное имя делает повторное чтение
каталога невозможным — данные прогона не переживают прогон.

### D3 — Cleanup: без явного удаления

Явного удаления temp-каталогов нет: они живут в `cacheDir` (система
вытесняет) и благодаря UUID никогда не переиспользуются, поэтому
подчистка `datastore-test-*` в гварде не нужна — полный
androidTest-прогон живёт в одном процессе (KDoc
`InMemoryDatabaseSmokeTest`), а удаление живых temp-каталогов не
опасно, но бессмысленно: в datastore 1.3.0 запись пересоздаёт
родительский каталог (`FileStorage.writeScope`), чтение удалённого
файла тихо вернуло бы дефолты. Smoke-гвард до запуска
Activity (внешнее правило
`resetDataBeforeActivityLaunch`, до compose-правила) удаляет остаточные
файлы сторов — только обычные файлы верхнего уровня production-каталога
`filesDir/datastore` (`isFile`), без рекурсии: в подкаталогах живут
сторы SDK (`firebaseSessions` у Firebase Sessions —
`MultiProcessCoordinator` держит там lock-файл, после удаления он не
пересоздаётся и каждая операция SDK падает с ENOENT до конца процесса);
каталоги не трогаются даже пустые — `File.delete()` удаляет пустой
каталог, а `firebaseSessions/` на мгновение пуста между созданием
каталога и lock-файла. Чистая файловая
операция без касания репозитория/DAO, поэтому ветвление по флагу БД не
требуется (`deleteAllData` остаётся гейтнутым флагом БД, как в
`in-memory-ui-tests`): на production-пути файл создаёт запись теста
(D4) — красный детерминирован.

### D4 — Гвард-дополнение

К существующему ассерту БД добавляются запись в стор настроек и
`assertFalse` на
`File(context.filesDir, "datastore/appearance_prefs.preferences_pb")`
после `waitUntil` загрузки экрана и ассерта БД. Запись (`setUseDynamicColors`
со значением, инвертированным к текущему) обязательна: только чтение файл
не создаёт — в datastore 1.3.0 каталог и файл появляются лишь в
`writeScope` при изменившемся значении, поэтому запуска Activity (тему и
динамические цвета `MainActivity` читает из dataStore уже в композиции,
`collectAsState` в `setContent`) для красного недостаточно — без записи
гвард зелёный и на production-пути (подтверждено прогоном: XML с
`failures="0"` на коде без temp-ветки). Сам `MainUiState.Success` от
DataStore не зависит — он гарантирует лишь открытие БД. TDD: дополнение
пишется до правки прод-кода и падает в одиночном прогоне (`make test-one`)
на текущем коде — на production-пути файл создаёт запись теста. Запись —
через production-API стора. Прямой гвард счётчиков: после ассерта
настроек — запись `incrementCreatedEntriesCount()` в стор счётчиков,
`assertFalse` на `datastore/review_counters.preferences_pb`, затем
`reset()` — счётчики прогона остаются нулевыми (сценарий «Пустые
настройки и нулевые счётчики в прогоне»). На production-пути ассерт
счётчиков недостижим — тест падает на ассерте настроек; это осознанно:
ассерт счётчиков страхует самостоятельный дрейф пути `review_counters`
(фабрика перестаёт звать `preferencesDataStorePath`), а дрейф литерала
property уводит в production оба стора сразу и ловится ассертом
настроек. Аномалия ART API 36 (см. KDoc
`InMemoryDatabaseSmokeTest`): безусловных ассертов флага раннера или
property в androidTest не вводить — гвард файловый.

### D5 — Границы платформ

- iosMain не меняется (путь `documentDirectoryPath`, пользователей
  iOS-версии нет); только KDoc-уточнение, что temp-ветка — Android-тест.
- `:screenshot-tests` — свой runner, property не ставит: production-путь,
  поведение не меняется.
- expect/actual-сигнатуры не меняются; commonMain — только KDoc.

## Risks / Trade-offs

- [Литерал имени property в двух местах] → дрейф ловит файловый гвард
  (красный одиночный прогон: запись из теста создаёт production-файл).
- [Несколько DataStore-инстансов на один temp-файл] → не возникает:
  путь уникален на процесс, создатель один — composition-root `lazy`.
- [Вытеснение temp-каталога из cacheDir посреди прогона] → практически
  исключено: очистка cacheDir системой — реакция на нехватку места на
  устройстве, в прогоне не ожидается; на файловый гвард потеря
  temp-файла не влияет — запись пересоздаёт родительский каталог
  (`mkdirs` в `FileStorage.writeScope`, datastore 1.3.0 — как в D3;
  постоянно открытого fd нет — handle файла живёт только внутри
  read/write-scope), а потеря тестовых настроек на ассерты не влияет.
- [Аномалия ART API 36] → файловый гвард, безусловных ассертов нет
  (D4).
- [Гвард удаляет production-настройки эмулятора] → тестовое устройство,
  побочное действие по образцу существующего `deleteDatabase`; правило
  удаляет только обычные файлы верхнего уровня `filesDir/datastore` —
  там только сторы приложения; каталоги (в т.ч. подкаталоги SDK вроде
  `firebaseSessions`, пустые в окне создания) не трогаются (D3).
- [Запись гварда в стор настроек] → на temp-пути живёт в temp-файле
  прогона; инвертированный `useDynamicColors` держится до конца процесса,
  semantics UI-тестов от него не зависят.
- [Запись гварда в стор счётчиков] → после ассерта `reset()` возвращает
  счётчики к дефолтам; на production-пути ассерт счётчиков недостижим
  (D4).
