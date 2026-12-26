# iOS (SwiftUI-MyWorkouts)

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
pre-commit-хук `check-swift-standards --files` по staged `*.swift`
(без my-tools — пропуск с предупреждением, коммит не блокируется) и
pre-push-хук: `swiftformat --lint .` (мягкий: бинаря нет —
предупреждение, неформатированный код — push блокируется с подсказкой
`make format-ios`), `swiftlint lint --strict` (конфиг `.swiftlint.yml` — канонический
для pet-репозиториев SwiftUI-*, локальные секции разрешают `_` в
type_name и якорят `included`; нарушения и предупреждения — `--strict`,
как в остальных pet-репо, — блокируют push, отсутствие бинаря —
предупреждение) и быстрая `check-swift-standards`. Точечный
гейт Swift-стандартов — `make check-ios`: сборка с логом во временный
файл + `check-var-let` (var→let по предупреждениям компилятора в логе)
+ `check-swift-standards` (структура/фрагменты/размещение). Правила —
источник my-tools, в репо только сгенерированные копии (руками не
править): `.swiftlint.yml` (канон custom_rules с правилами
view-фрагментов и запретом NSLog — `nslog_forbidden`, логи только через
os.Logger, `enum Log` в `Utilities/Log.swift`; override
`configs/swiftlint-overrides/Jetpack-MyWorkouts.yml` — 7 проектных
custom_rules уровня `error`: NSLocalizedString, скрытая back-кнопка,
подложка нижней панели, file-level-функции, XCTest вне UI-тестов,
наличие и русский язык описаний `@Test`; якоря `# anchor: custom_rules` /
`# anchor: eof`)
и `.swiftformat`; allowlist-исключения check-swift-standards —
`configs/swift-standards/Jetpack-MyWorkouts.json` в my-tools. Установка
инструментов — `make setup` (swiftformat/swiftlint), my-tools —
`install.sh` из его репозитория.

**Тесты** — навык `swift-testing` (`.agents/skills/swift-testing`):
unit — Swift Testing (`import
Testing`, `#expect`/`#require`, русские описания в `@Test`); XCTest —
только для UI-автоматизации (XCUIApplication). UI-тесты и
screenshots-лейн запускаются с launch-аргументом `-uiTest` —
DEBUG-глушитель анимаций `Services/UiTestConfigurator.swift` (он же
сбрасывает БД перед UI-прогоном). Правила UI-тестов (хелперы ожиданий
`XCUIElement+Waiting` вместо прямых `waitForExistence`, сиды состояния
`Services/UiTestSeeder.swift` по `-uiTest*` аргументам, бюджет скорости
скриптом `ui_test_timing.py`) — `references/ui-testing.md` навыка
`swift-testing`.

**Локализация** — навык `ios-localization`
(`.agents/skills/ios-localization`): единый `String(localized:)`
(`NSLocalizedString` не используется), каталог
`SupportingFiles/Localizable.xcstrings` (sourceLanguage ru).

**xcode MCP** — взаимодействие с симулятором (запуск/установка,
скриншоты, дерево UI) и точечные прогоны тестов — через xcode MCP с
ЯВНЫМ destination (дефолт недопустим); канонический гейт —
`make ios-test`. Процедура, gotcha'и и диагностика — навык
`swift-testing`, раздел «Запуск тестов».

**Конвенции UI**: стандартные
компоненты SwiftUI прежде всего (`List`, `toolbar`, `Menu`,
системные стили кнопок `.borderedProminent`/`.bordered`), кастомный
дизайн — минимум. Навигация назад — системная back-кнопка и свайп-жест;
`.navigationBarBackButtonHidden(true)` запрещён (скрывает и поп-жест) —
динамический перехват с подтверждением только при риске потери данных:
`navigationBarBackButtonHidden(uiState.hasUnsavedChanges)`. Нижние
панели (`safeAreaInset`) — без подложек (`.background(.bar)` и подобных
не применять). При создании/ревью iOS UI — навык `swiftui-specialist`.

**Стандарты Swift-кода** (канон и проверки — my-tools, кратко; гейт —
`make check-ios`, pre-commit — по staged `*.swift`):
+ один первичный top-level тип на файл, имя файла = первичный тип
  (в `<Тип>+<Суффикс>.swift` — часть до `+`); прочие top-level
  декларации — только extension первичного типа (или его вложенных
  типов) и код в `#if DEBUG` (превью);
+ view-фрагменты экрана — только внутри `private extension
  <ИмяЭкрана>` того же файла: без параметров — `var xxxView: some
  View`, с параметрами — `func make…View(...) -> some View` (ловят
  swiftlint custom_rules и check-swift-standards);
+ размещение: тип `<X>Screen` и RouteView — под `Screens/<Фича>/`;
  субкомпоненты экрана (ряды, секции, Content-обёртки) — соседние
  файлы папки фичи; переиспользуемые view-компоненты (первичный тип
  используется ≥1 другим файлом) — `Components/`; данные и хелперы
  без view-кода и состояния — `Utilities/`;
+ модели UiState — хранимые поля `let` (явный init со значениями по
  умолчанию); VM меняет state только rebuild'ом целой структуры
  (`uiState = …`), прямых мутаций полей (`uiState.x = …`) нет;
  локальные var, не мутируемые после инициализации, — let (ловит
  `check-var-let` по логу сборки).

**Структура** `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/`: экраны —
`Screens/{Main,Entry,Exercises,More,Overview,Root}/` (по файлу на
экран, RouteView — рядом с экраном своей фичи, экранные ряды, секции
и Content-обёртки (`<X>ScreenContent.swift`) — соседние файлы папки
фичи), VM — `ViewModels/` (тонкие
`@Observable` над use-case'ами `:shared`, constructor-injection;
вспомогательные типы VM — отдельными файлами рядом с VM, не внутри
его файла), UiState-модели экранов — отдельными файлами в `UiState/`
(паритет с Android `ui/state/`), телеметрия/review-порты —
`Services/Telemetry/`, переиспользуемые UI-компоненты (иконки
упражнений, свайп-кнопки, FAB) — `Components/`, утилиты и чистые
данные без view-кода (форматтеры, namespace-хелперы, enum'ы
вкладок/меток, иконки-каталоги, `Log.quickAction`, `Color(argb:)`,
`LazyRouteVM`) — `Utilities/`; корень — `SwiftUI_MyWorkoutsApp.swift`,
`AppDependencies.swift` (единственная инициализация зависимостей;
доставка во view-слой — `.environment(dependencies)`, VM —
constructor-injection). Порт-карта экранов↔VM — design change'а
ios-convert (`openspec/changes/archive/2026-11-29-ios-convert/design.md`).

**Чистые функции — в namespace, не file-level**: утилитарные функции
без состояния группируются в `enum`-namespace со static-функциями в
`Utilities/` (стиль `DurationFormatter`, паритет android-файлов
`ui/util/*.kt` — один topic = один файл), не болтаются рядом с
экранами/VM; private-хелперы своего экрана остаются на месте.
