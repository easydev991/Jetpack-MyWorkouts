# Tasks

## 1. XCFramework: сборка ядра и подключение к Xcode (design D1/D2)

- [x] 1.1 ТЕСТ (TDD): XCTest в `SwiftUI-MyWorkoutsTests` —
  `SharedKit`-пинг: вызов публичного API ядра из Swift
  (например, `WorkoutDatabaseFactory.createInMemory` + счётчик
  стандартных упражнений = 13); до подключения фреймворка сборка
  тест-таргета падает («No such module SharedKit»), после — тест
  зелёный. Файл теста каркаса
  (`SwiftUI_MyWorkoutsTests.swift`) заменяется на этот тест.
- [x] 1.2 Реализация: `shared/build.gradle.kts` — configure
  iOS-таргетов (`binaries.framework { baseName = "SharedKit";
  isStatic = true }`); export зависимостей, чьи типы стоят в публичном
  API `:shared` (design D1): `export(libs.kotlinx.datetime)` и
  `export(libs.kotlinx.io.core)` с переводом обеих из implementation
  в api — иначе `LocalDate`/`TimeZone` статистики и `Source`/`Sink`
  бэкапа не попадут в ObjC-заголовок и вызовы из Swift (6.1/6.4) не
  скомпилируются. Запуск `./gradlew :shared:assembleXCFramework`
  (Debug) → артефакт в `shared/build/XCFrameworks/debug`. Верификация:
  задача зелёная, xcframework содержит срезы simulator+device; в
  сгенерированном `SharedKit.h` есть `LocalDate` и `Source` (rg).
- [x] 1.3 Xcode: линковка `SharedKit.xcframework` в таргет
  SwiftUI-MyWorkouts (Frameworks-фаза, без embed — статика), референс
  на каталог артефакта; `ContentView` → smoke-вью (пинг ядра из D1).
  Верификация: `xcodebuild`-сборка app + unit-тест 1.1 зелёный на
  симуляторе (iPhone и iPad-симулятор).
- [x] 1.4 Верификация секции: `make check` Android не сломан
  (build.gradle.kts :shared — правка допустимая; `check` включает
  build+test); iOS-сборка на iPhone- и iPad-симуляторах (проверка 1.3)
  — зелёные.

## 2. Composition root iOS + БД/DataStore на симуляторе (design D2/D6)

- [x] 2.1 Реализация (допустимая правка `:shared`, design D2): iosMain
  `PlatformContext` — снять `private` у конструктора и добавить
  публичный маркер-инстанс (`object IosPlatformContext :
  PlatformContext()`); Android-ветка ядра не меняется. Верификация:
  `:shared` собирается на оба iOS-таргета, `make check` зелёный.
- [x] 2.2 ТЕСТ (TDD): XCTest — in-memory БД через
  `WorkoutDatabaseFactory.createInMemory` (инстанс маркера — 2.1)
  на симуляторе: prepopulate
  13 упражнений/5 категорий, CRUD-смоук через
  `RoomWorkoutDataRepository` (создание записи, чтение Flow-первого
  значения).
- [x] 2.3 Реализация: `AppDependencies.swift` — сборка зависимостей
  (фабрика БД по пути документа через iosMain-фабрику с маркером
  `IosPlatformContext`, scope DataStore,
  репозиторий, use-case'ы; нейминг-таблица KMP-классов в
  doc-комментарии Swift — design D8), подключение в
  `SwiftUI_MyWorkoutsApp`;
  БД создаётся в NSDocumentDirectory (путь iosMain фазы 3). Верификация:
  запуск app на симуляторе — файлы `workout_database` (без расширения,
  `WorkoutDatabase.DATABASE_NAME`) и `*.preferences_pb`
  в директории документа, prepopulate при первом старте.
- [x] 2.4 ТЕСТ (TDD, отложенная верификация D6 фазы 3): два XCTest —
  (1) прямой тест `isConstraintViolation` со сфабрикованными
  сообщениями: `SQLiteException("FOREIGN KEY constraint failed")` →
  true, не-констрейнт сообщение → false (expect/actual-тройка снята с
  `internal` — правка видимости, поведение не меняется; допустимая
  правка ядра, прецедент 2.1; без реальной гонки дискриминатор через
  публичный API репозитория недостижим — pre-check `countByExerciseId`
  перехватывает FK-сценарий); (2) рантайм на симуляторе:
  `deleteExercise` с связанными записями возвращает `Result.failure`
  с `LinkedEntriesDeletionException` (pre-check-путь, паритет
  Android-теста `RoomWorkoutDataRepositoryTest`). Исход прогонов
  зафиксирован в design D6: дискриминатор зелёный на сфабрикованных
  сообщениях, расхождения не выявлено — fallback не потребовался.
- [x] 2.5 Верификация секции: unit-цель зелёная целиком
  (`xcodebuild test -only-testing:SwiftUI-MyWorkoutsTests`), запуск app
  без краша (smoke вручную/скриншот).

## 3. Порты телеметрии и review + Firebase iOS (design D5)

- [x] 3.1 Firebase-консоль: добавить iOS-приложение
  (bundle id `com.oleg991.SwiftUI-MyWorkouts`) → GoogleService-Info.plist
  (владелец/агент через Firebase-консоль; plist НЕ коммитится —
  `.gitignore` (прецедент SwiftUI-Days); источник — Firebase-консоль,
  ios-fastlane-secrets для плиста не используется — design D5).
  Консольная часть выполнена владельцем 17.11
  (приложение зарегистрировано, plist скачан и лежит в
  `SwiftUI-MyWorkouts/GoogleService-Info.plist`, игнор прописан в
  `.gitignore`); подключение в Xcode-проект выполнено — plist включён
  в ресурсы таргета (target-membership в `project.xcproj`).
  Обновлено 19.11 (design D5): путь —
  `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/GoogleService-Info.plist`
  (в папке исходников приложения).
  Верификация: файл в bundle при Debug-сборке.
- [x] 3.2 ТЕСТ (TDD): XCTest на моках Swift-протоколов: событие
  Swift-`AnalyticsEvent` маппится в ожидаемые параметры вызова
  мока-Firebase; `CrashReporter` делегирует в Crashlytics-мок;
  `ReviewFlowLauncher` возвращает исход мока-SDK.
- [x] 3.3 Реализация: SPM `firebase-ios-sdk` (Crashlytics+Analytics);
  Swift-реализации портов ядра `CrashReporter`/`ReviewFlowLauncher`
  (флаг `ReviewRequestService` + `\.requestReview`), собственные Swift-протокол
  `AnalyticsProvider` и enum `AnalyticsEvent` в SwiftUI-слое +
  `FirebaseAnalyticsProvider` (маппинг Swift-событий, design D5),
  noop-вариант для
  `#if DEBUG`, выбор в `AppDependencies`; счётчики `ReviewCountersDataStore`
  подключены к review-триггерам (паритет Android-логики вех).
  Верификация: launch app — Firebase инициализируется без краша
  (лог симулятора).
- [x] 3.4 Верификация секции: unit-цель зелёная (прямые прогоны
  `xcodebuild test -only-testing:SwiftUI-MyWorkoutsTests` — команда
  из 2.5; make-цель `ios-test` создаётся задачей 7.1); запуск с
  отключённой сетью не крашит (offline-first паритет).

## 4. ViewModel и экраны: корень и entry-флоу (design D3/D4)

- [x] 4.1 ТЕСТ (TDD): XCTest на VM главного экрана — UiState-поля
  (список по дням, пустое состояние, счётчики) на in-memory репозитории;
  VM создания записи — валидация и сохранение через use-case.
- [x] 4.2 Реализация: `RootView` (TabView 3 таба) + `MainScreen`
  (список записей по дням, секции-даты паритет
  `SectionDateFormatter`, FAB-переход), `EntryCreateScreen` (форма,
  пикеры, длительность — паритет полей Android), `EntryDetailScreen`,
  `EntrySettingsScreen`; строковые ресурсы — String Catalog
  (ru+en), перенесены из `strings.xml` этих экранов; `#Preview`
  светлый+тёмный на ключевые состояния (конвенция AGENTS.md).
  Верификация: unit-тесты 4.1, запуск — навигация таб↔экран паритет
  маршрутам `Screen`.
- [x] 4.3 Верификация секции: unit+UI smoke прямым `xcodebuild test`
  (unit `SwiftUI-MyWorkoutsTests` + UI `SwiftUI-MyWorkoutsUITests`;
  make-цель `ios-test` создаётся задачей 7.1): запуск, переход на
  создание, сохранение записи — XCUITest, ручной осмотр обоих локалей
  ru/en на симуляторе.

## 5. ViewModel и экраны: exercises-флоу (design D3/D4/D6)

- [x] 5.1 ТЕСТ (TDD): Swift Testing (`@Test` по навыку swift-testing (проектный, .agents/skills),
  design D6) на `ExercisesVM` — категории/упражнения,
  архивация, удаление с защитой FK (снекбар-состояние ошибки через
  `LinkedEntriesDeletionException`); `ArchivedExercisesVM` —
  восстановление/удаление архивных; VM создания упражнения/категории
  (валидация, генерация цвета категории — `CategoryColorGenerator`
  в `:app`; решение зафиксировано: для iOS портируется в Swift, т.к.
  генератор использует `android.graphics.Color`). VM-файлы —
  `ViewModels/`.
- [x] 5.2 ТЕСТ (TDD, отложенная верификация фазы 3): Swift Testing
  (`@Test` по навыку swift-testing (проектный, .agents/skills), design D6) — en-словарь
  iosMain полон: каждый ключ шаблона `standardExercisesTemplate`
  имеет непустое en-название. Обновлено секцией 11 (design D6):
  резолв локале-зависим — словари ru/en, тест проверяет непустое
  название по локали (док-комментарии теста — 11.2).
- [x] 5.3 Реализация: `ExercisesScreen` (табы упражнения/категории,
  контекстные меню, снекбар-ошибки, кнопка архива в TopAppBar при
  непустом архиве), `ArchivedExercisesScreen` (восстановление/удаление
  архивных упражнений — паритет `Screen.ArchivedExercises`),
  `CategoryCreateScreen`,
  `ExerciseCreateScreen` (выбор иконки — номера из `ExerciseIcons`
  паритет, иконки рисуются векторно в Swift по номеру); файлы —
  `Screens/Exercises/`, экранные ряды рядом с экраном (design D4);
  en-словарь
  ключей упражнений подключён к UI (первая рантайм-проверка, после
  теста 5.2). Обновлено секцией 11 (design D6): резолв локале-зависим —
  словари ru/en, выбор по локали устройства (non-ru получают en).
- [x] 5.4 Верификация секции: unit+UI тесты зелёные, ручной осмотр
  ru/en; XCUITest «удаление упражнения с записями — ошибка» и
  «архив → восстановление упражнения» (привязка к 5.1).

## 6. ViewModel и экраны: overview-блок и настройки (design D3/D4/D8)

- [x] 6.1 ТЕСТ (TDD): Swift Testing (`@Test` по навыку swift-testing (проектный, .agents/skills),
  design D6) на `StatsViewModel` — окна периода, агрегаты из
  ядра (паритет add-stats-period-pager: обратный пейджинг, пустое окно);
  `RecordsViewModel`/`ActivityViewModel` — базовые состояния;
  `OverviewSettingsViewModel` —
  guard выключения последней включённой вкладки (паритет
  Android-теста `OverviewSettingsViewModelTest`).
- [x] 6.2 ТЕСТ (TDD): Swift Testing (`@Test` по навыку swift-testing (проектный, .agents/skills),
  design D6) на `AppDataVM` — исходы
  экспорта/импорта/удаления (`AppDataResult`), busy-состояние,
  маппинг `BackupException(INVALID_FILE)` в ошибку импорта (паритет
  Android-теста `AppDataViewModelTest`); VM оркестрирует use-case'ы
  бэкапа — оговорка D3 «тонкие проходные не тестируются» на неё не
  распространяется.
- [x] 6.3 Реализация: `StatsScreen` (донат — Canvas/Swift Charts,
  heatmap, пейджер окон), `RecordsScreen`, `ActivityScreen` (календарь
  активности), `OverviewScreen` (хаб-маршрут `overview` — экран-контейнер,
  переиспользующий три вью выше как вложенный контент, паритет
  `OverviewScreen`; на Android Stats/Records/Activity маршрутами
  `Screen` не являются, design D4), `OverviewSettingsScreen`;
  файлы — `Screens/Overview/`; строковые ресурсы ru/en.
  Верификация: unit-тесты 6.1, осмотр светлой/тёмной темы.
- [x] 6.4 Реализация: `AppearanceScreen` (тема — iOS-настройки
  темы паритет Android: системная/светлая/тёмная; динамические цвета
  не переносятся — Material You не применим на iOS, ключ DataStore
  `use_dynamic_colors` игнорируется, design D4), `AppDataScreen`
  (бэкап: экспорт/импорт через `UIDocumentPickerViewController`
  поверх общих use-case'ов, `BackupException(INVALID_FILE)` —
  алерт), `MoreScreen` (версия, ссылки, тогл видимости вкладки
  упражнений — паритет `ExercisesTabToggle`, фильтр `visibleTabs`
  в корне TabView); файлы — `Screens/More/` и `Screens/Overview/`
  (Appearance/AppData). Верификация: unit-тесты 6.2 (AppearanceVM/
  MoreVM — тонкие проходные, design D3 — без отдельных unit-тестов),
  XCUITest экспорт→импорт round-trip на симуляторе.
- [x] 6.5 Верификация секции: полный unit+UI suite зелёный; ручной
  осмотр ru/en, iPad-симулятор (layout не разваливается).

## 7. Инфраструктура: make/fastlane/доки (design D7)

- [x] 7.1 Makefile: `ios-build`, `ios-test`, `ios-screenshots`
  (по паттерну SwiftUI-Days; secrets — ios-fastlane-secrets);
  fastlane-лейны: `screenshots` (build/test — make вызывает gradle и
  xcodebuild напрямую, паритет SwiftUI-Days — design D7;
  устройства — паритет SwiftUI-Days: iPhone 15 Pro Max +
  iPad Pro 12.9" 6th gen, семьи 6.7"/13" под ASC), `upload_screenshots`
  (deliver — только скриншоты), `get_next_build_number`,
  `build_and_upload` (TestFlight через fastlane_common.rb; проект
  вложен — chdir в папку приложения); Appfile — `app_identifier` +
  `itc_team_id` (правка 19.11 — полная доставка-конфигурация).
  Верификация: цели исполняются
  с чистого клона-подобного состояния (gradle+plist на месте).
- [x] 7.2 swiftformat (форматтер Swift-кода): `.swiftformat` в корне
  репо — конфиг SwiftUI-Days (`--ifdef no-indent`, `--header strip`,
  `--trailingCommas never`, `--disable swiftTestingTestCaseNames`) без
  его `--exclude` (SnapshotHelper у нас нет) + исключение build-артефактов
  (`build/`, `DerivedData/`) — иначе форматтер ходит по output xcodebuild;
  `.swift-version` → `6.3.0`. Makefile: цель `format-ios` (`swiftformat .`)
  — отдельная от `format` (Android: ktlint + detekt + markdownlint); при
  отсутствии бинаря — установка через brew (как в SwiftUI-Days `make format`),
  при отсутствии brew — понятная ошибка; в `make setup` — `_check_swiftformat`
  (`brew install swiftformat`). Верификация: `make format-ios` на каркасе
  `SwiftUI-MyWorkouts/` — прогон без ошибок, diff только форматирование.
- [x] 7.3 Гейт форматирования: `.githooks/pre-push` → `swiftformat --lint .`
  — мягкий вариант SwiftUI-Days: бинаря нет — предупреждение, есть
  неформатированный код — push блокируется с подсказкой `make format-ios`;
  `make setup_git_hooks` — `chmod +x` для pre-push (хуки ставятся через
  `core.hooksPath = .githooks`, копирования нет). Верификация: push с
  неформатированным Swift-файлом отклоняется, после `make format-ios` —
  проходит.
- [x] 7.4 Доки: AGENTS.md — раздел iOS (структура SwiftUI-MyWorkouts
  — папки Screens/ViewModels/Services/Utilities, цели, конвенции
  design D4 — стандартные компоненты, системный back, swiftui-specialist;
  тесты — swift-testing (проектный, .agents/skills) (Swift Testing для unit, XCTest для UI);
  порт-карта экранов↔VM) + правило «перед коммитом
  Swift-части — `make format-ios`»; план
  `.zcode/plans/kmp-ios-port.md` — статус фазы 4. Верификация: rg-контроль
  ссылок на цели.
- [x] 7.5 ТЕСТ/гейт: XCUITest-смоук на iPad-симуляторе iPad Pro
  11-inch (M5) из design D7 (запуск+табы);
  screenshots-lane прогон — 1 валидный набор ru/en (только валидация
  автоматизации: набор НЕ коммитится в репо и в metadata не идёт —
  чистовые скриншоты App Store отложены до дизайн-ревью и правок UI
  после порта). Обновлено секцией 10 (19.11, design D6): валидационный
  набор закоммичен — `fastlane/screenshots/{ru,en-US}/`, 24 PNG;
  в metadata не идёт.
- [x] 7.6 Верификация секции: `make ios-test` зелёный с нуля;
  `make check` Android — регресс не сломан; `make format-ios` — чисто.

## 8. Финальный гейт change'а (design D7/D8)

- [x] 8.1 Полный гейт: `make check` + полный `make android-test`
  (Android-регресс), `make ios-test` (unit+UI; симуляторы iPhone 11
  и iPad Pro 11-inch (M5) из design D7, destination явно),
  ручной чек-лист владельца на iPhone-симуляторе из D7 (создание
  записи, удаление с FK-ошибкой, бэкап round-trip, тема, оба языка).
- [x] 8.2 Ревью change'а (повторные круги ревью до нуля замечаний),
  ponytail-ревью сквоша,
  validate --strict; сквош коммитов задачи с наследованием дат.

## 9. Быстрое действие лаунчера «Добавить тренировку» (паритет Android
add-workout-шортката; эталон SwiftUI-Days)

- [x] 9.1 ТЕСТ (TDD): Swift Testing (`@Test` по навыку swift-testing
  (проектный, .agents/skills)) — портирование тестов эталона:
  `QuickActionTypeTests` (известный тип shortcut-а маппится в действие;
  закреплённый идентификатор; статический item в Info.plist использует
  тот же идентификатор — Bundle.main, юнит-таргет hosted) и
  `QuickActionServiceTests` (consume ровно один раз на запрос; ре-arm;
  монотонный счётчик; распознанный/неизвестный/отсутствующий shortcut).
  До реализации — красные (типов нет), после 9.2 — зелёные.
- [x] 9.2 Реализация: `Services/QuickActionType.swift` +
  `Services/QuickActionService.swift` (@Observable, счётчик запросов +
  consume — структура эталона; без синглтона — владелец сервиса
  `AppDelegate`, в SwiftUI доставляется environment-инъекцией);
  `AppDelegate` + `AppDelegateSceneDelegate` (cold launch —
  `configurationForConnecting` с `options.shortcutItem`, warm —
  `performActionFor` через сцену; чистка динамических shortcut-ов
  предыдущих версий); статический item в
  `SupportingFiles/Info.plist` (иконка plus, тип
  `com.oleg991.SwiftUI-MyWorkouts.addWorkout`); локализация титула
  в `InfoPlist.xcstrings` («Add workout» / ru «Добавить тренировку» —
  паритет `add_workout`); инъекция сервиса в корне окна
  `SwiftUI_MyWorkoutsApp`; `RootView` — потребление запроса (onAppear +
  onChange счётчика): guard-резолвер «форма уже в пути выбранной
  вкладки» (паритет `ShortcutLaunchResolver` — не только наверху:
  форма/настройки записи над ней), лог `.UserAction(.OPEN_ENTRY_CREATE)`
  тем же событием, что FAB, push `entryCreateRoute()` в путь текущей
  вкладки (паритет Android: форма поверх стека, вкладка не
  переключается).
- [x] 9.3 Верификация секции: юнит-цель зелёная (точечный прогон
  QuickAction-сюит + полный юнит-таргет), `make format-ios` чисто,
  app собирается; cold/warm доставка — ручной чек владельца на
  симуляторе (долгое нажатие на иконку; автотестом недостижимо).
  Итог 20.11: первый cold-чек выявил потерю тёплых запросов (каст
  `UIApplication.shared.delegate as? AppDelegate` возвращал nil —
  динамический подкласс адаптора рапортует тип `UIApplicationDelegate`);
  фикс — доставка из сцены через `Notification.quickActionPerformed`
  с пересылкой в сервис из AppDelegate; повторный owner-чек 20.11 —
  cold, warm и warm-над-деталью открывают форму (файл-лог
  `Documents/quickaction.log`).

## 10. Маркетплейс-скриншоты iOS: SnapshotHelper, фикстура Android
README (design D7; эталон SwiftUI-Days)

- [x] 10.1 Сидер demo-данных (DEBUG, app-side): порт фикстуры Android
  `ScreenshotsTest.baseEntries` (9 записей за 3 дня; имена упражнений —
  en-каталог iOS, константа, каталог одноязычный design D4 — на момент
  секции; позже имена локализованы секцией 11, сидер резолвит их из
  ядра по локали прогона) в
  `Services/ScreenshotDataSeeder.swift` по launch-аргументу
  `-screenshotSeed`: `deleteAllData` (уже в `-uiTest`) →
  `importData(categories: [], exercises: [], entries: …)` поверх
  стандартного каталога, даты — начало дня N дней назад, `createdAt` —
  формула Android (`daysAgoMillis(1) + index·60s`). Гейт — UiTestConfigurator.
- [x] 10.2 SnapshotHelper: копия `SnapshotHelper.swift` из эталона в
  `SwiftUI-MyWorkoutsUITests/`; UI-тест `ScreenshotsTests` (XCTest,
  паттерн эталона: без skip-гварда — гоняется и в `make ios-test`,
  snapshot() вне capture PNG не сохраняет; язык — Snapshot.currentLocale): последовательный
  флоу паритета Android — список (сид) → FAB → заполненная форма
  (Push-ups, 12 повторов, 5 кг, комментарий по локали) → сохранение
  («Сегодня») → Обзор: Статистика/Неделя → Рекорды/За подход →
  Активность; имена снимков = имена Android
  (1-workouts-list … 6-activity-screen).
- [x] 10.3 Лейн `screenshots` → `capture_screenshots` (Snapfile уже
  канонический: iPhone 15 Pro Max + iPad Pro 12.9" 6th gen, ru/en-US);
  `only_testing` на ScreenshotsTests (4 смоук-теста в capture не бегут);
  сборка xcframework до capture остаётся; simctl-оркестрация удаляется.
- [x] 10.4 Набор в гит + README: `.gitignore` — разрешить
  `fastlane/screenshots/**/*.png` (паритет Android); README
  SwiftUI-MyWorkouts — таблицы по устройствам (оформление эталона
  SwiftUI-Days, локаль ru, 6 колонок с Android-заголовками) вместо
  текста «в репозитории не хранится».
- [x] 10.5 Верификация секции: `make ios-screenshots` — полный набор
  6×2×2 PNG, выборочный визуальный контроль кадров (список/форма/
  статистика); `make ios-test` — UI-сьют зелёный (скриншот-тест без
  skip-гварда — гоняется и в ios-test, snapshot() вне capture PNG
  не сохраняет, см. 10.2); коммит набора.

## 11. Локализация имён стандартных упражнений на iOS (паритет Android)

- [x] 11.1 iosMain-резолв `StandardExercises` — словари ru/en, выбор по
  локали приложения (`NSLocale.preferredLanguages`, отражает пер-апп
  AppleLanguages); паритет Android: каталог сеется названием локали при
  первом создании БД (существующие инсталляции имена не меняют —
  prepopulate-once).
- [x] 11.2 Swift-потребители: сидер скриншотов — имена по локали прогона
  (паритет `R.string` фикстуры Android), якоря `ScreenshotsTests`
  локале-зависимы («Приседания»/«Squats», «Отжимания»/«Push-ups» —
  точное совпадение, не путается с «на брусьях»/«на коленях»);
  док-комментарии словарного теста — «название по локали».
- [x] 11.3 Верификация секции: сборка + словарный юнит-тест зелёные,
  полный `make ios-test` зелёный, перегенерация набора скриншотов —
  ru-кадры с русскими именами, en-кадры без изменений; коммит набора.

## 12. Фасад интероп-дискриминации исходов suspend-Result (Should 6, design D9)

- [x] 12.1 Фасад `CoreOutcome` —
  `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Utilities/CoreOutcome.swift`:
  пара «значение | ошибка» → `isFailure`, `exceptionDescription`,
  `throwable`, `isException(named:)` по правилу D9 (три канала — одно
  правило). Юнит-тесты `CoreOutcomeTests` (Swift Testing): NSError-канал
  (реальный вызов ядра — прецедент `ConstraintViolationTests`:
  `deleteExercise` с FK-конфликтом даёт NSError с `kotlinException`),
  бокс-канал (сфабрикованное описание «Failure(...)» — прецедент
  `DatabaseInteropSmokeTests`), негативные кейсы (Success-бокс,
  не-`BackupException`, пустой outcome).
- [x] 12.2 Перенос четырёх VM на фасад: `AppDataViewModel` (эталон),
  `ExercisesViewModel` (удалить копии `outcomeDescription`/`asThrowable`/
  `lastActiveException`; маппинг причин `deleteExerciseError`/
  `deleteCategoryError` остаётся в VM), `EntryCreateViewModel` и
  `ExerciseCreateViewModel` (`isFailureBox` → фасад). NSLog в
  `ExercisesViewModel` печатает описание исхода из фасада.
- [x] 12.3 Верификация секции: точечные прогоны юнит-тестов затронутых VM
  (`AppDataViewModelTests`, `ExercisesViewModelTests`,
  `EntryCreateViewModelTests`, `EntryCreateEditModeViewModelTests`,
  `ExerciseCreateViewModelTests`), полный `make ios-test` зелёный,
  `make format-ios`; validate --strict.

## 13. Стандартные пикеры и мгновенные состояния (замечания владельца 21.11, design D10)

- [x] 13.1 Пикеры формы записи и упражнения (design D10.1): все три поля
  (упражнение/длительность — EntryCreateScreen, категория —
  ExerciseCreateScreen) через переиспользуемый компонент
  `Utilities/NavigationFieldPicker.swift` — `Picker(.navigationLink)`
  (системный экран со списком опций), иконки пунктов — `Label`, обёртка —
  рамка поля в `Form`, значения длительности 5..3600 шаг 5, заглушка
  «Не выбрано» (`field_not_selected`) — условная nil-строка, исчезающая
  со списка после выбора. Binding (custom get/set) → существующие
  VM-колбэки, валидация/аналитика не меняются. Вёрстка — без TDD
  (конвенция); существующие VM-тесты зелёные.
- [x] 13.2 Мгновенные состояния — ЗАКРЫТ БЕЗ РЕАЛИЗАЦИИ 25.11: причина
  задержек тогглов «Настроить экран» и сегмента вкладок «Обзора» была
  в трэше главного цикла (п. 13.5) — после фикса LazyRouteVM
  round-trip «запись в DataStore → эмиссия → перерисовка» укладывается в
  одну эмиссию и переключения мгновенны (проверено владельцем в
  симуляторе 25.11). Optimistic-стейт не нужен. Guard «последнюю вкладку
  не выключить» уже реализован в `OverviewSettingsViewModel` (чтение
  счётчика включённых из хранилища) и покрыт юнит-тестами
  (`OverviewSettingsViewModelTests`, секция Guard) — TDD-часть задачи
  была выполнена раньше. `firstFlowValue`-хоп остаётся (вторичный
  подозреваемый аудита) — без видимой задержки, не трогается.
- [x] 13.3 Пейджер периодов (design D10.3) — ПЕРЕОТКРЫТ 25.11, ИСПРАВЛЕН
  25.11: первый фикс (`.animation(nil, value: period)`) не глушит сдвиг —
  TabView(.page) анимирует СВОЁ изменение selection (при смене периода
  `selectStatsPeriod` сбрасывает `windowOffset = 0`, и selection =
  `maxOffset - windowOffset` скачет на другую страницу; модификатор
  `.animation(_, value: period)` покрывает только транзакции смены
  `period`). Симптом владельца 25.11: при смене периода на бОльший
  (День → Неделя → Месяц → Год) контент (круговая диаграмма) «ездит»
  слева направо; на меньший — перескакивает без анимации (асимметрия —
  сторона-эффект роста/сжатия набора страниц). Фикс применён: 
  `.id(state.period)` вместо `.animation(nil, value:)` (пересоздание
  TabView не анимируется ни в одну сторону; свайп между окнами не
  затронут — identity стабильна внутри периода; состояние страниц — в
  VM, пересоздание ничего не теряет). Сборка зелёная, формат чистый;
  юнит-прогон 178/178 зелёный (прогон владельца 25.11 — прошёл только
  после рестарта симулятора iPhone 11, см. gotcha сессий), визуальная
  верификация — владельцем.
- [x] 13.4 Комментарий записи (design D10.5): растущее поле
  `TextField(axis: .vertical)` с `lineLimit(1...4)` — параметр
  `growingRange` в `labeledTextField` EntryCreateScreen (паритет
  ExerciseCreateScreen); detail-экран показывает комментарий текстом —
  без изменений.
- [x] 13.5 Расследование и фикс критичного фриза (design D10.4): корень
  найден — самоподдерживающийся цикл «рендер → одноразовые VM → эмиссии →
  refresh» (`State(initialValue:)` в RouteContainers вычислял конструкторы
  VM с побочными эффектами на каждый проход `destination(for:)`) ×
  `TimeZone.currentSystemDefault()` с перечитыванием TZif-файла на каждый
  вызов в циклах. Фикс: `LazyRouteVM` в 10 контейнерах + вынос зоны из
  циклов; воспроизведено (44 MB → 4.9 GB) и проверено после фикса (плато
  51–53 MB) реплеем сценария на симуляторе; TDD не применим (SwiftUI-
  жизненный цикл), логика VM не менялась.
- [x] 13.6 Верификация секции: точечные прогоны затронутых VM-тестов,
  полный `make ios-test` зелёный, `make format-ios`; validate --strict;
  скриншоты новых пикеров владельцу; коммит секции.
  (29.11: единственный фейл прогона владельца — флейк
  `confirmDeletePopsAndEmitsNil` (гонка nil-эмиссии за onDeleted),
  фикс + перепрогон suite 5/5; форматирование и validate --strict
  зелёные; пикеры и маркетплейс-скриншоты проверены владельцем.)
- [x] 13.7 Отступы секций главного экрана (замечание владельца 25.11,
  design D10 п.6): лишний вертикальный зазор над разделителем секции
  (после последней строки секции) и одиночные полноразмерные
  линии-разделители между секциями — `List`/`Section` добавляет
  собственный межсекционный спейсинг и граничный сепаратор на
  строке-хедере; в Android-паритете (`LazyColumn`+`stickyHeader`) ничего
  этого нет: весь зазор = паддинги строки 16 + хедера 8. Фикс применён:
  `.listSectionSpacing(0)` на `List` (iOS 17+) +
  `.listRowSeparator(.hidden)` на `SectionHeaderView` в `header:`-клаузе
  (`MainScreen.entryList`; второй потребитель хедера — drill-список
  StatsScreen на `LazyVStack` — не задет, модификаторы на call-site).
  Сборка зелёная, формат чистый; юнит-прогон 178/178 зелёный (прогон
  владельца 25.11), визуальная верификация против Android — владельцем.
- [x] 13.8 SwiftLint-гейт iOS-части (эталонные SwiftUI-* репо): канонический
  конфиг `.swiftlint.yml` скопирован из эталонного репо; Makefile —
  `_check_swiftlint` (установка через brew) в `setup`; pre-push-хук —
  проверка `swiftlint` рядом со `swiftformat --lint` (ошибки блокируют
  пуш, отсутствие бинаря — предупреждение). Локальное дополнение
  конфига: `type_name.allowed_symbols: ["_"]` — имена App/тест-классов
  идут от Xcode-таргетов с подчёркиванием. Проверено локально: 0 ошибок,
  6 некритичных warning'ов (не блокируют), хук зелёный. Синхронизация
  конфига из канона — sync-командой (дорабатывается отдельно вне change'а).
- [x] 13.9 Иконки контекст-меню записи на главном (замечание владельца
  29.11 из TestFlight-сборки, design D10 п.7): кнопки `.contextMenu`
  строки записи были строковыми — без иконок, в Android-паритете у
  каждого пункта `leadingIcon` (Visibility/Edit/Delete). Фикс:
  `Label(_, systemImage:)` — `eye`/`pencil`/`trash` (паритет меню
  каталога упражнений, где `Label(systemImage:)` уже используется).
- [x] 13.10 Дедуп месяцев в шапке хитмапа «Активности» (баг на
  скриншоте 6 capture-прогона 29.11, design D10 п.8): шапка
  дедуплицировалась по epochDays (по дню записи) — несколько
  тренировок одного месяца повторяли название («Ноябрь – Ноябрь –
  Ноябрь – Ноябрь»); в Android-паритете — `YearMonth.distinct()`.
  Фикс: дедуп по году+месяцу; логика вынесена в чистую функцию
  `OverviewFormatting.formatMonthsHeader` + 3 unit-теста Swift Testing
  (паритет androidTest'ов MonthsHeader в ActivityScreenTest.kt) —
  до рефакторинга private-свойство View тестам недоступно.
- [x] 13.11 Скриншот-тест под многострочный комментарий (падение
  capture-прогона после реворка форм 13.4, design D10 п.9): Return в
  растущем поле вставляет перенос и не снимает клавиатуру — assert
  «Клавиатура в кадре формы» падал, попытки `"\n"` из `typeInto`
  добавляли хвостовые переносы в сохранённый комментарий («Новая
  запись не найдена в списке»). Фикс: параметр `dismissAfter` у
  `typeInto` (комментарий — `false`), IME гасится переводом фокуса на
  однострочное поле «Доп. вес» (`.decimalPad`, Return завершает ввод),
  фолбэки — интерактивный dismiss свайпом и прежний цикл.
- [x] 13.12 Группировка file-level чистых функций iOS в enum-namespace
  (антипаттерн «функции в случайных файлах», решение владельца 29.11,
  design D10 п.10): 16 file-level функций сгруппированы в 6 namespace'
  Utilities со static-функциями (стиль `DurationFormatter`) —
  `CategoryColorGenerator` (hue-кольцо и HSV↔ARGB),
  `KotlinDates` (todayLocalDate, windowDate), `OverviewFormatting`
  (formatStatsWindowLabel, formatMonthsHeader),
  `EntryListFormatting` (groupEntriesByDate, sectionDateLabel),
  `CategoryLabels` (categoryLabel), `FlowCollectors` (firstFlowValue),
  `OverviewDemoData` (demoStatsState, demoHeatmap; private-хелперы
  внутри своих экранов не тронуты). Прогон MCP: сборка зелёная, 79/79
  затронутых тестов (8 suite'ов) зелёные.
