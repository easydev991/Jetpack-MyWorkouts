# Proposal

## Why

Полный стек androidTest после `in-memory-ui-tests` работает на in-memory
БД, но preferences-DataStore (настройки `appearance_prefs` и счётчики
review `review_counters`) в инструментальном прогоне по-прежнему пишут в
production-файлы (`filesDir/datastore/`): настройки и счётчики переживают
прогоны, состояние эмулятора протекает в тесты и обратно. Герметичность
прогона должна быть полной — тем же паттерном, что уже применён к БД.

## What Changes

- Ветвление пути preferences-DataStore под семантику тестового режима
  (transport — design D1, system property): androidMain-actual
  `preferencesDataStorePath`
  возвращает temp-каталог прогона внутри `cacheDir` с уникальным именем
  на процесс — оба стора (`appearance_prefs`, `review_counters`) получают
  пустые настройки и нулевые счётчики в каждом инструментальном прогоне.
- Transport тестового флага в `:shared` (приложение владеет флагом,
  shared на него ссылаться не может) — техническое решение в design.md.
- Production-файлы (`filesDir/datastore/*.preferences_pb`) в прогоне не
  создаются и не читаются; обычный запуск приложения не затронут.
- Расширение smoke-гварда `InMemoryDatabaseSmokeTest`: после запуска
  Activity production-файл `appearance_prefs.preferences_pb` в
  `filesDir/datastore/` отсутствует (TDD — гвард дописывается до правки
  и падает на текущем коде).
- Продакшен-поведение не меняется: ветка temp-пути достижима только в
  инструментальном прогоне. `:screenshot-tests` (свой runner и сид), iOS
  и JVM unit-тесты не затрагиваются.

## Capabilities

### New Capabilities

<!-- нет: инфраструктура тестов уже покрыта существующей capability -->

### Modified Capabilities

- `ui-test-infrastructure`: ADDED-требование «DataStore тестов —
  temp-файлы прогона» (оба стора на temp-каталоге cacheDir под тестовым
  флагом, уникальность на процесс, production-файлы не создаются) и
  MODIFIED-требование «Smoke-гвард активности переключения» (добавлен
  сценарий по отсутствию production-файла prefs после запуска Activity).

## Impact

- `shared/src/androidMain/.../preferences/DataStorePath.android.kt` —
  единственная поведенческая правка прод-кода (~20–30 строк с KDoc);
  кроме того — KDoc-правки в expect (commonMain `DataStorePath.kt`) и
  iosMain (`DataStorePath.ios.kt`), только текст (design D5);
  expect/actual-сигнатуры не меняются.
- `app/src/androidTest/.../MyWorkoutsTestRunner.kt` — transport флага
  (та же точка, что флаг БД, до `super.callApplicationOnCreate`).
- `app/src/androidTest/.../InMemoryDatabaseSmokeTest.kt` — гвард-дополнение.
- Без новых зависимостей; оба flavor (github, rustore) — полный прогон
  rustore-варианта обязателен перед архивацией.
