# Design — ios-convert (фаза 4 KMP-порта)

## D1 — XCFramework: статический SharedKit, одна gradle-задача

`shared/build.gradle.kts`: `configure` над обоими iOS-таргетами —
`binaries.framework { baseName = "SharedKit"; isStatic = true }`;
gradle-цель `assembleXCFramework` (из коробки KMP-плагина) кладёт
`SharedKit.xcframework` (срезы `ios-arm64` + `ios-arm64-simulator`:
iosX64 не подключается — Intel-симуляторы не используются, x86_64-среза
нет) в `shared/build/XCFrameworks/debug|release` — каталог по
конфигурации, имена строчные (NativeBuildType.name; фактические имена
каталогов подтвердить на прогоне задачи 1.2).
Статический — проще всего: линковка на этапе сборки app, нечего
embedded-подписывать, «XCFrameworks»-каталог не попадает в бандл.
`export(...)`: собственные публичные декларации `:shared` (use-case'ы,
порты, модели, фабрика `WorkoutDatabaseFactory`, классы DataStore)
попадают в ObjC-заголовок по умолчанию, но типы зависимостей в
публичном API — только при явном `export(...)` и только для api-
зависимостей (официальная дока KMP, «Build final native binaries»).
Требуют экспорта: kotlinx-datetime (`LocalDate`/`TimeZone` в сигнатурах
статистики — `computeCategoryStats`/`computeCategoryStatsWindows`/
`visibleStatsPeriods`) и kotlinx-io (`Source`/`Sink` в сигнатурах
бэкап-юзкейсов) — обе сейчас `implementation` в `shared/build.gradle.kts`,
без экспорта вызовы StatsVM (6.1/6.3) и бэкапа (6.4) из Swift не
скомпилируются. Coroutines-типы (`Flow`/`CoroutineScope` в сигнатурах
репозитория/фабрики) — проверить наличие в заголовке на прогоне 1.2,
добавить export при необходимости.
Точка вызова gradle для change'а — `./gradlew :shared:assembleXCFramework`
(Debug-вариант для разработки; release-срез — на этап fastlane).
Стаб-исходники экранов менять нельзя: каркас SwiftUI-MyWorkouts
(714a87b) — база; первый smoke — замена `ContentView` на «пинг» ядра
(например, счётчик стандартных упражнений из БД) — единственное
изменение исходников в секции 1.

## D2 — подключение к Xcode и composition root

Таргет: Frameworks-фаза — `SharedKit.xcframework` (линковка без embed,
статика; путь — каталог сборки `:shared`, файл не коммитится,
`.gitignore`: `shared/build/` уже скрыт корневым; Xcode-референс —
folder-reference (kind: folder) на каталог артефакта с относительным
путём — паритет подхода «build сначала gradle, потом xcodebuild», в
Makefile
цель `ios-build` делает оба шага в одном вызове).
Composition root — `AppDependencies.swift` (тип, собираемый в
`SwiftUI_MyWorkoutsApp.init`): `WorkoutDatabaseFactory.create`/
`createInMemory` (второй — только тестам), `AppSettingsDataStore`/
`ReviewCountersDataStore` с scope, `RoomWorkoutDataRepository`,
use-case'ы. Платформенный путь БД/файлов уже реализован в iosMain
(фаза 3: NSDocumentDirectory, `documentDirectoryPath`); scope DataStore
и «один инстанс на файл» — в composition root, паритет Android
(lazy-синглтоны приложения). `PlatformContext` на iOS — маркер (фаза 3),
но фабрика требует его как обязательный аргумент (`create`/
`createInMemory`), а iosMain-actual объявляет `private constructor()` —
инстанс не создать ни в iosMain, ни из Swift. Задача 2.1 правит iosMain:
публичный маркер-инстанс (например, `object IosPlatformContext :
PlatformContext()`); это допустимая правка `:shared` (как правка
`build.gradle.kts` в 1.2), Android-ветка ядра не трогается.

## D3 — ViewModel: @Observable поверх use-case'ов

По решению 14.11: тонкие Swift-VM, зеркалящие поля UiState
Android-VM (`ui/state/`) и вызовы use-case'ов (сплит оговорён: один
Android-VM может разбиваться на несколько тонких iOS-VM по подвью —
`OverviewViewModel` → `StatsVM`/`RecordsVM`/`ActivityVM` по вкладкам
хаба overview, каждый зеркалит свой sub-state `OverviewUiState`);
`@Observable` (iOS 17),
проект-настройка `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` — VM
MainActor по умолчанию; suspend-вызовы ядра — в `Task {}`; Flow-стримы —
`AsyncStream`/`for await` в `Task`, отмена при deinit (`Task.cancel`).
SKIE не подключается (обход Interop вручную: колбэки/стримы ядра
оборачиваются в VM-слое — ограниченный объём, ядровых потоков ~10,
паритет переноса — прецедент Android→SwiftUI-порта JetpackDays
(его iOS-версия — SwiftUI-Days)). Тесты VM — XCTest
unit-target: логика состояния (инициализация, реакции на вызовы) —
TDD для нетривиальных VM; тонкие проходные не тестируются отдельно
(паритет Android: ui-тесты по факту).

## D4 — навигация и экраны: TabView + NavigationStack, паритет Screen

Корень — `TabView` по `BottomTabs` (3 таба: тренировки, упражнения,
ещё; видимость вкладки упражнений — настройка с MoreScreen, паритет
`ExercisesTabToggle` + фильтра `visibleTabs`); пуш-маршруты —
`NavigationStack` с `NavigationDestination`
enum'ом-паритетом `Screen.kt` (13 маршрутов). 16 экранных composable
Android (`ui/screens/`, без корневого `RootScreen`) → SwiftUI-файлы
(по файлу на экран, `#Preview` светлый+тёмный —
конвенция AGENTS.md переносится: одно состояние — одно превью).
Маршрут `overview` — хаб-экран-контейнер (паритет `OverviewScreen`):
переиспользует SwiftUI-вью статистики/рекордов/активности как вложенный
контент — `StatsScreen`/`RecordsScreen`/`ActivityScreen` на Android
маршрутами `Screen` не являются.
Порядок секций задач — по зависимостям навигации: корень+главный →
entry-флоу (создание/детали/настройки) → exercises-флоу →
overview (статистика/рекорды/активность/настройки) → appearance/appdata →
more. Donut-диаграммы и heatmap — Canvas/Swift Charts по месту;
строки — String Catalog, перенос значений из `strings.xml` ru/en
(plurals `entry_duration_hours` и др. — аргументы форматирования
паритетно). Динамические цвета Android (Material You) на iOS
не применимы — ключ DataStore `use_dynamic_colors` игнорируется,
тогл на AppearanceScreen не переносится.

## D5 — телеметрия и review-порт: Firebase iOS SDK

SPM-пакет `firebase-ios-sdk` (внутри — FirebaseCrashlytics,
FirebaseAnalytics), `GoogleService-Info.plist` в bundle — добавление
iOS-приложения в Firebase-проект (bundle id `com.oleg991.SwiftUI-
MyWorkouts`, паритет Android com.myworkouts — отдельное приложение в
том же проекте). plist НЕ коммитится (прецедент SwiftUI-Days
gitignore). Решение зафиксировано 17.11: файл живёт в самом app-репо —
`SwiftUI-MyWorkouts/GoogleService-Info.plist` (gitignore корня), источник —
Firebase-консоль; ios-fastlane-secrets для плиста не используется
(репо — только машинно-общие секреты, ASC-ключ; fastlane-лейн передаёт
`gsp_path` внутрь app-репо — паттерн `SwiftUI-Days/Fastfile`). Файл
уже на месте, задача 3.1 сводится к подключению в Xcode-проект.
Реализации портов: `FirebaseCrashReporter` (recordException/лог) и
`ReviewFlowLauncher` → `SKStoreReviewController.requestReview`
(с счётчиками `ReviewCountersDataStore` — они в ядре) — реализации
общих портов ядра `:shared`. Аналитика — собственные Swift-протокол
`AnalyticsProvider` и enum событий `AnalyticsEvent` в SwiftUI-слое
(зеркало модели `:app`: Kotlin `AnalyticsProvider`/`AnalyticsEvent` в
ядро не входят и из SharedKit невидимы) с реализацией
`FirebaseAnalyticsProvider` (маппинг Swift-событий в события Firebase).
Debug-режим — noop-реализации паритет Android (`BuildConfig.DEBUG`-выбор
по `#if DEBUG`).

## D6 — тесты и отложенные проверки фазы 3

Unit-target (`SwiftUI-MyWorkoutsTests`, host = app): XCTest на
репозитории/VM с `createInMemory` — реальный Room KMP на симуляторе.
TDD-проверка отложенного D6 фазы 3 — два XCTest на in-memory БД.
(1) Прямой тест дискриминатора: expect/actual `isConstraintViolation`
снимается с `internal` (public — правило AGENTS.md для вызовов из
тестов; правка видимости, поведение не меняется), сфабрикованный
`SQLiteException("FOREIGN KEY constraint failed")` → true,
не-констрейнт сообщение → false — первый рантайм-прогон самой функции
на iOS. (2) Рантайм: deleteExercise с связанными записями возвращает
`Result.failure` с `LinkedEntriesDeletionException` — сценарий
перехватывается pre-check `countByExerciseId`, message-дискриминатор
здесь не исполняется (тот же путь у Android-аналога
`RoomWorkoutDataRepositoryTest`). Негативный кейс «не-констрейнт
сбой не маппится» через публичный API репозитория без реальной гонки
(safety-net фазы 3) недостижим — покрывается только прямым тестом.
Реальное сообщение FK от Room на iOS без гонки не наблюдается
(остаётся допущением фазы 3): при выявленном несовпадении —
fallback-дискриминатор по оговорке фазы 3 (например, по коду ошибки
SQLite); решение фиксируется при выполнении задачи 2.4. Полный en-словарь ключей упражнений
(iosMain en-словарь, фаза 3 отложила) — TDD-тест: для каждого ключа
шаблона en-название существует и непусто (XCTest по ключам
`StandardExerciseTemplate` — паритет tasks 5.2). XCUITests (UITests-таргет) — smoke-сценарии: запуск, создание
и сохранение записи, удаление упражнения. Скриншоты для App Store —
fastlane lane по паттерну SwiftUI-Days (симулятор, локали ru/en) —
после готовности экранов; в change — lane + 1 прогон smoke.

## D7 — гейты, инфраструктура, регресс Android

Makefile: `ios-build` (gradle assembleXCFramework + xcodebuild),
`ios-test` (xcodebuild test unit+UI, симулятор), `ios-screenshots`
(fastlane). Fastlane — лейны по паттерну SwiftUI-Days (build, tests,
screenshots; secrets — ios-fastlane-secrets). Форматирование Swift-кода —
swiftformat по образцу SwiftUI-Days: `.swiftformat` в корне репо (конфиг
Days + исключение build-артефактов), цель `format-ios` отдельная от
Android-`format` (ktlint + detekt + markdownlint), установка через brew
в `make setup`, гейт — pre-push-хук `swiftformat --lint .` (мягкий: бинаря
нет — предупреждение). AGENTS.md — раздел iOS
(структура, цели, конвенции SwiftUI-части). Гейт change'а: зелёные
`ios-build`/`ios-test`, `make check` (Android не трогается — регресс),
ручной smoke владельцем на симуляторе; validate --strict.
ASC/TestFlight, иконка, release-срез фреймворка — вне change.

## D8 — объём и риск: что не переносим

CMP, Compose Multiplatform — нет (решение 14.11). Widget/Watch/Мac
Catalyst — нет. Миграция данных с Android — не требуется (iOS-данных
нет, решение 14.11). SAF-обёртки Android (бэкап через Storage Access
Framework) → UIDocumentPickerViewController в Swift-слое
(экспорт/импорт через общие use-case'ы бэкапа; пользовательские строки
и сообщения об ошибках бэкапа — локализуются в Swift-слое,
диагностические логи — на русском, паритет Android).
SharedPreferences-эквиваленты отсутствуют —
только DataStore ядра. Именование: Kotlin-классы приходят в Swift с
KMP-маппингом имён (пакеты срезаются), VM/экраны зовут их через
`SharedKit`-модуль — нейминг-таблица в doc-комментарии
`AppDependencies`.
