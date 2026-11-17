# Примеры unit-тестов

## When to use this reference

Use when you need a ready-made test skeleton (suite, struct-case, mock client, async test) to copy into a new test file.

## Базовый синтаксис с русским описанием

```swift
import Testing

@Test("Должен возвращать правильный результат для валидных данных")
func validInputReturnsResult() throws {
    let optionalValue = try #require(someOptional)
    #expect(optionalValue == expectedValue)
}
```

## Проверка конкретных ошибок

```swift
import Testing

@Test("Должен выбрасывать ошибку для несуществующего пользователя")
func throwsForUnknownUser() {
    #expect(throws: MyServiceError.userNotFound) {
        try service.someMethod()
    }
}
```

## Параметризованные тесты

Простой вход без пары «ожидание» (утверждение зависит от входа, а не фиксировано):

```swift
import Testing

@Test("Должен возвращать непустой результат для каждого входа", arguments: ["value1", "value2", "value3", "value4"])
func processesValues(input: String) {
    let result = service.processValue(input)
    #expect(!result.isEmpty)
}
```

Пары «вход → ожидание» — через отдельную структуру-кейс (проектный стандарт):

```swift
import Testing

@Suite("Тесты форматирования дней недели")
struct DayFormatterTests {
    struct DayLabelCase {
        let day: Day
        let expected: String
    }

    @Test(
        "Должен форматировать день недели",
        arguments: [
            DayLabelCase(day: .monday, expected: "Понедельник"),
            DayLabelCase(day: .friday, expected: "Пятница")
        ]
    )
    func dayLabel(testCase: DayLabelCase) {
        #expect(format(testCase.day) == testCase.expected)
    }
}
```

## Bool-проверки (правильно и неправильно)

Контраст ❌/✅ и правило — в `project-conventions.md` §3 («Bool-проверки»).

## Пример с мок-клиентом

Иллюстрация API на случай будущих серверных запросов — в проекте их пока
нет (offline-only): вместо мок-клиентов используй фейки портов
(`project-conventions.md`, §7).

```swift
import Testing

final class MockAuthClient: AuthClientProtocol {
    var shouldSucceed = true
    var capturedRequests: [AuthRequest] = []

    func authenticate(_ request: AuthRequest) async throws -> AuthResponse {
        capturedRequests.append(request)
        if shouldSucceed {
            return AuthResponse(token: "mock-token", userId: "123")
        } else {
            throw AuthError.invalidCredentials
        }
    }
}

@Test("Должен возвращать токен при успешной аутентификации")
func successfulAuthReturnsToken() async throws {
    let mockClient = MockAuthClient()
    mockClient.shouldSucceed = true
    let service = AuthService(client: mockClient)

    let response = try await service.login(email: "test@example.com", password: "123456")

    #expect(response.token == "mock-token")
    #expect(mockClient.capturedRequests.count == 1)
}
```

## Асинхронный тест

```swift
import Testing

// Мок по образцу MockAuthClient (см. «Пример с мок-клиентом»).
final class MockItemClient: ItemClientProtocol {
    var items: [Item] = []
    func fetchItems() async throws -> [Item] { items }
}

@Test("Должен загружать список элементов")
func fetchesItems() async throws {
    let mockClient = MockItemClient()
    mockClient.items = [Item(name: "Тест 1"), Item(name: "Тест 2")]
    let service = ItemService(client: mockClient)

    let items = try await service.fetchItems()

    #expect(items.count == 2)
}
```

## Пример неправильный (избыточные комментарии)

```swift
@Test
func rejectsUserUnder18() {
    let result = service.validateUser(email: "test@example.com", age: 17)
    // Ожидаем false из-за возраста
    #expect(!result)
}
```

## Пример правильный (самодокументирующийся код)

```swift
@Test("Должен отклонять пользователей младше 18 лет")
func rejectsUserUnder18() {
    let result = service.validateUser(email: "test@example.com", age: 17)
    #expect(!result)
}
```
