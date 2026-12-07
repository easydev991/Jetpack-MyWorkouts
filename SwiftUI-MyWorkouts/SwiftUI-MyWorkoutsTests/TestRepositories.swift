import SharedKit

/// Общая фабрика in-memory репозитория для unit-тестов.
/// In-memory БД + репозиторий со стандартным набором — тест не затирает
/// данные приложения на симуляторе.
enum TestRepositories {
    static func makeRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }
}
