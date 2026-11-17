import SharedKit
import Testing

/// Тесты дискриминатора constraint-нарушений и pre-check-пути удаления
/// (tasks.md 2.4, design D6). Без реальной гонки дискриминатор через
/// публичный API репозитория недостижим — pre-check `countByExerciseId`
/// перехватывает FK-сценарий, поэтому тест (1) зовёт дискриминатор напрямую
/// со сфабрикованными сообщениями. Тест (2) — рантайм pre-check-путь,
/// паритет Android-теста `RoomWorkoutDataRepositoryTest
/// .deleteExercise_withCustomExerciseHavingEntries_returnsFailure_andNothingIsDeleted`.
struct ConstraintViolationTests {
    // MARK: - Тест 1: прямой дискриминатор со сфабрикованными сообщениями

    @Test("Сообщение FOREIGN KEY constraint failed распознаётся как constraint-нарушение")
    func fkMessageIsRecognizedAsConstraintViolation() {
        let fk = SQLiteException(message: "FOREIGN KEY constraint failed")
        #expect(
            ConstraintViolation_iosKt.isConstraintViolation(exception: fk),
            "Сообщение FOREIGN KEY constraint failed должно распознаваться как constraint-нарушение"
        )
    }

    @Test("Не-констрейнт сообщение не распознаётся как constraint-нарушение")
    func nonConstraintMessageIsNotRecognizedAsConstraintViolation() {
        let disk = SQLiteException(message: "disk I/O error")
        #expect(
            !ConstraintViolation_iosKt.isConstraintViolation(exception: disk),
            "Не-констрейнт сообщение не должно распознаваться как constraint-нарушение"
        )
    }

    // MARK: - Тест 2: рантайм pre-check deleteExercise на симуляторе

    @Test("Удаление упражнения со связанными записями возвращает LinkedEntriesDeletionFailure и ничего не удаляет")
    func deleteExerciseWithLinkedEntriesReturnsLinkedEntriesFailureAndKeepsData() async throws {
        let exercises = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: exercises
        )
        let repository = RoomWorkoutDataRepository(database: database, standardExercises: exercises)

        // Given — пользовательское упражнение с одной записью (паритет Android).
        // suspend-Result приходит неразвёрнутым боксом без публичного API
        // (проверено прогоном 2.2/2.4, см. DatabaseInteropSmokeTests) — id
        // вставленных строк добираются из реактивных списков Flow.
        let newExercise = Exercise(
            id: 0,
            name: "Становая тяга",
            category: "PULL",
            isCustom: true,
            comment: nil,
            createdAt: 1_700_000_000_000,
            measuredBy: .reps,
            isArchived: false,
            iconNumber: nil
        )
        _ = try await repoCall {
            repository.addExercise(exercise: newExercise, completionHandler: $0)
        }
        let catalog = await firstEmission(repository.exercises(query: "")) as? [Exercise]
        let customId = try #require(
            catalog?.first { $0.name == "Становая тяга" }?.id,
            "Упражнение «Становая тяга» не появилось в каталоге после вставки"
        )

        let entry = ExerciseEntry(
            id: 0,
            exerciseId: customId,
            workoutId: nil,
            date: 1_700_000_000_000,
            sets: 5,
            reps: KotlinInt(int: 5),
            weightKg: KotlinDouble(double: 100.0),
            durationSec: nil,
            comment: nil,
            createdAt: 1,
            modifiedAt: 1
        )
        _ = try await repoCall {
            repository.addEntry(entry: entry, completionHandler: $0)
        }
        let entriesBefore = await firstEmission(repository.entries()) as? [EntryListItem]
        let entryId = try #require(
            entriesBefore?.first?.id,
            "Запись не появилась в списке после вставки"
        )

        // When — исход deleteExercise: failure приходит либо NSError'ом,
        // либо неразвёрнутым Result-боксом (тогда класс исключения виден в
        // описании бокса «Failure(...LinkedEntriesDeletionException...)»)
        var deleteError: Error?
        var deleteOutcome: Any?
        do {
            deleteOutcome = try await repoCall {
                repository.deleteExercise(id: customId, completionHandler: $0)
            }
        } catch {
            deleteError = error
        }
        let linkedViaError = deleteError.map { ($0 as NSError).kotlinException is LinkedEntriesDeletionException } == true
        let linkedViaBox = deleteOutcome.map { String(describing: $0).contains("LinkedEntriesDeletionException") } == true
        #expect(
            linkedViaError || linkedViaBox,
            "Ожидается Result.failure с LinkedEntriesDeletionException: error=\(String(describing: deleteError)), outcome=\(String(describing: deleteOutcome))"
        )

        // Then — и ничего не удалено (паритет Android-ассертов)
        let catalogAfter = try #require(
            await firstEmission(repository.exercises(query: "")) as? [Exercise],
            "Каталог упражнений после FK-отказа должен быть прочитан"
        )
        #expect(
            catalogAfter.contains { $0.id == customId } == true,
            "Упражнение должно остаться после FK-отказа"
        )
        let entriesAfter = try #require(
            await firstEmission(repository.entries()) as? [EntryListItem],
            "Записи после FK-отказа должны быть прочитаны"
        )
        #expect(
            entriesAfter.contains { $0.id == entryId } == true,
            "Связанная запись должна остаться после FK-отказа"
        )
    }

    // MARK: - Хелперы бриджа suspend/Flow → теста

    /// Мост suspend-метода репозитория в async (ошибки — NSError'ом).
    private func repoCall(_ body: (@escaping (Any?, Error?) -> Void) -> Void) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            body { result, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
    }

    /// Первая эмиссия Flow: Room-Flow не завершается сам — сбор останавливается
    /// ошибкой после первой эмиссии (паттерн DatabaseInteropSmokeTests).
    private func firstEmission(_ flow: any Flow) async -> Any? {
        let collector = FirstEmissionCollector()
        return await withCheckedContinuation { continuation in
            flow.collect(collector: collector) { _ in
                continuation.resume(returning: collector.firstValue)
            }
        }
    }
}

/// Стаб-коллектор первой эмиссии: значение сохраняется, upstream
/// останавливается ошибкой из emit (паттерн DatabaseInteropSmokeTests).
private final class FirstEmissionCollector: FlowCollector {
    private static let stopError = NSError(
        domain: "ConstraintViolationTests.FirstEmissionCollector",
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

    func waitForFirst(timeout: TimeInterval) -> Bool {
        firstEmitted.wait(timeout: .now() + timeout) == .success
    }
}
