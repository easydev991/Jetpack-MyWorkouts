# Project Conventions

## Когда применять

Используй этот файл при написании тестов для iOS-проекта. Здесь
собраны специфичные конвенции проекта, которые дополняют общие правила Swift
Testing.

## 1. Русские описания тестов

Каждый тест **обязательно** должен иметь описание на русском языке в аннотации
`@Test("...")`.

- Описание должно быть кратким и понятным.
- Формулировка: что именно тестируется / что должно произойти.
- Не используй комментарии (`//`) над `#expect` — вынеси смысл в `@Test`.
- Примеры в общих reference-файлах skill могут быть на английском — это
  иллюстрации API; в проектном коде описание — только на русском.

```swift
// ✅ Правильно
@Test("Должен возвращать правильный результат для валидных данных")
func validInputReturnsResult() {
    let result = service.process(data: validData)
    #expect(result.isSuccess)
}

// ❌ Неправильно — нет описания, комментарий вместо него
@Test
func validInputReturnsResult() {
    let result = service.process(data: validData)
    // Ожидаем успешный результат
    #expect(result.isSuccess)
}
```

## 2. Импорты в тестах

- `@testable import SwiftUI_MyWorkouts` — типы app-таргета (ViewModel и т.п.).
- `import SharedKit` — типы KMP-ядра (модели, репозитории, порты).

Образец импорт-блока — как во всех тестах (например,
`MainViewModelTests.swift:1–3`):

```swift
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing
```

## 3. Bool-проверки

**Запрещено** использовать равенство для Bool значений.

```swift
// ❌ Неправильно
#expect(result.isValid == true)
#expect(hasAccess == false)

// ✅ Правильно
#expect(result.isValid)
#expect(!hasAccess)
```

## 4. Работа с опционалами

- Значение, которое используется дальше в тесте, разворачивай через
  `try #require()` — при неудаче тест сразу остановится.
- Проверки на nil (`#expect(error == nil)`) и сравнения опционалов, значение
  которых дальше не нужно, допустимы в `#expect`.

```swift
// ✅ Правильно — значение нужно дальше
let value = try #require(optionalValue)
#expect(value == expected)

// ✅ Правильно — проверка на nil (аналог XCTAssertNil)
#expect(error == nil)

// ❌ Неправильно, если значение нужно дальше — тест не остановится,
//    диагностика беднее
#expect(optionalValue == expected)
```

## 5. Параметризованные тесты — struct-case

Для пар «вход → ожидаемый результат» создавай отдельную структуру-кейс внутри
suite. Для маппинг-тестов — struct-case; кортеж допустим только для тривиальной
пары из двух значений, `zip` не используй.

```swift
@Suite("Тесты маппинга")
struct EnumTests {
    struct ItemClassCase {
        let rawValue: String
        let expected: ItemClass?
    }

    @Test("Маппинг ItemClass", arguments: [
        ItemClassCase(rawValue: "genp", expected: .genericPassword),
        ItemClassCase(rawValue: "cert", expected: nil)
    ])
    func itemClass(testCase: ItemClassCase) {
        #expect(ItemClass(rawValue: testCase.rawValue) == testCase.expected)
    }
}
```

- Имя: `{ЧтоТестируем}Case`, параметр функции — `testCase`.
- Неопциональное `expected` + `try #require` в теле, если nil невозможен.
- Полные правила и расширенный пример — в `parameterized-testing.md`
  (раздел Struct-case).

## 6. Асинхронные тесты

- Добавляй `throws` если в тесте есть `try`.
- Не добавляй `throws` если нет `try`.
- Добавляй `async` для асинхронных тестов.
- Не добавляй `async` если в тесте нет `await`.

```swift
@Test("Должен загружать данные")
func fetchesData() async throws {
    let data = try await service.fetchData()
    #expect(!data.isEmpty)
}

@Test("Должен синхронно валидировать")
func validatesInput() {
    let result = service.validate(input: "test")
    #expect(result.isValid)
}
```

## 7. Фейки портов/зависимостей вместо реальных реализаций

Приложение offline-only — серверных клиентов нет. Вместо реальных
реализаций подставляй фейки портов через constructor-injection VM.
Никаких реальных реализаций и реальных запросов в тестах.

- Общие фейки для ViewModel-тестов: `RecordingAnalyticsProvider`
  (записывает события аналитики для последующих проверок),
  `NoopCrashReporter`, `FakeVisibilityStore`.
- Приватные моки портов телеметрии живут внутри
  `TelemetryPortsTests.swift` (`MockFirebaseAnalyticsLogging`,
  `MockCrashlyticsRecording`, `MockReviewRequesting`).
- Если появятся серверные клиенты — для их запросов используй только
  мок-клиенты, вынесенные в общие файлы тестовой папки.
- Общая фабрика in-memory репозитория для unit-тестов:
  `TestRepositories.makeRepository()` (`TestRepositories.swift`) —
  стандартные упражнения + `createInMemory` +
  `RoomWorkoutDataRepository`; не дублируй её приватными хелперами в
  отдельных тестовых файлах (другое тело — отдельная функция, как
  `makeOverviewRepository()` в `StatsViewModelTests`).

```swift
// SwiftUI-MyWorkoutsTests/ExercisesViewModelTests.swift — общий фейк порта
final class RecordingAnalyticsProvider: AnalyticsProvider {
    private(set) var events: [AnalyticsEvent] = []

    func log(event: AnalyticsEvent) {
        events.append(event)
    }
}
```

## 8. Структура тестовых файлов

- **Один тестовый файл на модуль/сервис**.
- Имя файла: `{ServiceName}Tests.swift` (например, `ItemServiceTests.swift`).
- Group'ы в Xcode проекте не обязательны, но файлы должны лежать в
  тестовой папке проекта.

## 9. Запуск тестов

Приоритет запуска и gotcha'и — `xcode-workflows.md`
(раздел «Запуск тестов (project workflow)»); контракт — SKILL.md
(«Запуск тестов»).

## 10. Комментарии в тестах

Комментарии в тестах минимальны: основной смысл — в `@Test("...")`,
комментарии над `#expect` не нужны (см. §1).

## Checklist

- [ ] У каждого теста есть русское описание в `@Test("...")`
- [ ] Нет `== true` / `== false` для Bool
- [ ] Optional'ы развёрнуты через `try #require()`
- [ ] `throws`/`async` проставлены корректно
- [ ] Реальные зависимости заменены фейками портов (см. §7)
- [ ] Один тестовый файл на модуль
- [ ] Минимум комментариев (смысл в `@Test`)
