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

## Goals / Non-Goals

- Goal: оба стора в инструментальном прогоне читают и пишут temp-файлы
  прогона; production-файлы не создаются и не читаются.
- Goal: гвард-расширение смоук-теста, красное на текущем коде (TDD).
- Non-Goal: `:screenshot-tests` (свой runner и сид), iOS, JVM
  unit-тесты (`app/src/test` инжектят DataStore конструктором с
  `produceFile`) — не затрагиваются.
- Non-Goal: «истинно in-memory» DataStore (кастомный Storage) — не
  требуется.

## Decisions

### D1 — Transport флага в `:shared`: JVM system property

Раннер до `super.callApplicationOnCreate` (та же точка, что флаг БД)
ставит `System.setProperty("myworkouts.inMemoryDatastore", "true")`;
androidMain-actual читает `System.getProperty(...)` при каждом вызове
`preferencesDataStorePath` и при наличии значения возвращает temp-путь.

Почему не public test-seam (мутабельная `var` в `:shared`): постоянная
публичная мутабельная точка в прод-API `:shared` ради одного тестового
вызова; property живёт только в процессе прогона, в release недостижима
(никто не ставит) — ветка temp-пути dead code, как и ветка флага БД.
Чтение property — наносекунды; кэш не нужен.

Имя property — строковый литерал в двух местах (раннер и actual) с
перекрёстными KDoc: public-константу в `:shared` заводить не будем
(расширение прод-поверхности). Дрейф литералов ловит файловый гвард:
не тот ключ — property не видна — production-файл создан — красный
одиночный прогон.

### D2 — Temp-путь: один каталог на процесс, имя с UUID

`preferencesDataStorePath` вызывается по разу на стор при его создании
(`produceFile` → lazy `canonicalPath` в `OkioStorage`; фабрики —
process-singleton в `MyWorkoutsApplication`, то есть дважды за
процесс). Каталог вычисляется один раз в lazy-делегате
androidMain-файла — `File(context.cacheDir, "datastore-test-" +
UUID.randomUUID())` — и переиспользуется обоими сторами (разные имена
файлов из `name`). UUID исключает коллизию параллельных процессов.
Уникальность пути гарантирует, что `IllegalStateException` «второй
инстанс на файл» из composition-root-лени не возникает. Уникальное имя
делает повторное чтение каталога невозможным — данные прогона не
переживают прогон.

### D3 — Cleanup: без явного удаления

Явного удаления temp-каталогов нет: они живут в `cacheDir` (система
вытесняет) и благодаря UUID никогда не переиспользуются, поэтому
подчистка `datastore-test-*` в гварде не нужна — полный
androidTest-прогон живёт в одном процессе (KDoc
`InMemoryDatabaseSmokeTest`), классы полной сюиты к моменту гварда уже
создали сторы, а удаление их живых temp-каталогов — undefined (в
datastore 1.3.0 запись пересоздаёт родительский каталог
`OkioStorage.writeScope`, чтение удалённого файла тихо вернуло бы
дефолты). Смоук-гвард до запуска Activity (внешнее правило
`resetDataBeforeActivityLaunch`, до compose-правила) удаляет только
production-каталог `filesDir/datastore` — чистая файловая операция без
касания репозитория/DAO, поэтому ветвление по флагу не требуется
(`deleteAllData` остаётся флаг-гейтнутым, как в `in-memory-ui-tests`):
на дефолтном раннере файл появляется от текущего запуска — красный
детерминирован.

### D4 — Гвард-дополнение

К существующему ассерту БД добавляется `assertFalse` на
`File(context.filesDir, "datastore/appearance_prefs.preferences_pb")`
после `waitUntil` загрузки экрана: тему и динамические цвета
`MainActivity` собирает из dataStore уже в композиции (`collectAsState`
в `setContent`, до рендера контента), поэтому к моменту ассерта чтение
`appearance_prefs` начато; сам `MainUiState.Success` от DataStore не
зависит — он гарантирует лишь открытие БД. TDD: дополнение пишется до
правки прод-кода и
падает в одиночном прогоне (`make test-one`) на текущем коде — под
тестовым раннером файл создаётся. Аномалия ART API 36 (см. KDoc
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
  (красный solo-прогон: production-файл создан).
- [Несколько DataStore-инстансов на один temp-файл] → не возникает:
  путь уникален на процесс, создатель один — composition-root `lazy`.
- [Вытеснение temp-каталога из cacheDir посреди прогона] → практически
  исключено (каталог держится открытым fd DataStore весь прогон);
  потеря тестовых настроек на ассерты не влияет.
- [Аномалия ART API 36] → файловый гвард, безусловных ассертов нет
  (D4).
- [Гвард удаляет production-настройки эмулятора] → тестовое устройство,
  побочное действие по образцу существующего `deleteDatabase`.
