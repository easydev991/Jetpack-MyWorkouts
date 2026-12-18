# Spec Delta: ui-test-infrastructure

## ADDED Requirements

### Requirement: DataStore тестов — temp-файлы прогона

Когда кастомный раннер до `Application.onCreate` ставит системное
property тестового режима, оба preferences-стора (`appearance_prefs`,
`review_counters`) SHALL писать в temp-каталог прогона внутри cacheDir
с уникальным именем на процесс; production-файлы
(`filesDir/datastore/*.preferences_pb`) SHALL NOT создаваться и
читаться. Без property (обычный запуск, `:screenshot-tests`) SHALL
использоваться production-путь.

#### Scenario: Пустые настройки и нулевые счётчики в прогоне

- **WHEN** выполняется инструментальный прогон androidTest `:app`
  под кастомным раннером
- **THEN** оба стора читают и пишут temp-файлы прогона
- **AND** настройки и счётчики review стартуют с дефолтов и не
  переживают прогон

#### Scenario: Production-файлы prefs отсутствуют после прогона

- **WHEN** в прогоне запущена Activity, экран загрузился и выполнена
  запись в сторы настроек и счётчиков
- **THEN** production-файлы обоих сторов в `filesDir/datastore/`
  отсутствуют
- **AND** temp-файлы живут в cacheDir, production-каталог не
  загрязняется

#### Scenario: Обычный запуск приложения не затронут

- **WHEN** приложение запущено вне инструментального прогона или
  выполняется прогон `:screenshot-tests` (свой раннер без property)
- **THEN** оба стора используют production-путь
  `filesDir/datastore/`, как раньше
- **AND** ветка temp-пути недостижима (dead code в release)

## MODIFIED Requirements

### Requirement: Переключение кастомным раннером на оба flavor

Переключение SHALL выполняться кастомным `AndroidJUnitRunner`, который
до создания приложения ставит internal-флаг на `MyWorkoutsApplication`
(до первого обращения к lazy `database`) и системное property
тестового режима DataStore. Раннер SHALL быть зарегистрирован как
`testInstrumentationRunner` в `app/build.gradle.kts` и SHALL действовать
на оба flavor (github, rustore) без дополнительной настройки. Рефлексия
и DI-фреймворки SHALL NOT использоваться.

#### Scenario: Раннер активен в обоих flavor

- **WHEN** выполняется прогон androidTest с flavor github или rustore
- **THEN** переключение на in-memory активно в обоих случаях
- **AND** property тестового режима DataStore установлено в обоих
  случаях
- **AND** дополнительной flavor-специфичной настройки раннера нет

#### Scenario: Флаг установлен до первого обращения к БД

- **WHEN** приложение создаётся в инструментальном прогоне
- **THEN** флаг установлен до первого обращения к lazy `database`
- **AND** БД создаётся сразу как in-memory (без переключения на ходу)

### Requirement: Smoke-гвард активности переключения

В androidTest SHALL существовать smoke-тест переключения: после запуска
Activity, загрузки экрана и записи в сторы файл БД и production-файлы
DataStore SHALL NOT существовать. Остаточные файлы SHALL удаляться до
запуска Activity; тест SHALL дождаться загрузки экрана. Пока переключение
не работает, тест SHALL падать в одиночном прогоне: на дефолтном
раннере — по файлу БД, на кастомном без property тестового режима
DataStore — по файлу настроек.

#### Scenario: Гвард различает раннеры

- **WHEN** smoke-тест выполняется на кастомном раннере с property
  тестового режима DataStore
- **THEN** остаточные файлы (БД и файлы сторов верхнего уровня
  `filesDir/datastore/`, каталоги не трогаются) удалены до
  запуска Activity (внешнее правило вокруг compose-правила), экран
  дождался загрузки
- **AND** после запуска Activity и записи в сторы файл БД
  (`getDatabasePath(DATABASE_NAME)`), production-файл настроек
  (`appearance_prefs.preferences_pb`) и файл счётчиков
  (`review_counters.preferences_pb`) отсутствуют, тест зелёный
- **AND** на дефолтном раннере тот же тест падает в одиночном прогоне
  по ассерту файла БД — файл БД существует, до записи в стор и ассерта
  настроек тест не доходит
- **AND** на кастомном раннере без property тестового режима DataStore
  тест падает в одиночном прогоне (`test-one`) по ассерту
  production-файла настроек — файл создан записью теста при зелёном
  ассерте БД
