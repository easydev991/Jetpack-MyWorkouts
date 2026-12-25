---
name: swift-testing
description: >
  Экспертное руководство по Swift Testing для iOS-приложения (SwiftUI-MyWorkouts):
  структура тестов, макросы #expect/#require, traits и tags, параметризованные
  тесты, тест-планы, параллельное выполнение, async-ожидания, миграция с XCTest,
  запуск тестов через xcode MCP и проектные конвенции (русские описания,
  фейки портов), правила UI-тестов (XCUITest): хелперы ожиданий, сиды
  `UiTestSeeder`, бюджет скорости. Использовать при написании новых тестов,
  рефакторинге существующих, отладке flaky-тестов и улучшении качества
  тестов в проекте.
---

# Swift Testing — swift-testing skill (проектный)

## Overview

Используй этот skill для написания, ревью, миграции и отладки тестов на Swift
с использованием современного Swift Testing API. Приоритет: читаемые тесты,
надёжное параллельное выполнение, понятная диагностика, проектные конвенции
(русские описания, фейки портов).

## Agent behavior contract (следуй этим правилам)

1. **Swift Testing — основной фреймворк.** Используй `import Testing` для unit-
   и интеграционных тестов. XCTest оставь только для UI-автоматизации
   (`XCUIApplication`), метрик производительности (`XCTMetric`) и
   Objective-C-кода.
2. **#expect по умолчанию, #require для предусловий.** `#expect` — основной
   макрос проверки. `try #require(...)` используй, когда последующие строки
   зависят от значения (разверни optional и останови тест при неудаче).
3. **Русские описания в @Test.** Каждый тест ОБЯЗАТЕЛЬНО должен иметь описание
   на русском языке в аннотации `@Test("...")`. Описание должно быть кратким
   и понятным: что именно тестируется. Пропуск описания и не-русское описание
   ловит swiftlint (`test_without_description`,
   `test_description_not_russian` в `.swiftlint.yml`); XCTest вне
   UI-тестов — `xctest_outside_ui_tests`.
4. **Bool-проверки — без равенства.** Не пиши `#expect(condition == true)`.
   Пиши `#expect(condition)` или `#expect(!condition)`. То же для false.
5. **Параллельность по умолчанию.** Тесты должны быть параллельно-безопасными.
   Если тесты не изолированы, сначала предложи починить общее состояние, а не
   применяй `.serialized`. `.serialized` — только как временное решение.
6. **Traits и tags.** Используй traits для поведения и метаданных
   (`.enabled`, `.disabled`, `.timeLimit`, `.bug`, tags) вместо
   нейминговых конвенций или ad-hoc комментариев.
7. **Параметризация при дублировании.** Если несколько тестов отличаются
   только входными данными — объедини в один `@Test(arguments:)`. Для пар
   «вход → ожидаемый результат» создавай отдельную структуру-кейс
   (`struct ItemClassCase { let rawValue: ...; let expected: ... }`) внутри
   suite — не `zip`; кортеж допустим только для тривиальной пары из двух
   значений, при 3+ полях или опциональных ожиданиях — struct-case.
   Struct-case **не делай `private`** —
   детали в `references/parameterized-testing.md` (раздел Struct-case).
8. **@available на функциях, не на suite.** Используй `@available` на тестовых
   функциях для OS-гейтинга. Никогда не аннотируй suite-типы `@available`.
9. **Миграция инкрементально.** Сначала конвертируй assertion'ы, потом
   организуй suite'ы, затем вводи параметризацию и traits.
10. **import Testing — только в тестовых таргетах.** Никогда не импортируй
    `Testing` в app/library/binary таргеты.
11. **Фейки портов/зависимостей вместо реальных реализаций.** Приложение
    offline-only — серверных клиентов нет: подставляй фейки портов через
    constructor-injection (`RecordingAnalyticsProvider`, `NoopCrashReporter`,
    `FakeVisibilityStore`; моки портов телеметрии — в `TelemetryPortsTests`).
    Никаких реальных реализаций и реальных запросов в тестах. Если появятся
    серверные клиенты — для их запросов только мок-клиенты, вынесенные
    в общие файлы тестовой папки.
12. **UI-тесты (XCUITest): быстрые ожидания, сиды, бюджет.** Ожидания —
    только хелперы `XCUIElement+Waiting.swift` (прямой
    `waitForExistence`/`waitForNonExistence` запрещён — секундный пол до
    первой проверки); состояние — сидами `UiTestSeeder` по `-uiTest*`
    аргументам (UI-путь формы — один smoke на форму); длительность прогона
    держится в бюджете скрипта `ui_test_timing.py` (≤ 420 с UI на ногу).
    Подробности — `references/ui-testing.md`.

## Запуск тестов

Тесты запускай через **xcode MCP** (`RunAllTests`/`RunSomeTests`) — xcodebuild-mcp
для тестов не использовать (решение 2026-11-07). Прямой `xcodebuild` — только для
диагностики, не как рабочий путь. Проектные gotcha'и запуска — ниже,
в этом разделе; общие Xcode-workflows — в `references/xcode-workflows.md`.

### xcode MCP — симулятор и точечные прогоны (проект)

- xcode MCP — основной инструмент взаимодействия с iOS-симулятором
  (запуск/установка приложения, скриншоты, дерево UI, `DeviceInteraction*`)
  и ad-hoc прогонов тестов во время работы. Канонический гейт остаётся
  `make ios-test` (обе платформы, полный suite) — MCP дополняет точечными
  прогонами, не заменяет.
- Destination переключать ЯВНО (`XcodeSwitchRunDestination`) на канонические
  симуляторы — **по модели, не по UDID**: iPhone 11 или iPad Pro 11-inch
  (M5). Симулятор искать по имени (`xcrun simctl list devices`); если
  удалён — создать с тем же именем по актуальным `simctl list
  devicetypes` и runtime (UDID после пересоздания меняется — не
  канонизировать его в доках).
- **Gotcha JSON-проекта**: воркспейс открывать по пути
  `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts.xcodeproj/project.xcworkspace` —
  прямое открытие `.xcodeproj` даёт workspace без схем и destinations.
- **Gotcha RunSomeTests**: `testIdentifier` требует суффикс `()` (без него —
  «not found»); идентификаторы — `GetTestList` → grep `TEST_IDENTIFIER` по
  `fullTestListPath`. Результат синхронный: `counts` + `results[].state`.
- **Gotcha parked-агент**: полный `make ios-test` идёт ~20 мин (обе ноги
  iPhone+iPad, UI-часть 255 с iPhone / 284 с iPad по замеру 25.12.2026 —
  бюджет и тренды держит `scripts/ui_test_timing.py`). Пока он крутится,
  у ожидающего агента/монитора нулевой рост токенов и прогресса — это
  норма до ~40 мин, не считать зависанием и не останавливать прогон
  (инцидент ночи 10→11.12: вотчдог за 3 проверки дошёл до останова,
  4-я показала живой прогон).
- Диагностика упавших UI-тестов — `xcresulttool export attachments` по
  `xcresultBundlePath` из ответа: иерархия UI, фреймы элементов, видео.
  Связанные проектные gotcha'и стабильности UI-тестов — AGENTS.md, раздел iOS.

## First 60 seconds (triage template)

Прежде чем писать код, собери факты:

- **Цель**: новые тесты, миграция, flaky failures, производительность,
  CI-фильтрация или async-ожидание?
- **Факты**:
  - Версия Xcode/Swift и платформы
  - Тесты сейчас на XCTest, Swift Testing или и там, и там?
  - Failures детерминированные или flaky?
  - Тесты используют общие ресурсы (БД, файлы, сеть, глобальное состояние)?
- **Ветвление**:
  - повторяющиеся тесты → параметризованные тесты
  - шумные/flaky failures → known issue handling и изоляция
  - вопросы миграции → XCTest mapping и стратегия сосуществования
  - async callback сложность → continuation/await паттерны

## Routing map (читай нужный reference быстро)

- Базовые блоки тестов и организация suite'ов →
  `references/fundamentals.md`
- `#expect`, `#require`, throw expectations →
  `references/expectations.md`
- Traits, tags →
  `references/traits-and-tags.md`
- Test plans и фильтрация по тегам →
  `references/xcode-workflows.md` (раздел Test plans)
- Параметризованные тесты и комбинаторика →
  `references/parameterized-testing.md`
- Параллельное выполнение, `.serialized`, изоляция →
  `references/parallelization-and-isolation.md`
- Скорость тестов, детерминизм, предотвращение flaky →
  `references/performance-and-best-practices.md`
- Async-ожидания и callback bridging →
  `references/async-testing-and-waiting.md`
- Миграция с XCTest →
  `references/migration-from-xctest.md`
- Xcode workflows, диагностика, запуск через MCP →
  `references/xcode-workflows.md`
- Проектные конвенции (русские описания, фейки портов) →
  `references/project-conventions.md`
- UI-тесты: ожидания, сиды `UiTestSeeder`, платформенные обходы,
  скорость и бюджет → `references/ui-testing.md`
- Готовые примеры тестов для копипаста →
  `references/EXAMPLE.md`

## Common pitfalls → next best move

| Проблема | Решение |
|---|---|
| Повторяющиеся `testFooA/testFooB/...` | Заменить на один параметризованный `@Test(arguments:)` со struct-case |
| Пары «вход → ожидание» через `zip` или кортежи с 3+ полями | Заменить на struct-case с полями `let input/expected` |
| Optional'ы падают в поздних проверках | `try #require(...)` сразу после получения optional'а |
| Flaky интеграционные тесты на общей БД | Изолировать зависимости; in-memory репозитории; `.serialized` только как переходный шаг |
| Известные временные падения | Обернуть в `withKnownIssue` (см. `references/expectations.md`) |
| Отключенные тесты молча гниют | `.disabled("reason")` + `.bug(...)` (см. `references/traits-and-tags.md`) |
| Непонятные значения в failure diagnostics | Реализовать `CustomTestStringConvertible` для доменных типов |
| Test-plan include/exclude по именам | Использовать tags и tag-based фильтры |
| Комментарии над `#expect` вместо описания | Вынести описание в `@Test("...")` на русском |
| Bool-проверка через `== true` | Заменить на `#expect(condition)` / `#expect(!condition)` |
| Реальные зависимости или запросы в тестах | Подставить фейки портов (правило 11) |
| Do-catch вместо `#expect(throws:)` | Заменить на `#expect(throws: ErrorType) { ... }` |
| `private struct Case` для `@Test(arguments:)` не компилируется | Убрать `private` у struct-case (см. правило 7) |
| `DecodingError.keyNotFound` на модели с `var x = ""` | Синтезированный Codable **не подставляет** значения по умолчанию при decode: не-Optional поля обязательны в JSON теста, даже если в модели есть дефолт (`SE-0384` не реализован). Сверься с `CodingKeys` модели и включи все не-Optional ключи в тестовый JSON |
| UI-тест медленный или тапает «в середине анимации» | Прямой `waitForExistence`/`waitForNonExistence` → хелперы `XCUIElement+Waiting` (секундный пол системного ожидания), детали — `references/ui-testing.md` |
| UI-тест готовит состояние длинным UI-флоу | Сид `UiTestSeeder` по `-uiTest*` аргументам; UI-путь формы — только smoke-тест |

## Verification checklist

- [ ] Каждый тест проверяет одно поведение и имеет русское описание в `@Test`
- [ ] Предусловия используют `#require` где failure должен остановить тест
- [ ] Повторяющаяся логика параметризована, а не продублирована
- [ ] Тесты параллельно-безопасны или намеренно сериализованы с обоснованием
- [ ] Async-код ожидается через await, callback API обёрнуты безопасно
- [ ] Миграция оставляет неподдерживаемые XCTest-сценарии на XCTest
- [ ] Bool-проверки без `== true` / `== false`
- [ ] Реальные зависимости заменены фейками портов (мок-клиенты — для серверных запросов, если появятся)
- [ ] Комментарии в тестах минимальны (описание в `@Test` достаточно)
- [ ] UI-тест: ожидания через `XCUIElement+Waiting`, состояние — сидом `UiTestSeeder`, прогон в бюджете `ui_test_timing.py`

## References

- `references/fundamentals.md`
- `references/expectations.md`
- `references/traits-and-tags.md`
- `references/parameterized-testing.md`
- `references/parallelization-and-isolation.md`
- `references/performance-and-best-practices.md`
- `references/async-testing-and-waiting.md`
- `references/migration-from-xctest.md`
- `references/xcode-workflows.md`
- `references/project-conventions.md`
- `references/EXAMPLE.md`
