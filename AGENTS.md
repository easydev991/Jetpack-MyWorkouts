# AGENTS.md — Jetpack-MyWorkouts

"My Workouts" — офлайн-трекер тренировок: Android-приложение (Kotlin +
Compose + MVVM + Clean Architecture, manual DI без Hilt) и iOS-приложение
(SwiftUI, раздел «iOS» ниже) поверх общего KMP-ядра `:shared`.

- Локализация: ru — основной, en — дополнительный. Логи в коде — на
  русском: Kotlin ловит ConventionGuardTest (`log_messages_in_russian`), Swift — swiftlint.
- Реальные слои добавляй по мере фич, не плоди заранее.

---

## Stack

Jetpack Compose + Material3, Navigation Compose, ViewModel + StateFlow,
DataStore, Room. Manual DI — без Hilt.

Версии — `gradle/libs.versions.toml`, конфиг — `gradle.properties`,
`app/build.gradle.kts`. **JDK 17 обязателен** для сборки и detekt.

**Detekt**: лимит `maxIssues: 0` (`config/detekt/detekt.yml`) — detekt
падает на любой новой находке. Легаси-находки (2 шт., обе в `:shared`:
`LongMethod` в `BackupFileDtoTest`, `MaxLineLength` в
`WorkoutDatabaseBuilder.ios.kt`) перечислены в `shared/detekt-baseline.xml`;
baseline **только сокращается**. Рост лимита или baseline **без явного
указания владельца репо запрещён**. Подавление правил архитектуры
(`ForbiddenImport`, `UnsafeCallOnNullableType`, `ForbiddenComment`,
`UseCheckNotNull`) через `@Suppress` запрещено — ловит detekt
`ForbiddenSuppress`. Новые detekt-предупреждения исправляются до
завершения задачи.

---

## Build

`make help` — список целей. Перед коммитом:
`make format && make lint && make test`. `make lint` — ktlint, detekt,
Android Lint (`:app:lintGithubDebug`) и markdownlint. Pre-push хук по
диапазону push (`scripts/pushed_files.sh`) при наличии Kotlin/Android-правок
(kt/kts/toml, `app/src/main/res/`, `config/detekt/`, `.editorconfig`)
запускает `make _check_jdk`, `make lint`, `make guard`; push без таких
правок гейты пропускает.

Флейворы дистрибуции: `github` (дефолт сборки) и `rustore` (основной
канал релизов), выбор — `FLAVOR=`. `make install` — debug-APK на
подключённый девайс; `make apk` — подписанный release-APK (секреты
`android-secrets` подтягиваются автоматически). Релизный процесс и
детали флейворов/секретов — `docs/deployment.md`.

---

## Tests

`make test` (JVM), `make android-test` (на эмуляторе), `make memory-check`
(LeakCanary), `make test-one CLASS=<FQN>` (точечный прогон класса/метода,
source set по файлу), `make test-kmp` (гейт `:shared`: JVM + iOS со сверкой
тест-каунтов), `make guard` — guard-тесты правил: чистота домена
(`DomainPurityTest`) и конвенции из раздела Conventions
(`ConventionGuardTest`). Правила прогонов — один прогон → один отчёт; детали —
`.opencode/rules/test-execution.md` (инжектятся хуком при старте сессии),
руководства — навыки `kotlin-testing`, `kotlin-ui-testing`, `kmp-testing`
(`.agents/skills/`). `make screenshots{,-ru,-en}` — скриншоты маркетплейса
(модуль `:screenshot-tests`; эмулятор без google_play, API 33+).
Имена тестов — snake_case без backticks во всех source set'ах
(ловит ConventionGuardTest, правило `backtick_test_names`).

**TDD для логики**: use-cases, ViewModel, репозитории, валидация —
сначала падающий тест, потом реализация. Не применяется к верстке/навигации.
При планировании задач (openspec `tasks.md`) тесты идут перед реализацией.

---

## Conventions

- **Никогда `!!`** — `checkNotNull` с сообщением, `?.let`, `?:`; в тестах
  тоже — проверяется guard-правилом `no_bang_bang` во всех Kotlin
  source set'ах, включая flavor-наборы (detekt 1.23 правило `!!` не видит).
- UiState экрана — data class по умолчанию: поля-флаги +
  одноразовые события типом enum/sealed-kind (например,
  `AppDataResult`). Sealed-иерархия `Loading` / `Success(data)` /
  `Error(message)` — только когда экран имеет взаимоисключающие
  визуальные состояния (отдельные экраны Loading/Error). Стилевая
  конвенция: sealed-иерархия объявляется `sealed interface` —
  наследники `data object`/`data class` без вызова конструктора базы
  (прецеденты: все UiState в `ui/state/`, `AnalyticsEvent`);
  `sealed class` — только если базовому типу нужно состояние или
  конструктор-параметры (как `Screen`). `sealed class X {` без
  конструктора ловит guard-тест; исключение из allowlist —
  `DeleteCategoryError` и `DeleteExerciseError`: потребляются
  Swift-стороной через `.shared`, конверсия меняла бы экспортируемый тип.
- `Result<T>` с `try/catch` в use-cases.
- Не использовать deprecated API — заменять на актуальные альтернативы.
  Restricted API Android SDK/navigation ловит Android Lint
  (`make lint`, `warningsAsErrors = true`).
- Импорт/бэкап JSON: неизвестные поля игнорируются (толерантный парсинг),
  фильтрация дубликатов при merge — импорт идемпотентен; стримы — через
  `use {}`; любая ошибка файла — `BackupException(INVALID_FILE)`.
- StateFlow + `SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs())`
  в ViewModel — для холодных потоков из репозитория/DataStore; таймаут —
  хелпер `ui/viewmodel/SubscriptionTimeout.kt` (5 с), отклонения — только
  из allowlist guard-теста (сейчас `Eagerly` в `ExercisesViewModel` с
  обоснованием в KDoc). Для UiState на собственном
  `MutableStateFlow` это не применяется: `mutableUiState.asStateFlow()`
  без sharing-слоя (`save()` читает всегда свежий `.value`).
- `LazyColumn` с `key = { it.id }`.
- **Preview обязательны** для всех composable-компонентов: светлая + тёмная
  (`UI_MODE_NIGHT_YES`), `showBackground = true, locale = "ru"`, обёртка в
  `JetpackMyWorkoutsTheme`, ключевые состояния компонента — отдельными
  `@Preview`-функциями (одно состояние — одно превью; собирать несколько
  состояний экрана в один `Column` не следует — неудобно инспектировать;
  «рядом» допустимо только для мелких компонентов вроде строки списка
  или контекстного меню).
  Превью могут жить в соседнем `*Preview.kt`-файле рядом с экраном.
  Атрибуты `@Preview` (`showBackground`, `locale`) и парность
  светлая/тёмная (стек из двух аннотаций или имена
  `LightPreview`/`DarkPreview`) ловит guard-тест. Отсутствие превью у
  компонента ловит `ConventionGuardTest` (правило `preview_coverage`:
  composable из `ui/components`/`ui/screens` должен иметь `@Preview` в
  своём файле или вызываться в превью-файле).
- **Offline-only**: приложение не ходит в сеть за данными — никаких
  фича-сетевых библиотек (конкретный запрет пакетов — detekt
  `ForbiddenImport`; текст правила шире: линтер не покрывает
  `HttpsURLConnection` и прочий голый `java.net`). Телеметрия Firebase
  (Crashlytics, Analytics) разрешена: SDK ставится как зависимость,
  провайдер выбирается в `MainActivity` по `BuildConfig.DEBUG`
  (Noop в debug, Firebase в release), пакеты `analytics/` и `crash/`
  живут в `:app` (`crash/` реализует порт `CrashReporter` из `:shared`)
  и не считаются фича-сетью.
  RuStore Review SDK (in-app review) — второе разрешённое исключение:
  сеть живёт внутри приложения RuStore (нативная форма оценки), свой
  сетевой стек в приложение не добавляется; SDK подключается только
  в rustore flavor (`rustoreImplementation`), github-вариант его
  не содержит.
- **Чистота домена**: `domain/` не импортирует `android.*`/`androidx.*`/
  `data`/`crash`/`analytics`/`ui`/`navigation`/`di`/`R`/`BuildConfig` —
  ловит guard-тест `DomainPurityTest`; при регрессии падение — карта
  работ.

---

## Localization

`app_name` уже локализован (ru: «Мои тренировки», en: «My workouts»),
`app/src/main/res/xml/locales_config.xml` подключён. Остальные правила
(ru/en, plurals, форматы, логирование) — в навыке `localization`.

---

## Quirks

- **Защищённые пути контура проверок** — ослабление проверок (конфиги
  линтеров, detekt-baseline, guard-тесты, подавления) только с явного
  указания владельца; список — `.githooks/protected-paths.txt` (ловят
  PreToolUse-хук ZCode и pre-push). Правки защищённых путей — только
  в основной сессии, субагентам их не поручать.
- **`gradle/gradle-daemon-jvm.properties`** — генерируется Android Studio при
  миграции на daemon toolchain. В `.gitignore`, миграция не нужна (`JAVA_HOME`
  уже JDK 17). Если IDE снова создал файл — игнорируй и удали.
- **Detekt 1.23.8 не работает на JDK 25** — через foojay/toolchain Gradle
  может тянуть JDK 25, после этого detekt падает на `--jvm-target=25`. Не
  трогай `toolchainVersion` без апгрейда detekt до 2.x.

---

## Project Structure

`:shared/` — KMP-модуль домена и data-слоя (android +
iosArm64/iosSimulatorArm64). Source sets: commonMain (33 файла
`domain/` + 20 `data/`), androidMain/iosMain/commonTest. Ключевое:
- `data/db/` — Room KMP (`WorkoutDatabase`, `version = 4`).
  **Смена схемы — по навыку `kmp-migrations`** (`.agents/skills/`):
  bump `version` + коммит JSON из `shared/schemas/` + пара
  `Migration`+`MigrationTest`; prepopulate стандартного набора — при
  первом создании БД (список общий с `deleteAllData`).
- `data/preferences/` — `AppSettingsDataStore`/`ReviewCountersDataStore`
  на `PreferenceDataStoreFactory`; expect-путь — `DataStorePath`
  (androidMain — делегат `preferencesDataStoreFile`, иначе настройки
  пользователей сбросятся; iosMain — NSDocumentDirectory).
- `data/repository/` — `RoomWorkoutDataRepository` (порт
  `WorkoutDataRepository`; транзакции/время — общий KMP-API,
  дискриминация SQLite-констрейнтов — expect/actual
  `ConstraintViolation`).
- actual-фабрики по 5 файлов на платформу (`WorkoutDatabaseBuilder`,
  `PlatformContext`, `StandardExercises`, `DataStorePath`,
  `ConstraintViolation`); тесты — `commonTest` (kotlin.test).

Потребители — `:app` и `:screenshot-tests`; friend-модулей нет, поэтому
internal декларации, вызываемые из app/тестов, должны быть public.
Guard-пути: `DomainPurityTest` сканирует `domain/`; pre-commit хук
ловит доменные диффы и по shared-путям (`.githooks/pre-commit`).

`:screenshot-tests/` — инструментальный модуль (без своих flavors):
`ScreenshotsTest` ставит demo-данные, снимает 6 сценариев маркетплейса,
пишет PNG со стабильными именами (README ссылается напрямую).

`app/src/main/java/com/myworkouts/` — состав виден в codebase map;
неочевидное: `MyWorkoutsApplication` — композиционный корень manual DI
(process-singleton `AppSettingsDataStore`, `WorkoutDatabase`,
`RoomWorkoutDataRepository`); `CategoryColorGenerator` осталась в `:app`
(`android.graphics.Color` недоступен в commonMain); `analytics/` и
`crash/` — реализации портов/модель телеметрии (см. Conventions,
Offline-only); `ui/theme/Type.kt` — не `Typography`; строковые ряды
списков живут у своих экранов (`main/EntryListItemRow`,
`exercises/ExerciseListItemRow`).

`di/` и `util/` намеренно не создаются — manual DI без Hilt; `MainActivity`
получает зависимости через `application as MyWorkoutsApplication`, фабрики
VM собираются в `RootScreen`.

Тесты зеркалят source в `app/src/test/` и `app/src/androidTest/`.

---

## iOS (SwiftUI-MyWorkouts)

Нативный SwiftUI-клиент поверх общего KMP-ядра `:shared` (подключение —
XCFramework `SharedKit`, gradle-задача `assembleXCFramework`).
Xcode-проект нового формата
(`SwiftUI-MyWorkouts/SwiftUI-MyWorkouts.xcodeproj/project.xcproj`,
folder-референсы): новый `.swift`-файл, положенный в папку таргета,
подхватывается автоматически — правка pbxproj не нужна. Схема
единственная — `SwiftUI-MyWorkouts`; тест-таргеты
`SwiftUI-MyWorkoutsTests` (unit) и `SwiftUI-MyWorkoutsUITests` (UI).

**Make-цели**: `ios-build` (assembleXCFramework + xcodebuild),
`ios-test` (unit+UI; симуляторы канонические — по модели, не по UDID:
iPhone 11 и iPad Pro 11-inch (M5); симулятор ищется по имени
(`xcrun simctl list devices`), при отсутствии — создаётся с тем же
именем по актуальным `simctl list devicetypes`/runtime; destination
задаётся явно), `ios-screenshots` (fastlane-лейн `screenshots`, локали
ru/en) и `format-ios` (swiftformat; Android-`format` Swift не трогает).
В секциях задач (openspec `tasks.md`) перед финальным `make ios-test`
предусматривать шаг точечного прогона затронутого тест-класса
(`RunSomeTests`, destination явно) — полный гейт идёт один раз в конце
задачи.
**Перед коммитом Swift-части — `make format-ios`**; гейты —
pre-push-хук `swiftformat --lint .` (мягкий: бинаря нет —
предупреждение, неформатированный код — push блокируется с подсказкой
`make format-ios`) и `swiftlint` (конфиг `.swiftlint.yml` — канонический
для pet-репозиториев SwiftUI-*, локальная секция разрешает `_` в
type_name; ошибки — push блокируется, отсутствие бинаря —
предупреждение). Проектные правила swiftlint (8 custom_rules уровня
`error`: NSLocalizedString, скрытая back-кнопка, подложка нижней панели,
file-level-функции, XCTest вне UI-тестов, русские описания `@Test` и
русские NSLog-логи) живут в my-tools
(`configs/swiftlint-overrides/Jetpack-MyWorkouts.yml`, секция
`# anchor: eof`) и синхронизируются в `.swiftlint.yml` — в репо только
сгенерированная копия, руками не править. Установка обоих — `make setup`.

**Тесты** — навык `swift-testing` (`.agents/skills/swift-testing`,
проектный; в него перенесён глобальный ios-unit-testing и добавлены
запуск через xcode MCP и gotcha'и): unit — Swift Testing (`import
Testing`, `#expect`/`#require`, русские описания в `@Test`); XCTest —
только для UI-автоматизации (XCUIApplication). UI-тесты и
screenshots-лейн запускаются с launch-аргументом `-uiTest` —
DEBUG-глушитель анимаций `Services/UiTestConfigurator.swift` (он же
сбрасывает БД перед UI-прогоном).

**Локализация** — навык `ios-localization`
(`.agents/skills/ios-localization`): единый `String(localized:)`
(`NSLocalizedString` не используется), каталог
`SupportingFiles/Localizable.xcstrings` (sourceLanguage ru).

**xcode MCP** — взаимодействие с симулятором (запуск/установка,
скриншоты, дерево UI) и точечные прогоны тестов — через xcode MCP с
ЯВНЫМ destination (дефолт недопустим); канонический гейт —
`make ios-test`. Процедура, gotcha'и и диагностика — навык
`swift-testing`, раздел «Запуск тестов».

**Конвенции UI (design D4 change'а ios-convert)**: стандартные
компоненты SwiftUI прежде всего (`List`, `toolbar`, `Menu`,
системные стили кнопок `.borderedProminent`/`.bordered`), кастомный
дизайн — минимум. Навигация назад — системная back-кнопка и свайп-жест;
`.navigationBarBackButtonHidden(true)` запрещён (скрывает и поп-жест) —
динамический перехват с подтверждением только при риске потери данных:
`navigationBarBackButtonHidden(uiState.hasUnsavedChanges)`. Нижние
панели (`safeAreaInset`) — без подложек (`.background(.bar)` и подобных
не применять). При создании/ревью iOS UI — навык `swiftui-specialist`.

**Структура** `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/`: экраны —
`Screens/{Main,Entry,Exercises,More,Overview,Root}/` (по файлу на экран,
экранные ряды — рядом с экраном), VM — `ViewModels/` (тонкие
`@Observable` над use-case'ами `:shared`, constructor-injection),
телеметрия/review-порты — `Services/Telemetry/`, утилиты —
`Utilities/`; корень — `SwiftUI_MyWorkoutsApp.swift`,
`AppDependencies.swift` (единственная инициализация зависимостей;
доставка во view-слой — `.environment(dependencies)`, VM —
constructor-injection). Порт-карта экранов↔VM — design D4 change'а
ios-convert (`openspec/changes/ios-convert/design.md`).

**Чистые функции — в namespace, не file-level**: утилитарные функции
без состояния группируются в `enum`-namespace со static-функциями в
`Utilities/` (стиль `DurationFormatter`, паритет android-файлов
`ui/util/*.kt` — один topic = один файл), не болтаются рядом с
экранами/VM; private-хелперы своего экрана остаются на месте.
(доработка 29.11, решение владельца — антипаттерн file-level функций).
