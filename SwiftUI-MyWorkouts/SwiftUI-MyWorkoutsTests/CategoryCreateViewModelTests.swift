import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `CategoryCreateViewModel` на in-memory репозитории ядра
/// (tasks.md 5.1, паритет `CategoryCreateViewModelTest.kt`): стартовая
/// генерация цвета от injectable генератора, дубликаты имени (trim+lowercase,
/// активные и архивные), hasChanges, сохранение create/update через
/// реактивную проверку исхода. Edit-режим здесь работает полностью —
/// оригинал загружается из реактивного списка (в отличие от
/// ExerciseCreateViewModel, Result-боксинг ядра не мешает).
@MainActor
struct CategoryCreateViewModelTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры

    private func makeRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }

    private func firstCategories(of repository: RoomWorkoutDataRepository) async -> [SharedKit.Category] {
        let value = await FlowCollectors.firstFlowValue(of: repository.categories())
        return (value as? NSArray) as? [SharedKit.Category] ?? []
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = CategoryCreateViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    /// Вставляет категорию и возвращает её id.
    @discardableResult
    private func addCategory(
        _ repository: RoomWorkoutDataRepository,
        name: String,
        colorArgb: Int32
    ) async throws -> Int64 {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.addCategory(name: name, colorArgb: colorArgb) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        let categories = await firstCategories(of: repository)
        return try #require(categories.first { $0.name == name }?.id, "Категория «\(name)» не появилась")
    }

    /// Заглушка генератора цвета с записью аргументов (паритет инжекта
    /// lambda-стаба в Android-VM): 1-й вызов — 42, последующие — 77.
    private final class StubColorGenerator {
        private(set) var calls: [[Int32]] = []
        private var callCount = 0

        func generate(_ existingColors: [Int32]) -> Int32 {
            calls.append(existingColors)
            callCount += 1
            return callCount == 1 ? 42 : 77
        }
    }

    // MARK: - Генерация цвета

    /// Стартовый цвет create-режима генерируется при первой эмиссии списка
    /// категорий от injectable генератора (паритет ветки create в collect).
    @Test("Стартовый цвет create-режима сгенерирован при первой эмиссии от injectable генератора")
    func initialColorGeneratedFromInjectableGenerator() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )

        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Первая эмиссия сгенерировала стартовый цвет (1-й вызов заглушки)"
        )
        #expect(stub.calls.count == 1, "Цвет сгенерирован ровно один раз (переэмиссии не дёргают)")
    }

    /// Генератор получает цвета всех известных категорий (стандартный набор
    /// prepopulate) — вход hue-кольца (паритет generateColor).
    @Test("Генератор получает цвета всех известных категорий")
    func generatorReceivesKnownCategoryColors() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )

        try await waitUntil(
            { [viewModel] in !stub.calls.isEmpty },
            "Генератор вызван при первой эмиссии"
        )
        let input = try #require(stub.calls.first, "Аргумент генератора зафиксирован")
        #expect(
            input.contains(Int32(bitPattern: 0xFFFF_5252)),
            "Вход содержит цвет стандартной PUSH (hue-кольцо от всех известных)"
        )
        #expect(input.count == 5, "Стандартный набор — 5 категорий")
    }

    /// onRegenerateColorClick регенерирует цвет от известных категорий и
    /// сбрасывает ошибку сохранения (паритет onRegenerateColorClick).
    @Test("Регенерация цвета — новый вызов генератора и сброс ошибки сохранения")
    func regenerateColorCallsGeneratorAndResetsSaveError() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )
        viewModel.uiState.isSaveError = true // тестовый seam

        viewModel.onRegenerateColorClick()

        #expect(viewModel.uiState.colorArgb == 77, "Регенерация — 2-й вызов заглушки")
        #expect(!viewModel.uiState.isSaveError, "Регенерация сбрасывает isSaveError")
    }

    /// hasChanges в create-режиме: имя после trim и цвет по значению
    /// (паритет updateState; measuredBy в формуле нет).
    @Test("hasChanges считается по имени и цвету относительно стартовой линии")
    func hasChangesTracksNameAndColor() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )
        #expect(!viewModel.uiState.hasChanges, "Стартовая линия: blank-имя и стартовый цвет")

        viewModel.onNameChange(text: "Пресс")
        #expect(viewModel.uiState.hasChanges, "Имя отличается от стартовой линии")

        viewModel.onNameChange(text: "   ")
        #expect(!viewModel.uiState.hasChanges, "Blank-имя совпадает со стартовой линией")

        viewModel.onRegenerateColorClick()
        #expect(viewModel.uiState.hasChanges, "Цвет отличается от стартового по значению")
    }

    // MARK: - Валидация дубликатов

    /// Дубликат имени — trim+lowercase без учёта регистра, по активным
    /// категориям (паритет isDuplicateName; стандартный набор — PUSH/PULL/…).
    @Test("canSave блокируется дубликатом имени без учёта регистра")
    func duplicateNameBlocksSaveCaseInsensitive() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )

        viewModel.onNameChange(text: "PULL")
        try await waitUntil(
            { viewModel.uiState.isDuplicateName },
            "Существующее имя помечено дублем"
        )
        #expect(!viewModel.uiState.canSave, "Дубликат блокирует сохранение")

        viewModel.onNameChange(text: "  push  ")
        try await waitUntil(
            { viewModel.uiState.isDuplicateName && viewModel.uiState.name == "  push  " },
            "Дубликат ловится по trim+lowercase (сырой ввод сохраняется)"
        )
        #expect(!viewModel.uiState.canSave, "Trim+lowercase дубликат блокирует сохранение")

        viewModel.onNameChange(text: "Пресс")
        try await waitUntil(
            { !viewModel.uiState.isDuplicateName },
            "Уникальное имя не дубль"
        )
        #expect(viewModel.uiState.canSave, "Уникальное имя + цвет — canSave true")
    }

    /// Blank-имя блокирует сохранение независимо от дублей (паритет canSave).
    @Test("Blank-имя блокирует сохранение")
    func blankNameBlocksSave() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )

        viewModel.onNameChange(text: "   ")

        #expect(!viewModel.uiState.canSave, "Blank-имя — canSave false")
        #expect(!viewModel.uiState.isDuplicateName, "Blank-имя не проверяется на дубликаты")
    }

    // MARK: - Сохранение (create)

    /// save создаёт категорию с цветом пикера и вызывает onSaved (паритет
    /// create-ветки save; исход проверяется реактивно — бокс Result
    /// непрозрачен, DatabaseInteropSmokeTests.swift:44-48).
    @Test("save создаёт категорию с цветом пикера и вызывает onSaved")
    func saveCreatesCategoryAndCallsOnSaved() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let analytics = RecordingAnalyticsProvider()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: analytics,
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )

        viewModel.onNameChange(text: "Грудь")
        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }

        try await waitUntil(
            { onSavedCalled },
            "Успешное сохранение вызывает onSaved (навигация назад)"
        )
        let categories = await firstCategories(of: repository)
        let saved = try #require(categories.first { $0.name == "Грудь" }, "Категория появилась в реактивном списке")
        #expect(saved.colorArgb == 42, "Цвет пикера сохранён")
        #expect(saved.isCustom, "Созданная категория — пользовательская")
        #expect(analytics.hasUserAction(.CREATE_CATEGORY), "Создание — user_action CREATE_CATEGORY")
    }

    /// save при canSave false не выполняется (guard, паритет save).
    @Test("save при дубликате имени не выполняется (guard canSave)")
    func saveWithDuplicateNameDoesNotCallOnSaved() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.colorArgb == 42 },
            "Стартовый цвет сгенерирован"
        )
        viewModel.onNameChange(text: "PULL")
        try await waitUntil(
            { viewModel.uiState.isDuplicateName },
            "Дубликат помечен"
        )

        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }

        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(!onSavedCalled, "canSave false — сохранение не выполняется")
    }

    // MARK: - Редактирование

    /// Edit-режим: предзаполнение имени и цвета из реактивного списка, canSave
    /// false без изменений (паритет edit-ветки collect).
    @Test("Edit-режим предзаполняет имя и цвет загруженной категории")
    func editModePrefillsFromReactiveList() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(
            repository,
            name: "Спина",
            colorArgb: Int32(bitPattern: 0xFF44_8AFF)
        )
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            categoryId: categoryId,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )

        try await waitUntil(
            { viewModel.uiState.name == "Спина" },
            "Имя предзаполнено из реактивного списка"
        )
        #expect(viewModel.uiState.isEditMode, "Экран в режиме редактирования")
        #expect(viewModel.uiState.colorArgb == Int32(bitPattern: 0xFF44_8AFF), "Цвет предзаполнен исходным")
        #expect(!viewModel.uiState.hasChanges, "Предзаполненная форма — изменений нет")
        #expect(!viewModel.uiState.canSave, "Без изменений сохранение недоступно")
        #expect(stub.calls.isEmpty, "В edit-режиме стартовая генерация цвета не выполняется")
    }

    /// Edit-режим: переименование сохраняется updateCategory по id оригинала
    /// (паритет edit-ветки save).
    @Test("Edit-режим сохраняет переименование категории по id оригинала")
    func editModeSavesRenameById() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(
            repository,
            name: "Спина",
            colorArgb: Int32(bitPattern: 0xFF44_8AFF)
        )
        let stub = StubColorGenerator()
        let analytics = RecordingAnalyticsProvider()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            categoryId: categoryId,
            analyticsProvider: analytics,
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.name == "Спина" },
            "Оригинал загружен"
        )

        viewModel.onNameChange(text: "Широчайшие")
        #expect(viewModel.uiState.hasChanges, "Переименование — изменение")

        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }

        try await waitUntil(
            { onSavedCalled },
            "Успешное обновление вызывает onSaved"
        )
        let categories = await firstCategories(of: repository)
        let renamed = try #require(
            categories.first { $0.id == categoryId },
            "Категория с тем же id в реактивном списке"
        )
        #expect(renamed.name == "Широчайшие", "Переименование сохранено")
        #expect(analytics.hasUserAction(.EDIT_CATEGORY), "Обновление — user_action EDIT_CATEGORY")
    }

    /// Дубликаты в edit-режиме исключают саму редактируемую категорию
    /// (паритет existing.id != original?.id).
    @Test("Дубликаты в edit-режиме исключают саму редактируемую категорию")
    func duplicateCheckExcludesEditedCategory() async throws {
        let repository = makeRepository()
        let categoryId = try await addCategory(
            repository,
            name: "Спина",
            colorArgb: Int32(bitPattern: 0xFF44_8AFF)
        )
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            categoryId: categoryId,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )
        try await waitUntil(
            { viewModel.uiState.name == "Спина" },
            "Оригинал загружен"
        )

        viewModel.onNameChange(text: "Спина")
        try await waitUntil(
            { !viewModel.uiState.isDuplicateName },
            "Собственное имя категории — не дубль"
        )

        viewModel.onNameChange(text: "pull")
        try await waitUntil(
            { viewModel.uiState.isDuplicateName },
            "Чужое имя — дубль"
        )
        #expect(!viewModel.uiState.canSave, "Дубликат блокирует сохранение")
    }

    /// Отсутствующая категория edit-режима — isCategoryMissing, сохранение
    /// недостижимо (паритет isCategoryMissing guard).
    @Test("Отсутствующая категория edit-режима делает сохранение недостижимым")
    func missingCategoryDisablesSave() async throws {
        let repository = makeRepository()
        let stub = StubColorGenerator()
        let viewModel = CategoryCreateViewModel(
            repository: repository,
            categoryId: 999_999,
            analyticsProvider: NoopAnalyticsProvider(),
            categoryColorGenerator: { stub.generate($0) }
        )

        try await waitUntil(
            { viewModel.uiState.isCategoryMissing },
            "Категории нет в реактивном списке — isCategoryMissing"
        )
        #expect(!viewModel.uiState.canSave, "Guard isCategoryMissing блокирует сохранение")
    }
}

/// Тесты порта `CategoryColorGenerator` (tasks.md 5.1 — порт из `:app` в Swift,
/// решение зафиксировано в tasks.md): hue-кольцо pickCategoryHue с injectable
/// случайностью и упаковка HSV→ARGB без android.graphics.Color (паритет
/// `CategoryColorGeneratorTest.kt`).
struct CategoryColorGeneratorTests {
    /// Константный источник случайности — детерминизм теста.
    private func constantRandom(_ value: Double) -> () -> Double {
        { value }
    }

    /// Пустой список — hue напрямую из injectable случайности (паритет
    /// pickCategoryHue ветки empty).
    @Test("Пустой список hue — значение из injectable случайности")
    func emptyExistingHuesReturnsRandomHue() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [], random: constantRandom(0.5))
        #expect(hue == 180, "random() = 0.5 → 0.5 × 360 = 180")
    }

    /// Один существующий hue — случай внутри центрального участка зазора,
    /// отступ ≥ 15° от соседа (паритет largest gap-ветки).
    @Test("Один существующий hue — hue внутри наибольшего зазора с отступом 15°")
    func singleExistingHuePicksInsideLargestGap() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [120], random: constantRandom(0.5))
        #expect(hue == 300, "Зазор [120, 480) = 360°: 120 + 15 + 0.5 × (360 − 30) = 300")
    }

    /// Два существующих hue — первый максимальный зазор (строгое «больше»
    /// в обходе, паритет tie-break Kotlin).
    @Test("Два существующих hue — первый максимальный зазор")
    func twoExistingHuesPickFirstLargestGap() {
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: [0, 180], random: constantRandom(0.5))
        #expect(hue == 90, "Зазоры равны (180°), первый побеждает: 0 + 15 + 0.5 × 150 = 90")
    }

    /// Граница гарантии: наибольший зазор ровно 30° = 2 × 15° — случайная
    /// ширина нулевая, hue в центре зазора (паритет условия ≥ 2 × MIN_HUE_OFFSET).
    @Test("Зазор ровно 30° — hue в центре зазора при любом random")
    func thirtyDegreeGapPicksCenterRegardlessOfRandom() {
        let evenlyTwelve = (0 ..< 12).map { Double($0) * 30 }
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: evenlyTwelve, random: constantRandom(0.9))
        #expect(hue == 15, "Первый зазор [0, 30): 0 + 15 + 0.9 × 0 = 15")
    }

    /// Все зазоры меньше 30° — центр наибольшего зазора без случайности
    /// (паритет center-ветки; повторы допустимы).
    @Test("Все зазоры меньше 30° — центр наибольшего зазора")
    func smallGapsPickCenterOfLargestGap() {
        // 30 hue через 12° (паритет входа Android-теста: целые градусы —
        // зазоры равны точно и tie-break «первый максимальный» устойчив
        // к float-шуму делимого 360/13)
        let evenlySpacedThirty = (0 ..< 30).map { Double($0) * 12 }
        let hue = CategoryColorGenerator.pickCategoryHue(existingHues: evenlySpacedThirty, random: constantRandom(0.5))
        #expect(hue == 6, "Все зазоры 12° — центр первого (наибольшего) зазора")
    }

    /// Извлечение hue — порт android.graphics.Color.colorToHSV: базовые цвета.
    @Test("argbToHue извлекает hue базовых цветов (красный 0, зелёный 120, синий 240)")
    func argbToHueExtractsPrimaryHues() {
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFFFF_0000)) == 0, "Красный — hue 0")
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFF00_FF00)) == 120, "Зелёный — hue 120")
        #expect(CategoryColorGenerator.argbToHue(argb: Int32(bitPattern: 0xFF00_00FF)) == 240, "Синий — hue 240")
    }

    /// Упаковка HSV→ARGB — порт android.graphics.Color.HSVToColor: hue 180,
    /// фиксированные S/V 0.55 → alpha 0xFF и компоненты p/q/v.
    @Test("hsvToArgb упаковывает hue 180 с фиксированными S/V в непрозрачный ARGB")
    func hsvToArgbPacksHsvIntoOpaqueArgb() {
        let color = CategoryColorGenerator.hsvToArgb(h: 180, s: 0.55, v: 0.55)
        let bits = UInt32(bitPattern: color)
        #expect((bits >> 24) & 0xFF == 0xFF, "Alpha непрозрачный (0xFF)")
        #expect((bits >> 16) & 0xFF == 63, "Красная компонента p = v × (1 − s)")
        #expect((bits >> 8) & 0xFF == 140, "Зелёная компонента v")
        #expect(bits & 0xFF == 140, "Синяя компонента v")
    }

    /// Сквозной сценарий генерации: цвет стандартной PUSH (hue 0) — вход
    /// hue-кольца, новый hue с отступом 15°, результат упакован с alpha 0xFF.
    /// Обратное извлечение hue — с допуском: 8-битная квантизация компонент
    /// ARGB даёт погрешность до ~1°.
    @Test("generateCategoryColor учитывает hue существующих цветов и упаковывает результат")
    func generateCategoryColorUsesExistingHuesAndPacksArgb() {
        let pushRed = Int32(bitPattern: 0xFFFF_5252)
        let color = CategoryColorGenerator.generateCategoryColor(existingColors: [pushRed], random: constantRandom(0.0))

        #expect(
            abs(CategoryColorGenerator.argbToHue(argb: color) - 15) < 1,
            "Красный (hue 0) → 0 + 15 + 0 × (360 − 30), допуск квантизации < 1°"
        )
        #expect((UInt32(bitPattern: color) >> 24) & 0xFF == 0xFF, "Alpha непрозрачный")
    }
}
