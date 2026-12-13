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

**Тесты** — навык `swift-testing` (`.agents/skills/swift-testing`):
unit — Swift Testing (`import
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

**Конвенции UI**: стандартные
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
телеметрия/review-порты — `Services/Telemetry/`, переиспользуемые
UI-компоненты — `Components/`, утилиты (без View-кода) —
`Utilities/`; корень — `SwiftUI_MyWorkoutsApp.swift`,
`AppDependencies.swift` (единственная инициализация зависимостей;
доставка во view-слой — `.environment(dependencies)`, VM —
constructor-injection). Порт-карта экранов↔VM — design change'а
ios-convert (`openspec/changes/archive/2026-11-29-ios-convert/design.md`).

**Чистые функции — в namespace, не file-level**: утилитарные функции
без состояния группируются в `enum`-namespace со static-функциями в
`Utilities/` (стиль `DurationFormatter`, паритет android-файлов
`ui/util/*.kt` — один topic = один файл), не болтаются рядом с
экранами/VM; private-хелперы своего экрана остаются на месте.
