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
  имеет непустое en-название.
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
  теста 5.2).
- [x] 5.4 Верификация секции: unit+UI тесты зелёные, ручной осмотр
  ru/en; XCUITest «удаление упражнения с записями — ошибка» и
  «архив → восстановление упражнения» (привязка к 5.1).

## 6. ViewModel и экраны: overview-блок и настройки (design D3/D4/D8)

- [x] 6.1 ТЕСТ (TDD): Swift Testing (`@Test` по навыку swift-testing (проектный, .agents/skills),
  design D6) на `StatsVM` — окна периода, агрегаты из
  ядра (паритет add-stats-period-pager: обратный пейджинг, пустое окно);
  `RecordsVM`/`ActivityVM` — базовые состояния; `OverviewSettingsVM` —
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
  после порта).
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
