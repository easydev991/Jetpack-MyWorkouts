# Tasks: hermetic-datastore-tests

## 1. Гвард — TDD красная фаза

- [ ] 1.1 Расширить `InMemoryDatabaseSmokeTest` (design D4): правило
      `resetDataBeforeActivityLaunch` до запуска Activity дополнительно
      удаляет production-каталог `filesDir/datastore` (чистая файловая
      операция, без ветвления по флагу — design D3); после `waitUntil`
      добавить
      `assertFalse` на `File(context.filesDir, "datastore/appearance_prefs.preferences_pb")`;
      KDoc — расширение гварда на DataStore и ссылка на аномалию ART
      API 36 (безусловных ассертов флага/property не вводить).
      Проверка: компиляция androidTest проходит
      (`make test-one CLASS=com.myworkouts.InMemoryDatabaseSmokeTest`
      компилирует source set).
- [ ] 1.2 Зафиксировать красный: тот же точечный прогон на текущем
      прод-коде падает по prefs-ассерту (production-файл создан) при
      зелёном ассерте БД. Проверка: свежий XML прогона содержит фейл
      `app_when_main_screen_loaded_then_database_file_not_created`
      с сообщением про файл настроек.

## 2. Реализация temp-пути DataStore

- [ ] 2.1 Раннер `MyWorkoutsTestRunner`: до `super.callApplicationOnCreate`
      ставить `System.setProperty("myworkouts.inMemoryDatastore", "true")`
      (design D1); KDoc — transport флага в `:shared`, перекрёстная
      ссылка на androidMain-actual. Проверка: сборка
      `assembleGithubDebugAndroidTest` зелёная (правка в androidTest
      source set — app-сборка его не компилирует); литерал совпадает с
      actual (2.2).
- [ ] 2.2 androidMain-actual `preferencesDataStorePath`
      (`DataStorePath.android.kt`, design D1/D2): при наличии значения
      property возвращать temp-каталог
      `cacheDir/datastore-test-<UUID>`, вычисленный один раз на процесс
      (lazy-делегат файла); иначе — production-путь как раньше. KDoc:
      семантика тестового флага, уникальность на процесс, причина
      литерала без public-константы. expect-KDoc (commonMain) и iosMain
      KDoc — только текст: temp-ветка android-тестовая, iOS-путь не
      меняется. Проверка: `make lint` (ktlint/detekt) зелёные на
      изменённых файлах.
- [ ] 2.3 Зафиксировать зелёный гвард: точечный прогон
      `make test-one CLASS=com.myworkouts.InMemoryDatabaseSmokeTest`
      зелёный — оба ассерта (БД и prefs-файл) проходят. Проверка:
      свежий XML прогона без фейлов.

## 3. Полные прогоны и гейты

- [ ] 3.1 Полный androidTest flavor github на temp-DataStore:
      `make android-test FLAVOR=github` (фон; после завершения — отчёт
      test_report.py, все классы зелёные). Проверка: XML-отчёт 0 фейлов.
- [ ] 3.2 Полный androidTest flavor rustore (раннер общий, настройка не
      нужна — требование спеки ui-test-infrastructure «Переключение
      кастомным раннером на оба flavor»): `make android-test
      FLAVOR=rustore`
      (фон, отдельной командой после 3.1 — один flavor за прогон).
      Проверка: XML-отчёт 0 фейлов.
- [ ] 3.3 Гейты сборки: `make format && make lint && make test`.
      Проверка: все три цели зелёные.

## 4. Документация и валидация change

- [ ] 4.1 Актуализировать навык `kotlin-ui-testing` (SKILL.md буллет
      «Интеграционные тесты» и `references/activity-integration.md`):
      герметичность прогона — БД in-memory + DataStore на temp-файлах
      (grep по «DataStore»/«preferences» — упоминать только там, где
      описан прогон полного стека). Проверка: grep не находит
      формулировок «настройки переживают прогон»/production-prefs в
      описании полного стека.
- [ ] 4.2 Валидация change: `openspec validate hermetic-datastore-tests
      --strict`. Проверка: 0 ошибок и 0 предупреждений; замер длин
      требований ≤ 450 символов.

## Workflow follow-up

- Ревью-воркфлоу по change до чистоты, затем архивация
  (`openspec-archive-change`, спеки синхронизируются) — по команде
  владельца, вне этого tasks.
