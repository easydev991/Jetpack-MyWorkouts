# Design — ios-convert (фаза 4 KMP-порта)

## D1 — XCFramework: динамический SharedKit (embed), одна gradle-задача

`shared/build.gradle.kts`: `configure` над обоими iOS-таргетами —
`binaries.framework { baseName = "SharedKit"; isStatic = false }`;
gradle-цель `assembleXCFramework` (из коробки KMP-плагина) кладёт
`SharedKit.xcframework` (срезы `ios-arm64` + `ios-arm64-simulator`:
iosX64 не подключается — Intel-симуляторы не используются, x86_64-среза
нет) в `shared/build/XCFrameworks/debug|release` — каталог по
конфигурации, имена строчные (NativeBuildType.name; фактически `debug/`
и `release/` — подтверждено прогоном задачи 1.2).
Динамический — замена принятого при каркасе статического (правка 21.11,
после завершения секции 12): статический Kotlin-архив влинковывается в
`SwiftUI-MyWorkouts.debug.dylib` (архитектура «лаунчер + debug.dylib»
Xcode 27), и JIT-бутстрап Xcode Previews падает SIGBUS до старта кода
приложения — любое превью любого экрана, известный баг KT-77872
(youtrack.jetbrains.com/issue/KT-77872). Динамический + embed в бандл
(copy-фаза «Embed Frameworks» с `code-sign-on-copy` в project.xcproj)
— превью рендерятся (проверено RenderPreview 21.11). Цена: фреймворк
embedded-подписывается и кладётся в бандл; проект в JSON-формате —
embed выражается copy-фазой `{"kind": "copy", "bundle-base-path":
"frameworks-directory", ...}` + membership-объектом
`{"build-phase": ".../copy/Embed Frameworks", "code-sign-on-copy": true}`.
`export(...)`: собственные публичные декларации `:shared` (use-case'ы,
порты, модели, фабрика `WorkoutDatabaseFactory`, классы DataStore)
попадают в ObjC-заголовок по умолчанию, но типы зависимостей в
публичном API — только при явном `export(...)` и только для api-
зависимостей (официальная дока KMP, «Build final native binaries»).
Требуют экспорта: kotlinx-datetime (`LocalDate`/`TimeZone` в сигнатурах
статистики — `computeCategoryStats`/`computeCategoryStatsWindows`/
`visibleStatsPeriods`) и kotlinx-io (`Source`/`Sink` в сигнатурах
бэкап-юзкейсов) — обе переведены из `implementation` в `api`
(задача 1.2, `shared/build.gradle.kts:54,55`); без экспорта вызовы
StatsViewModel (6.1/6.3) и бэкапа (6.4) из Swift не скомпилируются. Coroutines-типы (`Flow`/`CoroutineScope` в сигнатурах
репозитория/фабрики) экспортированы: `export(libs.kotlinx.coroutines.core)`
(`shared/build.gradle.kts:59`) — типы присутствуют в сгенерированном
`SharedKit.h` (проверено rg по заголовку). Кроме того,
`export(libs.androidx.sqlite)` (`shared/build.gradle.kts:63`) —
`SQLiteException` (базовый класс операционных исключений репозитория)
нужен тестам дискриминации констрейнтов из Swift (задача 2.4, design D6).
Точка вызова gradle для change'а — `./gradlew :shared:assembleXCFramework`
(Debug-вариант для разработки; release-срез — на этап fastlane).
Стаб-исходники экранов менять нельзя: каркас SwiftUI-MyWorkouts
(сквош-коммит порта 381ba22) — база; первый smoke — замена `ContentView` на «пинг» ядра
(например, счётчик стандартных упражнений из БД) — единственное
изменение исходников в секции 1.

## D2 — подключение к Xcode и composition root

Таргет: Frameworks-фаза — `SharedKit.xcframework` (линковка без embed,
статика; путь — каталог сборки `:shared`, файл не коммитится,
`.gitignore`: `shared/build/` уже скрыт корневым; Xcode-референс —
folder-reference (kind: folder) на каталог артефакта с относительным
путём — паритет подхода «build сначала gradle, потом xcodebuild», в
Makefile
цель `ios-build` (создаётся задачей 7.1) делает оба шага в одном
вызове).
Composition root — `AppDependencies.swift` (тип, собираемый в
`SwiftUI_MyWorkoutsApp.init`): `WorkoutDatabaseFactory.create`/
`createInMemory` (второй — только тестам), `AppSettingsDataStore`/
`ReviewCountersDataStore` с scope, `RoomWorkoutDataRepository`,
use-case'ы. Платформенный путь БД/файлов уже реализован в iosMain
(фаза 3: NSDocumentDirectory, `documentDirectoryPath`); scope DataStore
и «один инстанс на файл» — в composition root, паритет Android
(lazy-синглтоны приложения). `PlatformContext` на iOS — маркер (фаза 3),
но фабрика требует его как обязательный аргумент (`create`/
`createInMemory`), а до задачи 2.1 iosMain-actual объявлял
`private constructor()` — инстанс было не создать ни в iosMain, ни из
Swift; задача 2.1 сняла `private` и добавила публичный маркер-инстанс
(`object IosPlatformContext : PlatformContext()`); это допустимая правка
`:shared` (как правка `build.gradle.kts` в 1.2), Android-ветка ядра
не трогается.

## D3 — ViewModel: @Observable поверх use-case'ов

По решению 14.11: тонкие Swift-VM, зеркалящие поля UiState
Android-VM (`ui/state/`) и вызовы use-case'ов (сплит оговорён: один
Android-VM может разбиваться на несколько тонких iOS-VM по подвью —
`OverviewViewModel` → `StatsViewModel`/`RecordsViewModel`/`ActivityViewModel` по вкладкам
хаба overview, каждый зеркалит свой sub-state `OverviewUiState`);
`@Observable` (iOS 17); настройка app-таргета
`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`
(build-setting app-таргета в `project.xcproj`; тест-таргеты
default-изоляцию не получают — VM-тесты помечают `@MainActor` сами) — VM
MainActor по умолчанию; suspend-вызовы ядра — в `Task {}`; Flow-стримы —
`AsyncStream`/`for await` в `Task`, отмена при deinit (`Task.cancel`).
SKIE не подключается (обход Interop вручную: колбэки/стримы ядра
оборачиваются в VM-слое — ограниченный объём, ядровых потоков ~10,
паритет переноса — прецедент Android→SwiftUI-порта JetpackDays
(его iOS-версия — SwiftUI-Days)). Тесты VM — unit-target на
Swift Testing (design D6); XCTest — только UI-автоматизация:
логика состояния (инициализация, реакции на вызовы) —
TDD для нетривиальных VM; тонкие проходные не тестируются отдельно
(паритет Android: ui-тесты по факту); миграция написанных на XCTest
unit-тестов секций 1–4 на Swift Testing — см. D6.

## D4 — навигация и экраны: TabView + NavigationStack, паритет Screen

Структура файлов (Xcode-проект на файловой синхронизации —
`{kind: folder}`: группы = директории на диске, новые файлы создаются
сразу в целевых папках, pbxproj не правится): экраны —
`Screens/{Main,Entry,Root,Exercises,More,Overview}/` (по файлу на
экран, экранные ряды — рядом с экраном), VM — `ViewModels/`,
телеметрия/review-порты — `Services/Telemetry/`, форматтеры и
утилиты — `Utilities/` (паритет `EntryValueFormatter.kt`/
`DurationFormatter.kt`), корень — `SwiftUI_MyWorkoutsApp.swift`,
`AppDependencies.swift`, ресурсы.

Конвенции UI (стандартные компоненты прежде всего): системные
компоненты SwiftUI везде, где только можно (`List`, `toolbar`,
`Menu`, системные стили кнопок `.borderedProminent`/`.bordered`);
кастомный дизайн — минимум. Навигация назад — системная back-кнопка
и свайп-жест: `.navigationBarBackButtonHidden(true)` запрещён
(скрывает и поп-жест); перехват с подтверждением — только при риске
потери данных (паритет `BackHandler`): кастомная стрелка появляется
динамически — `navigationBarBackButtonHidden(uiState.hasUnsavedChanges)`.
Нижние панели (safeAreaInset) — без подложек (`.background(.bar)`
и подобных не применять). При создании/ревью iOS UI — навык
`swiftui-specialist` (references: structure, dataflow, localization,
soft-deprecation).

UI-тесты и screenshots-lane запускаются с launch-аргументом `-uiTest`:
app-side `UiTestConfigurator` (DEBUG) глушит UIView-анимации и ускоряет
CA-часы всех окон ×100 (`layer.speed` + observer на новые окна) —
глобальный UIView-флаг не покрывает CA-переходы (NavigationStack,
алерты, клавиатура), из-за них XCUITest ждёт quiescence и тапает
«в середине анимации».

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

Имена стандартных упражнений — не String Catalog: словари «ключ →
название» ru/en в iosMain (`data/db/StandardExercises.kt` — строковые
ресурсы `:app` на iOS недоступны). Секция 11, решение владельца 19.11:
каталог локале-зависим — ru-имена только на ru-устройствах
(`NSLocale.preferredLanguages`, отражает и пер-апп AppleLanguages),
все остальные локали получают en (осознанное отличие от Android: там
дефолтные `values/` — ru); сеется названием локали при первом создании
БД, существующие инсталляции имена не меняют (prepopulate-once).

**Порт-карта экранов↔VM** (паритет Android → iOS; актуальность —
codebase map и `Screens/`):

| Android (`ui/screens/`) | iOS (`Screens/`) | VM (`ViewModels/`) |
| --- | --- | --- |
| `root/RootScreen.kt` + `navigation/Screen.kt` | `Root/RootView.swift` | — (TabView + NavigationStack, фабрики VM) |
| `main/MainScreen.kt` | `Main/MainScreen.swift` | `MainViewModel` |
| `entry/EntryCreateScreen.kt` | `Entry/EntryCreateScreen.swift` | `EntryCreateViewModel` |
| `entrydetail/EntryDetailScreen.kt` | `Entry/EntryDetailScreen.swift` | `EntryDetailViewModel` |
| `entry/EntrySettingsScreen.kt` | `Entry/EntrySettingsScreen.swift` | `EntrySettingsViewModel` |
| `exercises/ExercisesScreen.kt` | `Exercises/ExercisesScreen.swift` | `ExercisesViewModel` |
| `exercises/ArchivedExercisesScreen.kt` | `Exercises/ArchivedExercisesScreen.swift` | `ArchivedExercisesViewModel` |
| `exercises/CategoryCreateScreen.kt` | `Exercises/CategoryCreateScreen.swift` | `CategoryCreateViewModel` |
| `exercises/ExerciseCreateScreen.kt` | `Exercises/ExerciseCreateScreen.swift` | `ExerciseCreateViewModel` |
| `more/MoreScreen.kt` | `More/MoreScreen.swift` | — (статичное меню) |
| SAF-пикеры бэкапа в `appdata/AppDataScreen.kt` | `More/BackupDocumentPicker.swift` | — (UIDocumentPickerViewController, использует `Overview/AppDataScreen.swift`) |
| `overview/OverviewScreen.kt` | `Overview/OverviewScreen.swift` | `OverviewHubViewModel` (в файле экрана) |
| `overview/StatsScreen.kt` | `Overview/StatsScreen.swift` | `StatsViewModel` |
| `overview/RecordsScreen.kt` | `Overview/RecordsScreen.swift` | `RecordsViewModel` |
| `overview/ActivityScreen.kt` | `Overview/ActivityScreen.swift` | `ActivityViewModel` |
| `overview/OverviewSettingsScreen.kt` | `Overview/OverviewSettingsScreen.swift` | `OverviewSettingsViewModel` |
| `appearance/AppearanceScreen.kt` | `Overview/AppearanceScreen.swift` | `AppearanceViewModel` |
| `appdata/AppDataScreen.kt` | `Overview/AppDataScreen.swift` | `AppDataViewModel` |

На Android `Stats`/`Records`/`Activity` рендерятся с состоянием от
общего `OverviewViewModel`; на iOS — сплит design D3, у каждой вкладки
свой `@Observable`-VM. Экранные ряды (`ExerciseListItemRow`,
`CategoryListItemRow`) и `ExerciseIcons` живут рядом со своими экранами
в `Screens/Exercises/`.

## D5 — телеметрия и review-порт: Firebase iOS SDK

SPM-пакет `firebase-ios-sdk` (внутри — FirebaseCrashlytics,
FirebaseAnalytics), `GoogleService-Info.plist` в bundle — добавление
iOS-приложения в Firebase-проект (bundle id
`com.oleg991.SwiftUI-MyWorkouts`, паритет Android com.myworkouts —
отдельное приложение в
том же проекте). plist НЕ коммитится (прецедент SwiftUI-Days
gitignore). Решение зафиксировано 17.11: файл живёт в самом app-репо,
источник — Firebase-консоль; ios-fastlane-secrets для плиста не
используется (репо — только машинно-общие секреты, ASC-ключ;
fastlane-лейн передаёт `gsp_path` внутрь app-репо — паттерн
`SwiftUI-Days/Fastfile`). Файл на месте. Обновлено 19.11 — путь и
подключение: `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/GoogleService-Info.plist`
(в папке исходников приложения; gitignore корня — по этому пути),
folder-sync проекта включает plist в бандл; инициализация — безусловный
`FirebaseApp.configure()` в `SwiftUI_MyWorkoutsApp.init` без гейта по
наличию файла (решение владельца «как в Days»): без плиста configure()
бросает NSException — на новой машине plist скачивается из консоли до
первого запуска.
Реализации портов: `FirebaseCrashReporter` (recordException/лог) и
`ReviewFlowLauncher` → флаг `ReviewRequestService` + `@Environment(\.requestReview)`
(с счётчиками `ReviewCountersDataStore` — они в ядре) — реализации
общих портов ядра `:shared`. Аналитика — собственные Swift-протокол
`AnalyticsProvider` и enum событий `AnalyticsEvent` в SwiftUI-слое
(зеркало модели `:app`: Kotlin `AnalyticsProvider`/`AnalyticsEvent` в
ядро не входят и из SharedKit невидимы) с реализацией
`FirebaseAnalyticsProvider` (маппинг Swift-событий в события Firebase).
Debug-режим — noop-реализации паритет Android (`BuildConfig.DEBUG`-выбор
по `#if DEBUG`).

## D6 — тесты и отложенные проверки фазы 3

Unit-target (`SwiftUI-MyWorkoutsTests`, host = app): unit-тесты —
**Swift Testing** по проектному навыку `swift-testing` (`.agents/skills/swift-testing`) (`import Testing`,
`#expect`/`try #require`, русские описания в `@Test("...")`,
параметризация при дублировании, параллельная безопасность);
**XCTest — только для UI-автоматизации** (`XCUIApplication`, UI-таргет).
Тесты на репозитории/VM с `createInMemory` — реальный Room KMP на
симуляторе. Существующие XCTest-тесты секций 1–4 (включая ping-тест
каркаса из 1.1) мигрируются на Swift Testing после завершения порта
(follow-up вне change).
TDD-проверка отложенного D6 фазы 3 — два теста на in-memory БД.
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
(остаётся допущением фазы 3). Исход зафиксирован по выполнении 2.4
(задача закрыта, unit-цель зелёная — прогон 2.5): сфабрикованное
«FOREIGN KEY constraint failed» распознаётся, не-констрейнт — нет;
рантайм-путь deleteExercise возвращает `LinkedEntriesDeletionException`
через pre-check; реальное FK-сообщение не наблюдалось, расхождения
не выявлено — fallback-дискриминатор не потребовался и не применялся;
при будущей реальной гонке с несовпадением — fallback по оговорке
фазы 3 (например, по коду ошибки SQLite). Полнота словарей названий
упражнений (словари ru/en в iosMain; проверку фаза 3 отложила) —
TDD-тест: для каждого ключа `StandardExerciseTemplate` резолв
возвращает непустое название по локали устройства (ru на
ru-устройствах, en на остальных — секция 11 сделала резолв
локале-зависимым, паритет tasks 5.2). XCUITests (UITests-таргет) — smoke-сценарии: запуск, создание
и сохранение записи, удаление упражнения (в т.ч. с записями — ошибка),
архив → восстановление упражнения, экспорт→импорт round-trip,
смоук на iPad-симуляторе; набор сценариев — tasks 4.3/5.4/6.4/7.5.
Скриншоты для App Store —
fastlane lane по паттерну SwiftUI-Days (устройства — паритет SwiftUI-Days:
iPhone 15 Pro Max + iPad Pro 12.9" 6th generation — семьи 6.7"/13",
принимаемые ASC; локали ru/en) —
после готовности экранов; в change — lane + 1 прогон smoke (только
валидация автоматизации; чистовые скриншоты App Store — после
дизайн-ревью и правок UI, вне change). Решение владельца 19.11
(секция 10): валидационный набор закоммичен — 24 PNG
(`fastlane/screenshots/{ru,en-US}/`) + README-таблицы
(`SwiftUI-MyWorkouts/README.md`); в metadata (upload_screenshots)
набор не идёт.

## D7 — гейты, инфраструктура, регресс Android

Makefile: `ios-build` (gradle assembleXCFramework + xcodebuild),
`ios-test` (xcodebuild test unit+UI, симуляторы — канонические UDID
указываются здесь: iPhone 11 —
UDID 94CFFB4C-5EA2-46AC-A124-EC19E6E14A39, iPad Pro 11-inch (M5) —
UDID 1BEDA20D-7854-4713-A7D0-39C370AF708F; destination задаётся явно),
`ios-screenshots`
(fastlane). Минимальная поддерживаемая версия iOS — deployment target
17 (`IPHONEOS_DEPLOYMENT_TARGET = 17` у всех трёх таргетов
`project.xcproj`; проект-level 27.2 перекрыт таргетами) — покрывает рантайм-требование `@Observable`
(iOS 17); `SWIFT_DEFAULT_ACTOR_ISOLATION` — build-setting тулчейна
(Xcode 26+/Swift), от deployment target не зависит (D3). Fastlane — лейны
по паттерну SwiftUI-Days: `screenshots` (обновлено 19.11 — секция 10:
вместо исходной simctl-оркестрации с фиксированными UDID —
`capture_screenshots` + SnapshotHelper, флоу — UI-тест ScreenshotsTests;
устройства/локали — конфигурация Snapfile по именам устройств —
iPhone 15 Pro Max + iPad Pro 12.9" 6th generation, ru/en-US;
канонические UDID-симуляторы из списка выше не переиспользуются),
`upload_screenshots` (deliver: только скриншоты,
`skip_metadata`), `get_next_build_number` и `build_and_upload`
(TestFlight; доставка — хелперы `asc_key`/`build_and_upload_app` из
fastlane_common.rb секрета-репо, проект вложен в подпапку — gym-лейн
делает chdir в папку приложения). Appfile: `app_identifier` +
`itc_team_id` 127738690 (паритет эталонов). Направление вызовов:
make `ios-build`/`ios-test` — gradle/xcodebuild напрямую,
`ios-screenshots` — fastlane lane (fastlane-секреты — репо
ios-fastlane-secrets). Форматирование Swift-кода —
swiftformat по образцу SwiftUI-Days: `.swiftformat` в корне репо (конфиг
Days + исключение build-артефактов), цель `format-ios` отдельная от
Android-`format` (ktlint + detekt + markdownlint), установка через brew
в `make setup`, гейт — pre-push-хук `swiftformat --lint .` (мягкий: бинаря
нет — предупреждение). AGENTS.md — раздел iOS
(структура, цели, конвенции SwiftUI-части). Гейт change'а: зелёные
`ios-build`/`ios-test`, `make check` (Android не трогается — регресс),
ручной smoke владельцем на симуляторе; validate --strict.
ASC/TestFlight, release-срез фреймворка — вне change; иконка —
подключение appiconset в объёме (proposal «Иконка приложения»),
вне change — только сам png (локальный файл владельца) и доводка.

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

## D9 — интероп-дискриминация исходов suspend-Result: единый фасад

Проблема (замечание ревью, Should 6): исходы suspend-вызовов ядра приходят
в Swift opaque-боксом (SKIE нет) — доступны два канала: NSError (бросок
через мост, оригинальное исключение в `kotlinException`) и возвращённый
Result-бокс «Failure(...Exception...)», где класс исключения виден только
текстом. Дискриминация продублирована в четырёх VM: эталон
`AppDataViewModel` (`invokeUseCase`/`isFailure`/`asThrowable`/
`isBackupException`), копия `ExercisesViewModel` (`outcomeDescription`/
`asThrowable`/`lastActiveException` + маппинг причин) и по копии
`isFailureBox` в `EntryCreateViewModel` и `ExerciseCreateViewModel`.
Правило расходится: `AppDataViewModel` при NSError-канале без
`kotlinException` кладёт в message текст ошибки, `ExercisesViewModel` —
описание бокса (при пустом outcome — «nil», текст ошибки теряется).

Android-паритет (проверено 21.11): Android отдаёт в телеметрию один и тот же
объект `Throwable` — в Crashlytics (`logException(error, контекст)`) и в
аналитику (`AppError(operation, error)`, `error_domain` =
`throwable.javaClass.name`); текст = `message` исключения. Значит
унифицировать надо так, чтобы iOS давал тот же один источник: **одно
правило получения throwable из пары «значение | ошибка» для всех VM**, а не
два.

Решение (владелец 21.11): унифицировать по Android-паритету; отдельный
openspec-change не нужен — работа идёт внутри change'а `ios-convert`
(секция 12, прецедент доработок 9–11); фасад — в
`SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Utilities/CoreOutcome.swift`
(`Utilities/` — общие хелперы приложения: `DurationFormatter`,
`EntryValueFormatter`).

Правило фасада `CoreOutcome` (три канала — одно правило):

| Канал | `throwable` (телеметрия) | `exceptionDescription` (строковые проверки и логи) |
|---|---|---|
| NSError с `kotlinException` | оригинальный `KotlinThrowable` (класс + message — полный паритет) | имя класса исключения |
| NSError без `kotlinException` | синтез `KotlinThrowable(message: описание NSError)` | описание NSError (класс неизвестен) |
| Result-бокс «Failure(...)» | синтез `KotlinThrowable(message: описание бокса)` | описание бокса (класс виден текстом) |

Производные: `isFailure` (NSError ≠ nil либо бокс с префиксом «Failure(»);
`isException(named:)` — `contains` по `exceptionDescription` (для
NSError-канала это Android-паритет `error is X`, для бокс-канала —
единственно возможная строковая проверка). Маппинг причин
(`deleteExerciseError`/`deleteCategoryError`, `isBackupException`) остаётся
в VM — это доменная логика, не интероп; на фасад переезжает только способ
получения описания.

Рантайм-факт (прогон 12.1, Kotlin 2.4.21 / Xcode 27): suspend-функции,
**возвращающие `Result`**, отдают failure боксом в значении канала
завершения — NSError-канал остаётся nil (бросок через мост не происходит).
NSError-канал жив для не-Result бросков и собирается в тестах кругом
`asError()` ↔ `kotlinException`; для Result-вызовов бокс-канал — рабочий.

Известное ограничение (следствие opaque-бокса, не чинится): в
бокс-канале `error_domain` аналитики = класс синтезированного
`KotlinThrowable` (в Android — реальный класс исключения); имя класса
при этом остаётся в тексте `message` и в описании бокса.

Поведение меняется ровно в одном месте (согласовано с владельцем 21.11):
`ExercisesViewModel` при NSError-канале без `kotlinException` больше не
теряет текст ошибки (было «nil» в message) — теперь message = описание
NSError, как в `AppDataViewModel`.

## D10 — стандартные пикеры и мгновенные состояния (секция 13)

Замечания владельца 21.11 (полный список с исследованием эталонов —
`.zcode/plans/kmp-ios-port.md`, секция 13; в design/tasks — только
пункты, влияющие на поведение, косметика — по решению владельца вне
change'а). Эталоны: `SwiftUI-WorkoutApp`.

Проблемы:

- Выбор упражнения/категории/длительности сделан `Menu` с ручными
  `Button` (длительность — 720 пунктов, 5..3600 шаг 5) — нестандартно,
  «выглядит как костыль».
- Тогглы «Настроить экран» и вкладки «Обзора» обновляются round-trip'ом
  через DataStore (запись → эмиссия flow → refresh) — визуальная задержка,
  «иногда не работает».
- При смене периода сегментом контент «едет»: `TabView(.page)` анимирует
  сдвиг selection, когда одновременно скачут число страниц (`maxOffset`)
  и индекс.
- Критичный разовый фриз: «Скрыть вкладку Упражнения» и пикеры замерли
  до перезапуска приложения.

Решения:

1. **Пикеры** (утверждённый владельцем вариант 4 прототипа, итерации
   21.11): все три поля — переиспользуемый компонент
   `Utilities/NavigationFieldPicker.swift` (`Picker(.navigationLink)`,
   generic по `Hashable`-опциям, строки с опциональной иконкой через
   `Label`): система пушит экран со списком опций с галочкой (факт 21.11:
   системный рендер — список, НЕ wheel, как предполагалось по эталону;
   для 720 значений списка достаточно). Обёртка на экранах — рамка поля
   в `Form` (паритет остальных полей; реворк форм 22.11 удалил прежний
   компонент-обёртку). Пустой выбор — заглушка
   «Не выбрано» (ключ `field_not_selected`); nil-строка условная —
   существует, только пока ничего не выбрано, поэтому после выбора
   исчезает со списка опций (сброс не нужен: запись сбрасывается
   удалением). Значение пишется через Binding (custom get/set →
   существующие VM-колбэки `onExerciseChange`/`onDurationChange`/
   `onCategoryChange`), валидация `canSave` (заглушку сохранить нельзя)
   и аналитика не меняются.
2. **Мгновенные состояния** — ЗАКРЫТО БЕЗ РЕАЛИЗАЦИИ 25.11: причина
   задержек была в трэше главного цикла (п. 4) — после фикса LazyRouteVM
   переключения мгновенны (проверено владельцем в симуляторе 25.11);
   optimistic-стейт не нужен. Guard «последнюю вкладку не выключить»
   реализован в `OverviewSettingsViewModel` (счётчик включённых — из
   хранилища) и покрыт юнит-тестами (секция Guard в
   `OverviewSettingsViewModelTests`) — TDD-часть выполнена раньше.
3. **Пейджер периодов остаётся** (решение 19.11, свайп между окнами не
   трогаем); при смене периода сегментом selection обновляется без
   анимации сдвига (решение владельца 21.11). УТОЧНЕНО 25.11: первый
   фикс `.animation(nil, value: period)` недостаточен — `TabView(.page)`
   анимирует собственное изменение selection (при смене периода
   `selectStatsPeriod` сбрасывает `windowOffset = 0`, selection =
   `maxOffset - windowOffset` скачет на другую страницу; асимметрия
   «на бОльший период едет, на меньший — нет» — сторона-эффект
   роста/сжатия набора страниц). Фикс — `.id(state.period)` на TabView:
   пересоздание не анимируется ни в какую сторону, свайп не затронут
   (identity стабильна внутри периода).
4. **Фриз/утечка памяти (общий корень — найден и исправлен 21.11)**:
   цикл «рендер корня → одноразовые VM → эмиссии → refresh → мутация
   @Observable → рендер». Конструкторы VM в `RouteContainers` имели
   побочные эффекты (подписки на Room/DataStore-потоки + первый refresh),
   а `State(initialValue:)` вычисляется на каждый проход
   `destination(for:)` — SwiftUI отбрасывал значение, но подписки и
   пересчёты случались; каждая эмиссия рассыпалась на `Task` без
   backpressure. Множитель — `TimeZone.currentSystemDefault()`, который
   на iOS перечитывает TZif-файл с диска на каждый вызов (без кэша) и
   стоял в циклах по записям/упражнениям. Итог: главный поток занят
   циклом (замершие пикеры, задержки тогглов/вкладок), куча
   Kotlin/Native растёт до десятков ГБ без действий пользователя.
   Фикс: `LazyRouteVM` во всех маршрутных контейнерах (VM создаётся
   лениво при первом обращении из `body` живого экземпляра; жизненный
   цикл «на жизнь записи в стеке» сохранён) + вынос зоны из циклов
   (`ActivityViewModel.refresh`, `computeExerciseRecords`). Проверено
   реплеем сценария на симуляторе: было 44 MB → 4.9 GB за минуты,
   стало плато 51–53 MB.
5. **Комментарий записи** — растущее поле: `TextField(axis: .vertical)` +
   `lineLimit(1...4)` (паритет `ExerciseCreateScreen`, лимит по заданию
   владельца).
6. **Отступы секций главного экрана** (замечание владельца 25.11,
   перенесено из косметики в change): `List`/`Section` добавляет
   собственный межсекционный спейсинг и полноразмерную
   линию-сепаратор на границе секций — в Android-паритете
   (`LazyColumn` + `stickyHeader`) ничего этого нет: весь зазор над
   разделителем = паддинги строки (16) + хедера (8). Фикс:
   `.listSectionSpacing(0)` (iOS 17+) + `.listRowSeparator(.hidden)`
   на `SectionHeaderView` в `header:`-клаузе; верификация скриншотом.
7. **Иконки контекст-меню записи** (29.11, TestFlight-замечание
   владельца): Android у пунктов меню строки — `leadingIcon`
   (Visibility/Edit/Delete), iOS-кнопки были строковыми. Фикс —
   `Label(_, systemImage:)` (`eye`/`pencil`/`trash`), паритет меню
   каталога упражнений.
8. **Шапка месяцев хитмапа** (29.11): дедуп месяцев — по году+месяцу
   (паритет `YearMonth.distinct()`), не по дню записи; иначе название
   месяца повторяется на каждую тренировку. Логика — чистая функция
   `OverviewFormatting.formatMonthsHeader` + unit-тесты (androidTest-
   паритет ActivityScreenTest).
9. **Скриншот-тест и многострочный комментарий** (29.11): Return в
   растущем поле (п. 5) вставляет перенос — dismissal IME в
   ScreenshotsTests через перевод фокуса на однострочное числовое поле
   (Return = готово) с фолбэками; `typeInto` получил `dismissAfter`
   против хвостовых переносов в сохранённом тексте.
10. **Namespace для file-level функций** (29.11, решение владельца):
    чистые функции без привязки к типам группируются в `enum`-namespace
    со static-функциями в `Utilities/` (стиль `DurationFormatter`) —
    тест-доступность и структура вместо «функций в случайных файлах».
    Private-хелперы своих экранов остаются на местах.

Косметика вне design/tasks (правится в коде секции 13 без записи в
change, решение владельца 21.11; статус на 29.11): п. 4 задания —
бледность выбранной иконки в сетке — ВЫПОЛНЕН 29.11 (`.disabled(isSelected)`
удалён — disabled-рендер приглушал иконку и её accent-обводку; повторный
тап безвреден, `onIconSelect` идемпотентен; UI-тесты экрана и
ScreenshotsTests зелёные); п. 5 (кастомные
серые → `.secondary`) ЗАКРЫТ БЕЗ ПРАВОК — все названные места в HEAD
уже `.secondary`. Отступы разделителя дней перенесены из этого списка
в п. 6 (выполнен, 13.7).
