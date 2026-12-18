# Tasks: hermetic-datastore-tests

## 1. Гвард — TDD красная фаза

- [x] 1.1 Расширить `InMemoryDatabaseSmokeTest` (design D4): правило
      `resetDataBeforeActivityLaunch` до запуска Activity дополнительно
      удаляет элементы верхнего уровня production-каталога
      `filesDir/datastore` (чистая файловая операция, без ветвления по
      флагу и без рекурсии — design D3; отбор только обычных файлов —
      задача 1.2); после `waitUntil` и ассерта БД — запись в стор
      настроек (`setUseDynamicColors` с инверсией текущего значения) и
      `assertFalse` на
      `File(context.filesDir, "datastore/appearance_prefs.preferences_pb")`;
      KDoc — расширение гварда на DataStore и ссылка на аномалию ART
      API 36 (design D4). Проверка: сборка
      `./gradlew assembleGithubDebugAndroidTest` зелёная (правка в
      androidTest source set — app-сборка его не компилирует).
- [x] 1.2 Правило удаляет только обычные файлы (design D3):
      `listFiles()?.filter { it.isFile }?.forEach { it.delete() }`;
      KDoc правила и класса — синхронно. Проверка: сборка
      `./gradlew assembleGithubDebugAndroidTest` зелёная.
- [x] 1.3 Прямой гвард счётчиков (design D4): после prefs-ассерта —
      запись `incrementCreatedEntriesCount()` в
      `application.reviewCountersDataStore`, `assertFalse` на
      `File(context.filesDir, "datastore/review_counters.preferences_pb")`,
      затем `reset()` (счётчики прогона остаются нулевыми); KDoc —
      синхронно. Проверка: сборка
      `./gradlew assembleGithubDebugAndroidTest` зелёная.
- [x] 1.4 Зафиксировать красный на финальном гварде (после 1.2/1.3 —
      единственный точечный прогон секции):
      `make test-one CLASS=com.myworkouts.InMemoryDatabaseSmokeTest`
      на текущем прод-коде падает по prefs-ассерту настроек
      (production-файл создан записью из теста) при зелёном ассерте БД.
      Предусловие — подключённый эмулятор (`adb devices`); нет
      устройства — эскалация владельцу, попытки не повторять.
      Проверка: свежий XML прогона содержит фейл
      `app_when_main_screen_loaded_then_database_file_not_created`
      с сообщением про файл настроек.

## 2. Реализация temp-пути DataStore

- [x] 2.1 Раннер `MyWorkoutsTestRunner`: до `super.callApplicationOnCreate`
      ставить `System.setProperty("myworkouts.testDatastore", "true")`
      (design D1 — имя-флаг: значение не читается, важен факт наличия
      property); KDoc — transport property тестового режима DataStore в `:shared`,
      перекрёстная
      ссылка на androidMain-actual. Проверка: сборка
      `assembleGithubDebugAndroidTest` зелёная (правка в androidTest
      source set — app-сборка его не компилирует). Литерал property
      сверяется с actual в 2.2.
- [x] 2.2 androidMain-actual `preferencesDataStorePath`
      (`DataStorePath.android.kt`, design D1/D2): при наличии значения
      property возвращать путь temp-файла
      `cacheDir/datastore-test-<UUID>/<name>.preferences_pb` — имя
      каталога одно на процесс (top-level `lazy` androidMain-файла),
      суффикс — как у `preferencesDataStoreFile`; иначе — production-путь
      как раньше. KDoc: семантика property тестового режима (наличие property,
      значение не читается), уникальность на процесс, причина литерала
      без public-константы. expect-KDoc
      (commonMain) и iosMain KDoc — только текст: temp-ветка
      android-тестовая, iOS-путь не меняется.
      Проверка: `./gradlew ktlintCheck :shared:detekt` зелёные
      (точечный прогон вместо полного `make lint` — он в 3.1); литерал
      property совпадает с раннером (2.1) — сверка `rg` по двум файлам.
- [x] 2.3 Зафиксировать зелёный гвард: точечный прогон
      `make test-one CLASS=com.myworkouts.InMemoryDatabaseSmokeTest`
      зелёный — все ассерты (БД, файл настроек, файл счётчиков)
      проходят. Предусловие — как в 1.4. Проверка: свежий XML прогона
      без фейлов.

## 3. Гейты и полные прогоны

- [x] 3.1 Дешёвые гейты сборки — до долгих эмуляторных прогонов:
      `make format && make lint && make test`. Проверка: все три цели
      зелёные (полные прогоны 3.2/3.3 идут по финальному коду).
- [x] 3.2 Полный androidTest flavor github на temp-DataStore:
      `make android-test FLAVOR=github` (фон; после завершения — отчёт
      test_report.py, все классы зелёные). Предусловие — подключённый
      эмулятор (`adb devices`); нет устройства — эскалация владельцу,
      попытки не повторять. Первые минуты — сборка и установка APK
      (активность на эмуляторе нулевая), это не зависание. Один прогон →
      один отчёт: повторный запуск ради того же отчёта запрещён. Упал
      тест, рассчитывавший на переживание настроек между прогонами, —
      править тест (герметичность обязательна), не production-код; иная
      причина фейла — эскалация владельцу. Проверка: XML-отчёт 0 фейлов.
- [x] 3.3 Полный androidTest flavor rustore (раннер общий, настройка не
      нужна — требование спеки ui-test-infrastructure «Переключение
      кастомным раннером на оба flavor»): `make android-test
      FLAVOR=rustore`
      (фон, отдельной командой после 3.2 — один flavor за прогон;
      предусловие и правила — как в 3.2). Проверка: XML-отчёт 0 фейлов.
- [x] 3.4 Гейт `:shared` — `make test-kmp`: задача 2.2 правит модуль в
      трёх source set'ах (androidMain — поведение, commonMain и iosMain —
      KDoc), а iOS-таргет не собирает ни одна задача выше (`make test`
      в 3.1 гоняет лишь `:shared:testAndroidHostTest`). Проверка: JVM и iOS
      зелёные, сверка тест-каунтов без расхождения.

## 4. Документация и валидация change

- [x] 4.1 Актуализировать навык `kotlin-ui-testing` (SKILL.md буллет
      «Интеграционные тесты» и `references/activity-integration.md`) и
      две точки в `AGENTS.md` (раздел Project Structure, абзац
      «Тесты зеркалят source… / Full-stack UI-тесты»): герметичность
      прогона — БД in-memory + DataStore на temp-файлах (grep по
      «DataStore»/«preferences» — упоминать только там, где описан прогон
      полного стека). Вторая точка `AGENTS.md` — буллет `data/preferences/`
      того же раздела: после «иначе настройки пользователей сбросятся»
      дополнить «; в инструментальном прогоне androidTest — temp-каталог
      `cacheDir`». Проверка (позитивная):
      `rg -n 'temp-(файл|каталог)' .agents/skills/kotlin-ui-testing/SKILL.md
      .agents/skills/kotlin-ui-testing/references/activity-integration.md
      AGENTS.md` находит совпадения в буллете «Интеграционные тесты», в
      `activity-integration.md` и в абзаце про full-stack UI-тесты
      раздела Project Structure `AGENTS.md` (там «temp-файл») и в буллете
      `data/preferences/` (там «temp-каталог»);
      плюс `markdownlint` по трём файлам зелёный (в 3.1 `make lint` идёт до
      этой правки): `markdownlint
      .agents/skills/kotlin-ui-testing/SKILL.md
      .agents/skills/kotlin-ui-testing/references/activity-integration.md
      AGENTS.md`.
- [x] 4.2 Валидация change: `openspec validate hermetic-datastore-tests
      --strict`. Проверка: 0 ошибок и 0 предупреждений.

## Workflow follow-up

- Ревью-воркфлоу по change до чистоты, затем архивация
  (`openspec-archive-change`, спеки синхронизируются) — по команде
  владельца, вне этого tasks. При архивации дополнить Purpose спеки
  `ui-test-infrastructure` упоминанием DataStore на temp-файлах
  прогона.
- Доказательство красного прогона задачи 1.4 (XML с фейлом
  `app_when_main_screen_loaded_then_database_file_not_created` по
  prefs-ассерту настроек) не сохранилось: XML в
  `app/build/outputs/androidTest-results/` перезаписан зелёными
  прогонами 2.3/3.2/3.3. При архивации зафиксировать исход красного
  задачи 1.4 в сообщении архивационного коммита; XML в `app/build` —
  не долгоживущее доказательство.
