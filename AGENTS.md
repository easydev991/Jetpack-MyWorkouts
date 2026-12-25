# AGENTS.md — Jetpack-MyWorkouts

"My Workouts" — офлайн-трекер тренировок: Android-приложение (Kotlin +
Compose + MVVM + Clean Architecture, manual DI без Hilt) и iOS-приложение
(SwiftUI, раздел «iOS» ниже) поверх общего KMP-ядра `:shared`.

- Локализация: ru — основной, en — дополнительный. Логи в коде — на
  русском: Kotlin ловит ConventionGuardTest (`log_messages_in_russian`);
  в Swift автогейта языка нет — конвенция, swiftlint запрещает только сам
  NSLog (`nslog_forbidden`; логи — os.Logger через `enum Log`).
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
`.agents/rules/test-execution.md`, руководства — навыки `kotlin-testing`,
`kotlin-ui-testing`, `kmp-testing`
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
- **Динамические ресурсы** — `resources.getIdentifier` невидим resource
  shrinker'у release-сборки: каждый динамически резолвимый ресурс
  покрывается `tools:keep` в `app/src/main/res/raw/keep.xml`, иначе
  release крашится при запуске (прецедент — 1.4.0). Ловит
  ConventionGuardTest (`dynamic_resources_kept`). Release-сборки
  автоматически проходят смоук на эмуляторе (`make release-smoke`,
  врезан в `apk`/`rustore`/`rustore-draft`, `SKIP_SMOKE=1`) —
  детали в `docs/deployment.md`.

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
  PreToolUse-guard сессии и pre-push). Правки защищённых путей — только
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
  пользователей сбросятся; в инструментальном прогоне androidTest —
  temp-каталог `cacheDir`; iosMain — NSDocumentDirectory).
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
Full-stack UI-тесты (`createAndroidComposeRule<MainActivity>`)
исполняются на in-memory БД приложения: `MyWorkoutsTestRunner`
переключает `database` до `Application.onCreate`, сид — только через
process-singleton `app.repository`; preferences-DataStore обоих
сторов в прогоне — temp-файлы `cacheDir` под property
`myworkouts.testDatastore` (production-файлы `filesDir/datastore/`
не создаются); файловые data-layer фикстуры
(`WorkoutDatabaseTest`, `MigrationTest`) — исключение, проверяют
файловый путь и миграции (навык `kotlin-ui-testing`).

---

## iOS (SwiftUI-MyWorkouts)

Нативный SwiftUI-клиент поверх общего KMP-ядра `:shared`. Детали —
сборка/гейты (включая Swift-стандарты из my-tools: pre-commit гейт
staged `*.swift`, `make check-ios` — check-var-let +
check-swift-standards), тесты, локализация, xcode MCP, конвенции UI,
стандарты Swift-кода (один первичный тип на файл, view-фрагменты
`var xxxView`/`func make…View`, let-модели UiState/rebuild, правила
размещения) и структура — в `SwiftUI-MyWorkouts/AGENTS.md` (opencode
инжектит его при первом чтении файлов из папки).
