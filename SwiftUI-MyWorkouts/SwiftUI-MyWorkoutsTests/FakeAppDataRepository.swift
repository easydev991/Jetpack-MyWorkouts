import Foundation
import SharedKit

/// Fake `WorkoutDataRepository` для тестов `AppDataViewModel` (паритет
/// AppDataViewModelFakeRepository): entries/exercises/categories/
/// archivedCategories — стаб-флоу, снимки для use-case'ов (getAll*) идут
/// с этих же списков, `deleteAllData`/`importData` — настраиваемый исход.
/// Kotlin-интерфейс экспортирован Swift-протоколом — реализуется здесь,
/// мокать финальный `RoomWorkoutDataRepository` нельзя (design D8).
final class FakeAppDataRepository: WorkoutDataRepository {
    private let entriesValue: [EntryListItem]
    private let exercisesValue: [Exercise]
    private let categoriesValue: [SharedKit.Category]
    private let archivedCategoriesValue: [SharedKit.Category]

    /// Исход deleteAllData: `nil` — успех (KotlinUnit), иначе — сбой
    /// NSError-каналом (паритет Result.failure в Android-фейке).
    var deleteAllDataError: (any Error)?

    /// Исход importData (вставка после мержа use-case'ом): `nil` — успех.
    var importDataError: (any Error)?

    /// Гейт busy-теста: если задан — completionHandler не вызывается,
    /// а передаётся сюда для ручного релиза из теста (паритет
    /// CompletableDeferred в Android-тесте).
    var deleteAllDataGate: ((@escaping (Any?, (any Error)?) -> Void) -> Void)?

    init(
        entries: [EntryListItem] = [],
        exercises: [Exercise] = [],
        categories: [SharedKit.Category] = [],
        archivedCategories: [SharedKit.Category] = []
    ) {
        self.entriesValue = entries
        self.exercisesValue = exercises
        self.categoriesValue = categories
        self.archivedCategoriesValue = archivedCategories
    }

    private func flow(_ value: Any?) -> any Flow {
        SnapshotFlow(value: value)
    }

    func entries() -> any Flow {
        flow(entriesValue as NSArray)
    }

    func exercises(query _: String) -> any Flow {
        flow(exercisesValue as NSArray)
    }

    func categories() -> any Flow {
        flow(categoriesValue as NSArray)
    }

    func archivedCategories() -> any Flow {
        flow(archivedCategoriesValue as NSArray)
    }

    func entryById(id _: Int64) -> any Flow {
        flow(nil)
    }

    func entriesWithExercise() -> any Flow {
        flow([] as NSArray)
    }

    func exerciseIdsWithLinkedEntries() -> any Flow {
        flow([] as NSSet)
    }

    func categoryNamesWithLinkedExercises() -> any Flow {
        flow([] as NSSet)
    }

    func hasArchived() -> any Flow {
        flow(false)
    }

    func archivedExercises() -> any Flow {
        flow([] as NSArray)
    }

    /// Result-боксы для методов, возвращающих Kotlin Result (снимки
    /// getAll* и вставка importData): kotlin.Result не конструируется из
    /// Swift — боксы снимаются с реального in-memory репозитория
    /// (makeBoxedFake). Попытка отдать Kotlin'у NSArray ловит
    /// ClassCastException и крэшит тест-хост. `nil` допустим только когда
    /// метод Kotlin'ом не вызывается (например, импорт падает до мержа).
    var exercisesResultBox: Any?
    var entriesResultBox: Any?
    var categoriesResultBox: Any?
    var importDataResultBox: Any?

    /// Снимки для use-case'ов бэкапа: Result-бокс успеха.
    func getAllExercises(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        completionHandler(exercisesResultBox, nil)
    }

    func getAllEntries(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        completionHandler(entriesResultBox, nil)
    }

    func getAllCategories(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        completionHandler(categoriesResultBox, nil)
    }

    func deleteAllData(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        if let deleteAllDataGate {
            deleteAllDataGate(completionHandler)
            return
        }
        if let deleteAllDataError {
            completionHandler(nil, deleteAllDataError)
            return
        }
        // VM вызывает напрямую из Swift — бокс не кастуется Kotlin'ом
        completionHandler(KotlinUnit.shared, nil)
    }

    func importData(
        categories _: [SharedKit.Category],
        exercises _: [Exercise],
        entries _: [BackupEntry],
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        if let importDataError {
            completionHandler(nil, importDataError)
            return
        }
        completionHandler(importDataResultBox, nil)
    }

    /// Прочие операции контракта — AppDataViewModel их не вызывает; заглушки.
    func addCategory(
        name _: String,
        colorArgb _: Int32,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func addEntry(
        entry _: ExerciseEntry,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func addExercise(
        exercise _: Exercise,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func deleteCategory(
        id _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func deleteEntry(
        id _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func deleteExercise(
        id _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func exerciseHistory(
        exerciseId _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func getEntry(
        id _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func getExercise(
        id _: Int64,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func setArchived(
        id _: Int64,
        isArchived _: Bool,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func setCategoryArchived(
        id _: Int64,
        isArchived _: Bool,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func updateCategory(
        id _: Int64,
        newName _: String,
        colorArgb _: Int32,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func updateEntry(
        entry _: ExerciseEntry,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }

    func updateExercise(
        exercise _: Exercise,
        completionHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        completionHandler(nil, nil)
    }
}
