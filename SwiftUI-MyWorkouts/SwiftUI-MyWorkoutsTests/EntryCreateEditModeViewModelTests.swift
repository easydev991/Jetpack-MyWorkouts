import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты edit-режима `EntryCreateViewModel` на in-memory репозитории
/// ядра (entry-edit-mode, паритет `EntryCreateViewModelTest.kt` edit-блока):
/// предзаполнение полей первой эмиссией `entryById`, резолв упражнения
/// оригинала (активного и архивного), гейт canSave через `hasChanges`
/// (diff черновика с оригиналом), updateEntry без дубля записи с
/// сохранением createdAt и без review-планирования, «запись не найдена».
@MainActor
struct EntryCreateEditModeViewModelTests {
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

    private func firstCatalog(of repository: RoomWorkoutDataRepository) async -> [Exercise] {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise] ?? []
    }

    private func firstEntries(of repository: RoomWorkoutDataRepository) async -> [EntryListItem] {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem] ?? []
    }

    /// Оригинал записи через реактивный `observeEntry` (suspend `getEntry`
    /// из Swift недоступен: бокс `kotlin.Result` в ObjC-мосте opaque).
    private func loadEntry(
        _ repository: RoomWorkoutDataRepository,
        id: Int64
    ) async -> ExerciseEntry? {
        await FlowCollectors.firstFlowValue(of: repository.observeEntry(id: id)) as? ExerciseEntry
    }

    /// Дата записи без секунд в прошлом (паритет entryDateMillis):
    /// стабильный roundtrip в предзаполнение формы.
    private func entryDate(daysAgo: Int, hour: Int, minute: Int) -> Int64 {
        let base = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        var components = Calendar.current.dateComponents([.year, .month, .day], from: base)
        components.hour = hour
        components.minute = minute
        return Int64((Calendar.current.date(from: components)?.timeIntervalSince1970 ?? 0) * 1000)
    }

    /// Создаёт REPS-запись в БД и возвращает её id.
    private func seedEntry(
        _ repository: RoomWorkoutDataRepository,
        exercise: Exercise,
        date: Int64
    ) async -> Int64 {
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: exercise.id,
            workoutId: nil,
            date: date,
            sets: 3,
            reps: KotlinInt(int: 10),
            weightKg: KotlinDouble(double: 2.5),
            durationSec: nil,
            comment: "Разминка",
            createdAt: 1000,
            modifiedAt: 1000
        )
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            repository.addEntry(entry: entry) { _, _ in
                continuation.resume()
            }
        }
        let items = await firstEntries(of: repository)
        return items.first?.id ?? 0
    }

    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = EntryCreateEditModeViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    // MARK: - Предзаполнение

    /// Первая эмиссия entryById + снимок getEntry предзаполняют поля формы
    /// значениями записи; упражнение резолвится из каталога (паритет
    /// prefillState + derivedState Android-VM).
    @Test("Edit-режим предзаполняет поля формы значениями записи")
    func editModePrefillsFormFromEntry() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let date = entryDate(daysAgo: 3, hour: 9, minute: 40)
        let entryId = await seedEntry(repository, exercise: exercise, date: date)
        try #require(entryId > 0, "Запись создана в БД")

        let viewModel = EntryCreateViewModel(
            repository: repository,
            entryId: entryId,
            planReviewMilestone: {}
        )

        // Ждём ОБА источника предзаполнения: поля (entryById) и выбранное
        // упражнение (getEntry/getExercise или резолв по каталогу).
        try await waitUntil(
            { viewModel.uiState.setsText == "3" && viewModel.uiState.selectedExercise?.id == exercise.id },
            "Поля формы предзаполнены, упражнение резолвится из каталога"
        )
        #expect(viewModel.uiState.isEditMode, "Экран открыт в режиме редактирования")
        #expect(viewModel.uiState.repsText == "10", "Повторы предзаполнены значением записи")
        #expect(viewModel.uiState.weightText == "2.5", "Вес предзаполнен значением записи")
        #expect(viewModel.uiState.durationSec == nil, "Длительность пуста для REPS-записи")
        #expect(viewModel.uiState.comment == "Разминка", "Комментарий предзаполнен значением записи")

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: Double(date) / 1000)
        )
        let actualDate = viewModel.uiState.date.toNSDateComponents()
        #expect(actualDate.year == components.year, "Дата записи предзаполнена (год)")
        #expect(actualDate.month == components.month, "Дата записи предзаполнена (месяц)")
        #expect(actualDate.day == components.day, "Дата записи предзаполнена (день)")
        #expect(viewModel.uiState.hour == Int32(components.hour ?? 0), "Время записи предзаполнено (час)")
        #expect(viewModel.uiState.minute == Int32(components.minute ?? 0), "Время записи предзаполнено (минута)")
    }

    /// После предзаполнения canSave false (изменений нет); правка поля и
    /// возврат к исходному значению включают и снова гасят canSave
    /// (паритет derivedState: diff черновика с оригиналом).
    @Test("canSave в edit-режиме гейтится diff-ом черновика с оригиналом")
    func canSaveGatedByDraftDiff() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let entryId = await seedEntry(repository, exercise: exercise, date: entryDate(daysAgo: 3, hour: 9, minute: 40))

        let viewModel = EntryCreateViewModel(
            repository: repository,
            entryId: entryId,
            planReviewMilestone: {}
        )
        try await waitUntil(
            { viewModel.uiState.setsText == "3" && viewModel.uiState.selectedExercise?.id == exercise.id },
            "Форма предзаполнена значениями записи"
        )
        try await waitUntil(
            { !viewModel.uiState.hasChanges },
            "После предзаполнения diff с оригиналом пуст"
        )
        #expect(!viewModel.uiState.canSave, "Без изменений сохранение недоступно (паритет canSave)")

        viewModel.onRepsChange(text: "12")
        #expect(viewModel.uiState.hasChanges, "Правка поля даёт diff с оригиналом")
        #expect(viewModel.uiState.canSave, "Изменённая форма доступна сохранению")

        viewModel.onRepsChange(text: "10")
        #expect(!viewModel.uiState.hasChanges, "Возврат к исходному значению гасит diff")
        #expect(!viewModel.uiState.canSave, "Форма без изменений недоступна сохранению")
    }

    /// TIME-упражнение в архиве: исходное остаётся выбранным и в опциях
    /// списка (exercises-archive §8.5/8.9 — резолв без фильтра архива).
    @Test("Архивное упражнение оригинала остаётся выбранным и в опциях")
    func archivedOriginalExerciseStaysSelected() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let timeExercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.time },
            "В стандартном наборе нет TIME-упражнения"
        )
        let date = entryDate(daysAgo: 3, hour: 9, minute: 40)
        let entry = ExerciseEntry(
            id: 0,
            exerciseId: timeExercise.id,
            workoutId: nil,
            date: date,
            sets: 1,
            reps: nil,
            weightKg: nil,
            durationSec: KotlinInt(int: 600),
            comment: nil,
            createdAt: 1000,
            modifiedAt: 1000
        )
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            repository.addEntry(entry: entry) { _, _ in continuation.resume() }
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            repository.setArchived(id: timeExercise.id, isArchived: true) { _, _ in continuation.resume() }
        }
        let entryId = await firstEntries(of: repository).first?.id ?? 0
        try #require(entryId > 0, "Запись создана в БД")

        let viewModel = EntryCreateViewModel(
            repository: repository,
            entryId: entryId,
            planReviewMilestone: {}
        )

        try await waitUntil(
            {
                viewModel.uiState.durationSec == 600
                    && viewModel.uiState.selectedExercise?.id == timeExercise.id
            },
            "Архивное исходное упражнение выбрано, поля предзаполнены"
        )
        try await waitUntil(
            { viewModel.uiState.exercises.contains { $0.id == timeExercise.id } },
            "Архивное исходное присутствует в опциях списка"
        )
    }

    // MARK: - Сохранение edit-режима

    /// Сохранение edit-режима идёт через updateEntry: записи не дублируются,
    /// правки сохранены, createdAt оригинала не перетирается, onSaved вызван,
    /// review-планирование не запускается (паритет save edit-ветки Android).
    @Test("save edit-режима обновляет запись без дубля, сохраняя createdAt")
    func editSaveUpdatesOriginalWithoutDuplicate() async throws {
        let repository = makeRepository()
        let catalog = await firstCatalog(of: repository)
        let exercise = try #require(
            catalog.first { $0.measuredBy === ExerciseMeasuredBy.reps },
            "В стандартном наборе нет REPS-упражнения"
        )
        let entryId = await seedEntry(repository, exercise: exercise, date: entryDate(daysAgo: 3, hour: 9, minute: 40))
        let original = try #require(await loadEntry(repository, id: entryId), "Оригинал записи загружен")
        let planCounter = PlanCounter()

        let viewModel = EntryCreateViewModel(
            repository: repository,
            entryId: entryId,
            planReviewMilestone: { planCounter.count += 1 }
        )
        try await waitUntil(
            { viewModel.uiState.setsText == "3" && viewModel.uiState.selectedExercise?.id == exercise.id },
            "Форма предзаполнена значениями записи"
        )

        viewModel.onRepsChange(text: "12")
        var onSavedCalled = false
        viewModel.save { onSavedCalled = true }

        try await waitUntil(
            { onSavedCalled },
            "Успешное сохранение вызывает onSaved (навигация назад)"
        )
        let items = await firstEntries(of: repository)
        #expect(items.count == 1, "updateEntry не создаёт дубль записи")
        let first = try #require(items.first, "Запись после правки должна существовать")
        let reps = try #require(first.reps, "Повторы правки должны быть записаны")
        #expect(reps.intValue == 12, "Правка сохранена в существующую запись")
        #expect(first.sets == 3, "Неправленные поля оригинала не изменились")

        let updated = try #require(await loadEntry(repository, id: entryId), "Запись читается после updateEntry")
        #expect(updated.id == original.id, "Id записи сохранён")
        #expect(updated.createdAt == original.createdAt, "createdAt оригинала не перетирается")
        #expect(planCounter.count == 0, "Review-планирование в edit-режиме не вызывается")
    }

    // MARK: - Запись не найдена

    /// Записи с id маршрута нет: подсказка «запись удалена», сохранение
    /// недоступно (Decision 8, паритет getEntry → isEntryMissing Android).
    @Test("Отсутствующая запись включает isEntryMissing и гасит canSave")
    func missingEntryDisablesSave() async throws {
        let repository = makeRepository()
        let viewModel = EntryCreateViewModel(
            repository: repository,
            entryId: 999,
            planReviewMilestone: {}
        )

        try await waitUntil(
            { viewModel.uiState.isEntryMissing },
            "Отсутствие записи выставляет isEntryMissing"
        )
        #expect(!viewModel.uiState.canSave, "Без оригинала сохранение недоступно")
    }
}

/// Счётчик вызовов review-seam (планирование подменено замыканием —
/// процессовые хранилища счётчиков тест не трогает).
private final class PlanCounter {
    var count = 0
}
