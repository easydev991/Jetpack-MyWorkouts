# Proposal

## Why

Полный стек androidTest после `in-memory-ui-tests` работает на in-memory
БД, но preferences-DataStore (настройки `appearance_prefs` и счётчики
review `review_counters`) в инструментальном прогоне по-прежнему пишут в
production-файлы (`filesDir/datastore/`): настройки и счётчики переживают
прогоны, состояние эмулятора протекает в тесты и обратно. Герметичность
прогона должна быть полной — той же целью, что и для БД (транспорт
иной — design D1).

## What Changes

- Ветвление пути preferences-DataStore под семантику тестового режима
  (transport — system property, а не флаг БД: `:app` зависит от
  `:shared`, наоборот нельзя — design D1): androidMain-actual
  `preferencesDataStorePath` возвращает путь temp-файла в каталоге
  прогона внутри `cacheDir` с уникальным на процесс именем — оба стора
  (`appearance_prefs`, `review_counters`) получают пустые настройки
  и нулевые счётчики в каждом инструментальном прогоне androidTest
  `:app`.
- Production-файлы (`filesDir/datastore/*.preferences_pb`) в этом
  прогоне не создаются и не читаются; обычный запуск приложения
  и `:screenshot-tests` (свой runner, property не ставит) не затронут.
- Расширение smoke-гварда `InMemoryDatabaseSmokeTest`: его правило
  `resetDataBeforeActivityLaunch` до запуска Activity удаляет обычные
  файлы сторов верхнего уровня `filesDir/datastore` (каталоги не
  трогает), и после запуска Activity с записью в сторы production-файлы
  обоих сторов (`appearance_prefs`, `review_counters`) в
  `filesDir/datastore/` отсутствуют (TDD — гвард дописывается до правки
  и падает на текущем коде).
- Продакшен-поведение не меняется: ветка temp-пути достижима только в
  androidTest `:app`. `:screenshot-tests` (свой runner и сид), iOS
  и JVM unit-тесты не затрагиваются.

## Capabilities

### New Capabilities

<!-- нет: инфраструктура тестов уже покрыта существующей capability -->

### Modified Capabilities

- `ui-test-infrastructure`: ADDED-требование «DataStore тестов —
  temp-файлы прогона» (оба стора на temp-каталоге cacheDir под системным
  property тестового режима, уникальность на процесс, production-файлы
  не создаются) и MODIFIED-требования «Переключение кастомным раннером
  на оба flavor» (раннер ставит и property тестового режима DataStore)
  и «Smoke-гвард активности переключения» (расширены требование и
  его сценарий «Гвард различает раннеры» — отсутствие production-файлов
  настроек и счётчиков после записи).

## Impact

- `shared/src/androidMain/.../preferences/DataStorePath.android.kt` —
  единственная поведенческая правка прод-кода (~20–30 строк с KDoc);
  кроме того — KDoc-правки в expect (commonMain `DataStorePath.kt`) и
  iosMain (`DataStorePath.ios.kt`), только текст (design D5);
  expect/actual-сигнатуры не меняются.
- `app/src/androidTest/.../MyWorkoutsTestRunner.kt` — transport property
  тестового режима DataStore
  (та же точка, что флаг БД, до `super.callApplicationOnCreate`).
- `app/src/androidTest/.../InMemoryDatabaseSmokeTest.kt` — гвард-дополнение.
- Документация: навык `kotlin-ui-testing` и `AGENTS.md` (раздел
  Project Structure, абзац про full-stack UI-тесты и буллет
  `data/preferences/`) —
  уточнение про DataStore на temp-файлах прогона.
- Без новых зависимостей; оба flavor (github, rustore) — полный прогон
  rustore-варианта обязателен перед архивацией.
