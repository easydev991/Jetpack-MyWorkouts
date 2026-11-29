import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Юнит-тесты фасада интероп-дискриминации `CoreOutcome` (tasks.md 12.1,
/// design D9): три канала исхода suspend-вызова ядра — NSError с
/// `kotlinException`, NSError без него и opaque Result-бокс — сводятся
/// к одному правилу. Рантайм-факт (прогон 12.1): Result-функции ядра
/// отдают failure боксом в значении канала завершения (NSError = nil) —
/// реальный вызов ядра покрывает бокс-канал (FK-отказ `deleteExercise`,
/// прецедент ConstraintViolationTests); NSError-канал с `kotlinException`
/// собирается кругом `asError()` — тот механизм, что мост использует при
/// броске; сфабрикованное описание — прецедент DatabaseInteropSmokeTests
/// (kotlin.Result из Swift не конструируется); реальный Success-бокс —
/// прецедент captureResultBox AppDataViewModelTests.
struct CoreOutcomeTests {
    // MARK: - Бокс-канал (реальный вызов ядра)

    @Test("FK-отказ deleteExercise (реальный вызов ядра): бокс-канал — failure, имя класса в описании и message")
    func deleteExerciseLinkedEntriesFailureViaBoxChannel() async throws {
        let repository = makeRepository()
        let customId = try await addCustomExerciseWithEntry(repository)

        let (value, error) = await deleteOutcome(repository, id: customId)
        let outcome = CoreOutcome(error: error, outcome: value)

        #expect(error == nil, "Result-функции ядра отдают failure боксом в значении (K/N-мост), не NSError'ом")
        #expect(outcome.isFailure, "FK-отказ — failure по бокс-каналу")
        #expect(
            outcome.isException(named: "LinkedEntriesDeletionException"),
            "Имя класса исключения распознано по описанию бокса"
        )
        #expect(
            outcome.throwable.message?.contains("LinkedEntriesDeletionException") == true,
            "Имя класса сохранено в message синтезированного throwable"
        )
        #expect(
            !(outcome.throwable is LinkedEntriesDeletionException),
            "throwable синтезированный — оригинальный класс из opaque-бокса недоступен"
        )
        #expect(
            !outcome.isException(named: "StandardExerciseDeletionException"),
            "Чужое имя исключения не распознаётся"
        )
    }

    // MARK: - NSError-канал с kotlinException (круг asError)

    @Test("NSError-канал с kotlinException — throwable оригинальный, описание = имя класса")
    func nsErrorWithKotlinExceptionCarriesOriginalThrowable() {
        // Оригинальный объект недостижим фабрикацией NSError: kotlinException
        // ставит только Kotlin-мост; asError() — тот же механизм.
        let original = LinkedEntriesDeletionException()
        let outcome = CoreOutcome(error: original.asError(), outcome: nil)

        #expect(outcome.isFailure)
        #expect(
            outcome.throwable is LinkedEntriesDeletionException,
            "throwable — оригинальное исключение из kotlinException (полный паритет)"
        )
        #expect(
            outcome.isException(named: "LinkedEntriesDeletionException"),
            "Описание — имя класса исключения"
        )
        #expect(!outcome.isException(named: "BackupException"))
    }

    // MARK: - Бокс-канал (сфабрикованное описание)

    /// Сфабрикованный бокс: фасад читает только описание исхода — из Swift
    /// kotlin.Result не конструируется (прецедент DatabaseInteropSmokeTests).
    private struct FabricatedBox: CustomStringConvertible {
        let text: String
        var description: String {
            text
        }
    }

    @Test("Бокс-канал «Failure(...Exception...)» — failure, синтезированный throwable с именем класса в message")
    func fabricatedFailureBoxIsFailureWithExceptionName() {
        let outcome = CoreOutcome(
            error: nil,
            outcome: FabricatedBox(
                text: "Failure(kotlin.IllegalStateException: LinkedEntriesDeletionException)"
            )
        )

        #expect(outcome.isFailure, "Бокс с префиксом Failure( — failure")
        #expect(outcome.isException(named: "LinkedEntriesDeletionException"))
        let throwable = outcome.throwable
        #expect(
            throwable.message?.contains("LinkedEntriesDeletionException") == true,
            "Имя класса исключения сохранено в message синтезированного throwable"
        )
        #expect(
            !(throwable is LinkedEntriesDeletionException),
            "В бокс-канале throwable синтезированный — оригинальный класс недоступен"
        )
        #expect(!outcome.isException(named: "BackupException"), "Не-BackupException не распознаётся")
    }

    // MARK: - Негативные кейсы

    @Test("Реальный Success-бокс — не failure и не распознаёт исключения")
    func realSuccessBoxIsNotFailure() async throws {
        let repository = makeRepository()
        let box = try #require(
            await captureResultBox { repository.getAllExercises(completionHandler: $0) },
            "Success-бокс должен быть снят с реального репозитория (nil — вызов не удался, тест не состоялся)"
        )
        let outcome = CoreOutcome(error: nil, outcome: box)

        #expect(!outcome.isFailure, "Success-бокс — успех")
        #expect(!outcome.isException(named: "BackupException"))
    }

    @Test("NSError без kotlinException — failure, message = описание ошибки (унификация D9)")
    func plainNSErrorSynthesizesThrowableFromErrorDescription() {
        let nsError = NSError(domain: "com.myworkouts.test.facade", code: 42)
        let outcome = CoreOutcome(error: nsError, outcome: nil)

        #expect(outcome.isFailure)
        #expect(
            outcome.throwable.message == String(describing: nsError),
            "Текст ошибки не теряется — паритет AppDataViewModel (унификация D9)"
        )
        #expect(!outcome.isException(named: "BackupException"))
    }

    @Test("Пустой исход (nil, nil) — не failure")
    func emptyOutcomeIsNotFailure() {
        let outcome = CoreOutcome(error: nil, outcome: nil)
        #expect(!outcome.isFailure)
    }

    // MARK: - Фикстуры (паритет ConstraintViolationTests)

    /// In-memory БД + репозиторий со стандартным набором — тест не затирает
    /// данные приложения на симуляторе.
    private func makeRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }

    /// Снимает Result-бокс suspend-вызова реального репозитория (успех).
    private func captureResultBox(
        _ call: (@escaping (Any?, (any Error)?) -> Void) -> Void
    ) async -> Any? {
        await withCheckedContinuation { continuation in
            call { value, error in
                continuation.resume(returning: error == nil ? value : nil)
            }
        }
    }

    /// Исход deleteExercise без развёртывания: пара «бокс | NSError».
    private func deleteOutcome(
        _ repository: RoomWorkoutDataRepository,
        id: Int64
    ) async -> (value: Any?, error: (any Error)?) {
        await withCheckedContinuation { continuation in
            repository.deleteExercise(id: id) { value, error in
                continuation.resume(returning: (value, error))
            }
        }
    }

    /// Пользовательское упражнение с одной записью — гарантированный
    /// FK-отказ deleteExercise (LinkedEntriesDeletionException).
    private func addCustomExerciseWithEntry(
        _ repository: RoomWorkoutDataRepository
    ) async throws -> Int64 {
        let exercise = Exercise(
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
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.addExercise(exercise: exercise) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        let catalog = (value as? NSArray) as? [Exercise] ?? []
        let customId = try #require(
            catalog.first { $0.name == "Становая тяга" }?.id,
            "Упражнение «Становая тяга» не появилось в каталоге после вставки"
        )
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: customId,
            workoutId: nil,
            date: 1_700_000_000_000,
            sets: 5,
            reps: KotlinInt(int: 5),
            weightKg: nil,
            durationSec: nil,
            comment: nil,
            createdAt: 1,
            modifiedAt: 1
        )
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.addEntry(entry: entry) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        return customId
    }
}
