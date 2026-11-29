import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Интероп-тест контракта `observeEntry(id:)` (entry-edit-mode iOS-клиента)
/// на in-memory Room ядра: запись эмитится после вставки и `null`-эмиссия
/// приходит после удаления без пере-подписки — на этот контракт опираются
/// edit-экран и `EntryDetailViewModel` (свежий снимок `nil` = запись
/// удалена). Тест живёт в Swift-таргете на симуляторе: Room в :shared
/// требует Android Context, JVM-host прогон невозможен — прецедент
/// DatabaseInteropSmokeTests.
@MainActor
struct ObserveEntryInteropTests {
    private static let timeout: TimeInterval = 30

    // MARK: - Фикстуры (паритет MainViewModelTests)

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

    /// Снимок каталога (первая эмиссия exercises-флоу) — после него БД
    /// открыта и prepopulate отработал.
    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    /// Id единственной вставленной записи (первая эмиссия entries-флоу).
    private func firstEntryId(of repository: RoomWorkoutDataRepository) async -> Int64? {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        let items = (value as? NSArray) as? [EntryListItem] ?? []
        return items.first?.id
    }

    /// Сохраняет валидную REPS-запись через репозиторий и дожидается
    /// completion.
    private func addEntry(
        _ repository: RoomWorkoutDataRepository,
        exercise: Exercise
    ) async throws {
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: exercise.id,
            workoutId: nil,
            date: 1_721_000_000_000,
            sets: 4,
            reps: KotlinInt(int: 10),
            weightKg: nil,
            durationSec: nil,
            comment: nil,
            createdAt: 1_721_000_000_000,
            modifiedAt: 1_721_000_000_000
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
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: Testing.Comment,
        timeout: TimeInterval = ObserveEntryInteropTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), message)
    }

    // MARK: - Контракт observeEntry

    /// После вставки поток эмитит полную запись с id и упражнением
    /// (`ExerciseEntry` — с createdAt/exerciseId, паритет ExerciseEntryDao).
    @Test("observeEntry эмитит вставленную запись")
    func observeEntryEmitsInsertedEntry() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addEntry(repository, exercise: exercise)
        let id = try #require(await firstEntryId(of: repository), "Запись вставлена")

        let value = await FlowCollectors.firstFlowValue(of: repository.observeEntry(id: id))
        let entry = try #require(value as? ExerciseEntry, "observeEntry вернул запись, а не nil")
        #expect(entry.id == id, "Id записи совпадает")
        #expect(entry.exerciseId == exercise.id, "Упражнение записи совпадает")
    }

    /// Подписчик до удаления получает `null`-эмиссию без пере-подписки —
    /// ключевой контракт edit-экрана (запись удалена → экран уходит).
    @Test("observeEntry эмитит null после удаления записи")
    func observeEntryEmitsNullAfterDelete() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps })
        try await addEntry(repository, exercise: exercise)
        let id = try #require(await firstEntryId(of: repository), "Запись вставлена")

        // Подписка ДО мутации: первая эмиссия — вставленная запись.
        var emissions = 0
        var lastIsEntry = false
        let collector = ReactiveFlowCollector()
        collector.onValue = { value in
            emissions += 1
            lastIsEntry = (value is ExerciseEntry)
        }
        repository.observeEntry(id: id).collect(collector: collector) { _ in }
        try await waitUntil(
            { emissions > 0 && lastIsEntry },
            "Первая эмиссия подписчика — вставленная запись"
        )

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            repository.deleteEntry(id: id) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }

        try await waitUntil(
            { emissions > 1 && !lastIsEntry },
            "Ре-эмиссия после delete — null (не запись)"
        )
    }
}
