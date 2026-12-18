# Spec Delta: ui-test-infrastructure

## ADDED Requirements

### Requirement: DataStore тестов — temp-файлы прогона

Под тестовым флагом раннера оба preferences-стора (`appearance_prefs`,
`review_counters`) SHALL писать в temp-каталог прогона внутри cacheDir
с уникальным именем на процесс. Production-файлы
(`filesDir/datastore/*.preferences_pb`) в инструментальном прогоне
SHALL NOT создаваться и читаться. Обычный запуск приложения SHALL
использовать production-путь, как раньше.

#### Scenario: Пустые настройки и нулевые счётчики в прогоне

- **WHEN** выполняется инструментальный прогон androidTest
- **THEN** оба стора читают и пишут temp-файлы прогона
- **AND** настройки и счётчики review стартуют с дефолтов и не
  переживают прогон

#### Scenario: Production-файлы prefs отсутствуют после прогона

- **WHEN** в прогоне запущена Activity и экран загрузился
- **THEN** production-файл настроек в `filesDir/datastore/`
  отсутствует
- **AND** temp-файлы живут в cacheDir и production-данные не
  загрязняют

#### Scenario: Обычный запуск приложения не затронут

- **WHEN** приложение запущено вне инструментального прогона
- **THEN** оба стора используют production-путь
  `filesDir/datastore/`, как раньше
- **AND** ветка temp-пути недостижима (dead code в release)

## MODIFIED Requirements

### Requirement: Smoke-гвард активности переключения

В androidTest SHALL существовать smoke-тест переключения: после запуска
Activity и загрузки экрана файлы БД (`getDatabasePath(DATABASE_NAME)`)
и настроек DataStore SHALL NOT существовать. Остаточные файлы SHALL
удаляться до запуска Activity (внешнее правило вокруг compose-правила);
перед проверкой тест SHALL дождаться загрузки экрана. На дефолтном
раннере тест SHALL падать в одиночном прогоне (файлы создаются),
гвардя активность переключения.

#### Scenario: Гвард различает раннеры

- **WHEN** smoke-тест выполняется на кастомном раннере
- **THEN** остаточные файлы (БД и `filesDir/datastore/`) удалены до
  запуска Activity (внешнее правило), экран дождался загрузки
- **AND** после запуска Activity файл БД и production-файл настроек
  (`appearance_prefs.preferences_pb`) отсутствуют и тест зелёный
- **AND** на дефолтном раннере тот же тест падает в одиночном
  прогоне (`test-one`) — файлы существуют
