import SharedKit
import Testing

/// Собирает первую эмиссию Flow и завершает сбор ошибкой: Room-Flow
/// никогда не завершается сам — collect с ожиданием полного завершения
/// зависнет тест (tasks.md 2.2). Ошибка завершения collect — ожидаемая
/// часть механизма: emit, завершившийся ошибкой, останавливает upstream.
private final class FirstValueCollector: NSObject, FlowCollector {
    private static let stopError = NSError(
        domain: "DatabaseInteropSmokeTests.FirstValueCollector",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Сбор остановлен после первой эмиссии"]
    )

    private let firstEmitted = DispatchSemaphore(value: 0)
    private(set) var firstValue: Any?

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        if firstValue == nil {
            firstValue = value
            firstEmitted.signal()
        }
        completionHandler(Self.stopError)
    }

    /// Ожидает первую эмиссию; `true` — значение пришло.
    func waitForFirst(timeout: TimeInterval) -> Bool {
        firstEmitted.wait(timeout: .now() + timeout) == .success
    }
}

/// In-memory БД ядра на симуляторе через SharedKit-интероп — tasks.md 2.2
/// (design D2/D6): prepopulate стандартного набора при первом открытии и
/// CRUD-смоук через `RoomWorkoutDataRepository`. In-memory — тест не
/// затирает данные приложения на симуляторе (паритет androidTest-фикстур).
///
/// Особенность интеропа (проверено прогоном): suspend-методы, возвращающие
/// Kotlin `Result`, приходят в completionHandler неразвёрнутыми — первым
/// аргументом идёт бокс `Result` без экспортированного API (достать значение
/// из Swift нельзя). Поэтому исход addEntry проверяется не по Result, а по
/// реактивному списку записей `entries()` — это и есть контракт смоука.
struct DatabaseInteropSmokeTests {
    private static let waitTimeout: TimeInterval = 30

    // MARK: - Фикстуры

    /// In-memory БД поверх маркера `IosPlatformContext` (2.1) со стандартным
    /// набором (13 позиций) для prepopulate.
    private func makeDatabase() -> WorkoutDatabase {
        WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: StandardExercisesKt.standardExercises()
        )
    }

    /// Первая эмиссия Flow: стаб-коллектор сохраняет значение и завершает
    /// сбор ошибкой; await дожидается завершения collect (мост continuation
    /// вместо XCTestExpectation).
    private func firstValue(of flow: any Flow) async -> Any? {
        let collector = FirstValueCollector()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            flow.collect(collector: collector) { _ in
                continuation.resume()
            }
        }
        #expect(
            collector.waitForFirst(timeout: Self.waitTimeout),
            "Flow не эмитил первое значение за \(Self.waitTimeout) с"
        )
        return collector.firstValue
    }

    // MARK: - 2.2

    /// Prepopulate при первом открытии in-memory БД: 13 упражнений и
    /// 5 стандартных категорий (паритет androidTest-фикстур `:shared`).
    @Test("Первое открытие in-memory БД prepopulate-ит стандартный набор: 13 упражнений и 5 категорий")
    func createInMemoryPrepopulatesStandardSet() async throws {
        let database = makeDatabase()
        let repository = RoomWorkoutDataRepository(
            database: database,
            standardExercises: StandardExercisesKt.standardExercises()
        )

        var exerciseCount = 0
        var loadError: Error?
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            database.exerciseDao().getAll { entities, error in
                loadError = error
                exerciseCount = entities?.count ?? 0
                continuation.resume()
            }
        }
        try #require(loadError == nil, "getAll упал: \(String(describing: loadError))")
        #expect(exerciseCount == 13, "Prepopulate упражнений не отработал")

        let categories = try #require(
            await firstValue(of: repository.categories()) as? NSArray,
            "Список категорий должен быть прочитан"
        )
        #expect(categories.count == 5, "Prepopulate категорий не отработал")
    }

    /// CRUD-смоук через `RoomWorkoutDataRepository`: addEntry сохраняет
    /// валидную запись (REPS-упражнение: sets=3, reps=10 — по контракту
    /// EntryValidator), entries() эмитит её первой эмиссией.
    @Test("addEntry сохраняет валидную запись, entries() эмитит её первой эмиссией")
    func addEntryAppearsInEntriesFlow() async throws {
        let database = makeDatabase()
        let repository = RoomWorkoutDataRepository(
            database: database,
            standardExercises: StandardExercisesKt.standardExercises()
        )

        // Первое упражнение каталога (id 1 — «Pull-ups», REPS);
        // из @Sendable-замыкания DAO наружу уходят только Sendable-значения
        var firstExerciseId: Int64 = 0
        var firstExerciseName = ""
        var loadError: Error?
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            database.exerciseDao().getAll { entities, error in
                loadError = error
                firstExerciseId = entities?.first?.id ?? 0
                firstExerciseName = entities?.first?.name as String? ?? ""
                continuation.resume()
            }
        }
        try #require(loadError == nil, "getAll упал: \(String(describing: loadError))")
        try #require(firstExerciseId > 0, "Каталог пуст после prepopulate")

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: firstExerciseId,
            workoutId: nil,
            date: now,
            sets: 3,
            reps: 10,
            weightKg: nil,
            durationSec: nil,
            comment: nil,
            createdAt: now,
            modifiedAt: now
        )

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            repository.addEntry(entry: entry) { _, _ in continuation.resume() }
        }

        let items = try #require(
            await firstValue(of: repository.entries()) as? NSArray,
            "Список записей должен быть прочитан"
        )
        #expect(items.count == 1, "После addEntry список записей должен содержать 1 элемент")
        let item = try #require(items.firstObject as? EntryListItem)
        #expect(item.exerciseName == firstExerciseName, "Запись привязана не к тому упражнению")
        #expect(item.sets == 3, "Наборы записи не совпали с сохранёнными")
    }
}
