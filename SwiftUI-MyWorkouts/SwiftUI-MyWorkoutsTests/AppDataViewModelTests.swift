import Foundation
import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Стаб-флоу с фиксированным снимком: VM подписывается на 4 потока
/// репозитория (паритет combine в Android-VM) — каждый отдаёт значение
/// один раз и завершает сбор.
private final class SnapshotFlow: NSObject, Flow {
    private let value: Any?

    init(value: Any?) {
        self.value = value
    }

    func collect(
        collector: FlowCollector,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        collector.emit(value: value) { _ in completionHandler(nil) }
    }
}

/// Fake `WorkoutDataRepository` для тестов `AppDataViewModel` (паритет
/// AppDataViewModelFakeRepository): entries/exercises/categories/
/// archivedCategories — стаб-флоу, снимки для use-case'ов (getAll*) идут
/// с этих же списков, `deleteAllData`/`importData` — настраиваемый исход.
/// Kotlin-интерфейс экспортирован Swift-протоколом — реализуется здесь,
/// мокать финальный `RoomWorkoutDataRepository` нельзя (design D8).
private final class FakeAppDataRepository: WorkoutDataRepository {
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

/// Recording-репортер сбоев (паритет FakeCrashReporter Android-теста):
/// журнал вместо Crashlytics.
private final class RecordingCrashReporter: CrashReporter {
    private(set) var logged: [KotlinThrowable] = []

    func logException(throwable: KotlinThrowable, message _: String?) {
        logged.append(throwable)
    }
}

/// Гейт-двойник сброса счётчиков review (паритет CompletableDeferred-гейта
/// deleteAllData в фейковом репозитории): reset паркует завершение до
/// ручного релиза из теста — тест управляет моментом «сброс завершился» и
/// проверяет порядок «сброс завершён → публикация deleted». Состояние под
/// NSLock: reset() исполняется вне MainActor (nonisolated async), а тест
/// читает флаги и релизит с MainActor.
private final class GatedReviewCountersResetter: ReviewCountersResetting {
    private let lock = NSLock()
    private var parkedCompletion: (((any Error)?) -> Void)?
    private var resetCalled = false

    /// Признак «reset запрошен VM» (до завершения).
    var isResetCalled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return resetCalled
    }

    func reset() async -> (any Error)? {
        lock.lock()
        resetCalled = true
        lock.unlock()
        return await withCheckedContinuation { continuation in
            lock.lock()
            parkedCompletion = { error in
                continuation.resume(returning: error)
            }
            lock.unlock()
        }
    }

    /// Завершает припаркованный сброс (ровно один раз) с исходом `error`.
    func release(_ error: (any Error)? = nil) {
        lock.lock()
        let parked = parkedCompletion
        parkedCompletion = nil
        lock.unlock()
        parked?(error)
    }
}

/// Unit-тесты `AppDataViewModel` (tasks.md 6.2, паритет
/// AppDataViewModelTest.kt): hasData по четырём потокам репозитория,
/// busy-состояние на время операции, исходы экспорта/импорта/удаления
/// (`AppDataResult`), маппинг `BackupException(INVALID_FILE)` в
/// ошибку импорта, телеметрия user_action/app_error. Use-case'ы —
/// реальные, над фейковым репозиторием (design D8); DataStore-фикстуры
/// из Swift недоступны (PreferenceDataStoreFactory не экспортирована) —
/// dataStore/reviewCounters подменяются nil-seam'ом, кроме
/// counters-теста на реальном process-singleton.
@MainActor
struct AppDataViewModelTests {
    private static let timeout: TimeInterval = 30

    /// Контекст тихого лога сброса счётчиков — общий с Kotlin-портом и
    /// AppDataViewModel (паритет REVIEW_COUNTERS_FAILURE_CONTEXT).
    private static let reviewCountersFailureContext =
        ReviewCountersDataStore.companion.REVIEW_COUNTERS_FAILURE_CONTEXT as String

    private let analytics = RecordingAnalyticsProvider()
    private let crashReporter = RecordingCrashReporter()

    // MARK: - Фикстуры

    private func makeViewModel(
        repository: FakeAppDataRepository,
        dataStore: AppSettingsDataStore? = nil,
        reviewCountersResetter: (any ReviewCountersResetting)? = nil
    ) -> AppDataViewModel {
        AppDataViewModel(
            repository: repository,
            dataStore: dataStore,
            reviewCountersResetter: reviewCountersResetter,
            exportUseCase: ExportBackupUseCase(repository: repository, crashReporter: crashReporter),
            importUseCase: ImportBackupUseCase(repository: repository, crashReporter: crashReporter),
            analyticsProvider: analytics,
            crashReporter: crashReporter
        )
    }

    /// In-memory БД + репозиторий со стандартным набором (источник
    /// Result-боксов, паритет MainViewModelTests.makeRepository).
    private func makeRealRepository() -> RoomWorkoutDataRepository {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.createInMemory(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }

    /// Снимает Result-бокс suspend-метода реального репозитория (успех).
    private func captureResultBox(
        _ call: (@escaping (Any?, (any Error)?) -> Void) -> Void
    ) async -> Any? {
        await withCheckedContinuation { continuation in
            call { value, error in
                continuation.resume(returning: error == nil ? value : nil)
            }
        }
    }

    /// Фейк с Result-боксами снимков/вставки, снятыми с реального
    /// in-memory репозитория: use-case'ы бэкапа идут к фейку через
    /// Kotlin-мост, который кастует значение комплишена в kotlin.Result —
    /// сконструировать его из Swift нельзя (крэш хоста, см. фейк).
    private func makeBoxedFake(
        entries: [EntryListItem] = [],
        exercises: [Exercise] = [],
        categories: [SharedKit.Category] = [],
        archivedCategories: [SharedKit.Category] = []
    ) async -> FakeAppDataRepository {
        let real = makeRealRepository()
        let fake = FakeAppDataRepository(
            entries: entries,
            exercises: exercises,
            categories: categories,
            archivedCategories: archivedCategories
        )
        fake.exercisesResultBox = await captureResultBox {
            real.getAllExercises(completionHandler: $0)
        }
        fake.entriesResultBox = await captureResultBox {
            real.getAllEntries(completionHandler: $0)
        }
        fake.categoriesResultBox = await captureResultBox {
            real.getAllCategories(completionHandler: $0)
        }
        fake.importDataResultBox = await captureResultBox {
            real.importData(
                categories: [],
                exercises: [],
                entries: [],
                completionHandler: $0
            )
        }
        return fake
    }

    private func standardExercise(id: Int64 = 1) -> Exercise {
        Exercise(
            id: id,
            name: "Подтягивания",
            category: "PULL",
            isCustom: false,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: nil
        )
    }

    private func customExercise(id: Int64 = 2) -> Exercise {
        Exercise(
            id: id,
            name: "Бёрпи",
            category: "PUSH",
            isCustom: true,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: nil
        )
    }

    private func category(
        id: Int64,
        name: String,
        isCustom: Bool,
        isArchived: Bool = false
    ) -> SharedKit.Category {
        SharedKit.Category(
            id: id,
            name: name,
            colorArgb: 1,
            isCustom: isCustom,
            isArchived: isArchived
        )
    }

    private func sampleEntryItem() -> EntryListItem {
        EntryListItem(
            id: 1,
            exerciseName: "Подтягивания",
            iconNumber: nil,
            sets: 4,
            reps: KotlinInt(int: 10),
            durationSec: nil,
            weightKg: nil,
            comment: nil,
            date: 1_700_000_000_000
        )
    }

    /// Валидный JSON бэкапа v1 (обязательные поля — version/exercises/entries).
    private static let validBackupJson = #"{"version":1,"exercises":[],"entries":[]}"#

    /// Поддерживаемая версия, но невалидное содержимое: use-case отвергает
    /// формат → BackupException(INVALID_FILE).
    private static let unsupportedVersionJson = #"{"version":3,"exercises":[],"entries":[]}"#

    /// Создаёт временный файл с содержимым; путь удаляется после теста.
    private func makeTempFile(content: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("appdata-test-\(UUID().uuidString).json")
        try Data(content.utf8).write(to: url)
        return url
    }

    /// Ждёт условие на MainActor (обновления состояния приходят из
    /// Task { @MainActor } операций VM и коллекторов потоков).
    private func waitUntil(
        _ condition: () -> Bool,
        _ message: String,
        timeout: TimeInterval = AppDataViewModelTests.timeout
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(condition(), Testing.Comment(stringLiteral: message))
    }

    // MARK: - hasData (данные пользователя)

    @Test("hasData=false при пустых записях и только стандартном каталоге")
    func hasDataFalseWhenOnlyStandardExercises() async throws {
        let repository = FakeAppDataRepository(exercises: [standardExercise()])
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { !viewModel.uiState.hasData },
            "Стандартный набор не считается данными пользователя"
        )
        #expect(!viewModel.uiState.hasData)
    }

    @Test("hasData=true при наличии записей о выполнении")
    func hasDataTrueWhenEntriesExist() async throws {
        let repository = FakeAppDataRepository(
            entries: [sampleEntryItem()],
            exercises: [standardExercise()]
        )
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { viewModel.uiState.hasData },
            "Записи о выполнении — это данные пользователя"
        )
    }

    @Test("hasData=true при наличии пользовательского упражнения")
    func hasDataTrueWhenOnlyCustomExercises() async throws {
        let repository = FakeAppDataRepository(
            exercises: [standardExercise(), customExercise()]
        )
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { viewModel.uiState.hasData },
            "Пользовательское упражнение — это данные пользователя"
        )
    }

    @Test("hasData=true при пользовательской активной категории")
    func hasDataTrueWhenOnlyCustomCategories() async throws {
        let repository = FakeAppDataRepository(
            categories: [category(id: 10, name: "Спина", isCustom: true)]
        )
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { viewModel.uiState.hasData },
            "Пользовательская категория — это данные пользователя"
        )
    }

    @Test("hasData=true при архивной пользовательской категории")
    func hasDataTrueWhenArchivedCustomCategory() async throws {
        let repository = FakeAppDataRepository(
            archivedCategories: [
                category(id: 10, name: "Спина", isCustom: true, isArchived: true)
            ]
        )
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { viewModel.uiState.hasData },
            "Архивная кастомная категория — тоже данные пользователя"
        )
    }

    @Test("hasData=false при архивной стандартной категории")
    func hasDataFalseWhenArchivedStandardCategory() async throws {
        let repository = FakeAppDataRepository(
            archivedCategories: [
                category(id: 11, name: "PUSH", isCustom: false, isArchived: true)
            ]
        )
        let viewModel = makeViewModel(repository: repository)

        try await waitUntil(
            { !viewModel.uiState.hasData },
            "Архивная стандартная категория — не данные пользователя"
        )
        #expect(!viewModel.uiState.hasData)
    }

    // MARK: - Экспорт резервной копии

    @Test("Экспорт пишет файл копии и возвращает результат exported с снятым busy")
    func exportBackupWritesFileAndReturnsExported() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.exportBackup(to: url)

        try await waitUntil(
            { viewModel.uiState.result == .exported },
            "Успешный экспорт — результат exported"
        )
        #expect(!viewModel.uiState.isBusy, "busy сброшен по завершении")
        let fileData = try #require(try? Data(contentsOf: url), "Файл копии записан")
        #expect(!fileData.isEmpty, "Файл копии не пуст")
        let raw = try #require(String(bytes: fileData, encoding: .utf8), "Файл копии — UTF-8")
        #expect(raw.contains(#""version": 1"#), "Экспорт собирает JSON бэкапа v1 ядра (pretty)")
    }

    @Test("Экспорт при недоступном файле — результат errorExport и AppError(CREATE_BACKUP)")
    func exportBackupWhenWriteFailsReturnsErrorExport() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        // Запись в каталог (не файл) не удалась — use-case обернёт в
        // BackupException(EXPORT)
        let directoryUrl = FileManager.default.temporaryDirectory

        viewModel.exportBackup(to: directoryUrl)

        try await waitUntil(
            { viewModel.uiState.result == .errorExport },
            "Сбой записи файла — ошибка экспорта"
        )
        #expect(!viewModel.uiState.isBusy)
        #expect(
            analytics.hasAppError(.CREATE_BACKUP),
            "Сбой экспорта — событие AppError(CREATE_BACKUP)"
        )
    }

    @Test("Экспорт эмитит user_action CREATE_BACKUP независимо от исхода")
    func exportBackupEmitsUserActionCreateBackup() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-telemetry-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.exportBackup(to: url)

        try await waitUntil(
            { viewModel.uiState.result == .exported },
            "Экспорт завершён"
        )
        #expect(analytics.events.count == 1, "На успехе других событий нет")
        #expect(analytics.hasUserAction(.CREATE_BACKUP), "Экспорт копии — user_action CREATE_BACKUP")
    }

    // MARK: - Экспорт в temp перед пикером «сохранить копию»

    /// Флаг вызова onSuccess: замыкание экранирующее, изменяемая
    /// локальная переменная в @MainActor-структуре не годится.
    private final class CallbackFlag {
        var called = false
    }

    @Test("Экспорт в temp при успехе вызывает onSuccess, не ставит result и пишет файл")
    func exportBackupToTempSuccessCallsOnSuccessWithoutResult() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-temp-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let flag = CallbackFlag()

        viewModel.exportBackupToTemp(url) {
            flag.called = true
        }

        try await waitUntil(
            { flag.called },
            "Успешный экспорт в temp — onSuccess вызван"
        )
        #expect(viewModel.uiState.result == nil, "Успех не ставит канал result: алерт «создана» экран показывает после выбора назначения")
        #expect(!viewModel.uiState.isBusy, "busy сброшен по завершении")
        let fileData = try #require(try? Data(contentsOf: url), "Temp-файл с полным JSON записан")
        #expect(!fileData.isEmpty, "Temp-файл не пуст — пикер asCopy:true копирует готовый файл")
    }

    @Test("Экспорт в temp при сбое — result=errorExport, onSuccess не вызывается")
    func exportBackupToTempFailureSetsResultAndSkipsOnSuccess() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        // Запись в каталог (не файл) не удалась — use-case обернёт в
        // BackupException(EXPORT)
        let directoryUrl = FileManager.default.temporaryDirectory
        let flag = CallbackFlag()

        viewModel.exportBackupToTemp(directoryUrl) {
            flag.called = true
        }

        try await waitUntil(
            { viewModel.uiState.result == .errorExport },
            "Сбой экспорта в temp — обычный канал ошибки errorExport"
        )
        #expect(!flag.called, "При сбое пикер не открывается — onSuccess не вызывается")
        #expect(!viewModel.uiState.isBusy)
    }

    // MARK: - Восстановление из копии

    @Test("Импорт некорректного файла — errorInvalidFile и AppError(RESTORE_BACKUP)")
    func restoreBackupWhenInvalidFileReturnsErrorInvalidFile() async throws {
        let repository = FakeAppDataRepository()
        let viewModel = makeViewModel(repository: repository)
        let url = try makeTempFile(content: Self.unsupportedVersionJson)
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.restoreFromBackup(from: url)

        try await waitUntil(
            { viewModel.uiState.result == .errorInvalidFile },
            "BackupException(INVALID_FILE) мапится в ошибку формата файла"
        )
        #expect(!viewModel.uiState.isBusy)
        #expect(
            analytics.hasAppError(.RESTORE_BACKUP),
            "Сбой восстановления — событие AppError(RESTORE_BACKUP)"
        )
    }

    @Test("Импорт при сбое вставки в БД — errorImport")
    func restoreBackupWhenRepositoryFailsReturnsErrorImport() async throws {
        let repository = await makeBoxedFake()
        repository.importDataError = NSError(
            domain: "AppDataViewModelTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "БД недоступна"]
        )
        let viewModel = makeViewModel(repository: repository)
        let url = try makeTempFile(content: Self.validBackupJson)
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.restoreFromBackup(from: url)

        try await waitUntil(
            { viewModel.uiState.result == .errorImport },
            "Нетипизированная ошибка БД мапится в ошибку импорта"
        )
        #expect(!viewModel.uiState.isBusy)
        #expect(analytics.hasAppError(.RESTORE_BACKUP))
        #expect(analytics.hasUserAction(.RESTORE_BACKUP), "user_action логируется на вызове")
    }

    @Test("Импорт валидного файла v1 — restored, user_action RESTORE_BACKUP")
    func restoreBackupWhenSuccessReturnsRestored() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        let url = try makeTempFile(content: Self.validBackupJson)
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.restoreFromBackup(from: url)

        try await waitUntil(
            { viewModel.uiState.result == .restored },
            "Успешное восстановление — результат restored"
        )
        #expect(!viewModel.uiState.isBusy)
        #expect(analytics.hasUserAction(.RESTORE_BACKUP))
    }

    // MARK: - Удаление всех данных

    @Test("Удаление: busy поднят на время операции, результат deleted после релиза")
    func deleteAllDataSetsBusyThenReturnsDeleted() async throws {
        let repository = FakeAppDataRepository()
        var gateRelease: ((Any?, (any Error)?) -> Void)?
        repository.deleteAllDataGate = { completion in
            gateRelease = completion
        }
        let viewModel = makeViewModel(repository: repository)

        viewModel.deleteAllData()

        try await waitUntil(
            { viewModel.uiState.isBusy },
            "isBusy поднимается на время операции"
        )
        #expect(viewModel.uiState.result == nil, "результ ещё нет, пока операция в полёте")

        gateRelease?(KotlinUnit.shared, nil)

        try await waitUntil(
            { !viewModel.uiState.isBusy && viewModel.uiState.result == .deleted },
            "isBusy сброшен, результат deleted"
        )
    }

    @Test("Удаление при сбое репозитория — errorDelete и AppError(DELETE_ALL_DATA)")
    func deleteAllDataWhenRepositoryFailsReturnsErrorDelete() async throws {
        let repository = FakeAppDataRepository()
        repository.deleteAllDataError = NSError(
            domain: "AppDataViewModelTests",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "БД недоступна"]
        )
        let viewModel = makeViewModel(repository: repository)

        viewModel.deleteAllData()

        try await waitUntil(
            { viewModel.uiState.result == .errorDelete },
            "Сбой массового удаления — ошибка удаления"
        )
        #expect(!viewModel.uiState.isBusy)
        #expect(
            analytics.hasAppError(.DELETE_ALL_DATA),
            "Сбой массового удаления — событие AppError(DELETE_ALL_DATA)"
        )
    }

    @Test("Успешное удаление сбрасывает счётчики review до нуля")
    func deleteAllDataResetsReviewCounters() async throws {
        // Реальное хранилище счётчиков composition root'а app-хоста
        // (SwiftUI_MyWorkoutsApp.dependenciesForTesting): PreferenceDataStoreFactory
        // не экспортирована в SharedKit — инстанс на temp-файле из Swift
        // не собрать, а второй AppDependencies в процессе тестов невозможен
        // (DataStore бросает IllegalStateException на второй create для
        // того же файла). reset() всегда опустошает счётчики, поэтому
        // проверка инвариантна к предыстории.
        let dependencies = try #require(
            SwiftUI_MyWorkoutsApp.dependenciesForTesting,
            "Composition root app-хоста не инициализирован к моменту тестов"
        )
        let countersStore = dependencies.reviewCountersDataStore
        let incrementError: (any Error)? = await withCheckedContinuation { continuation in
            countersStore.incrementCreatedEntriesCount { continuation.resume(returning: $0) }
        }
        #expect(incrementError == nil, "Инкремент счётчика не должен падать")
        let before = await FlowCollectors.firstFlowValue(of: countersStore.counters)
        let beforeCount = (before as? ReviewCounters)?.createdEntriesCount ?? 0
        #expect(beforeCount >= 1, "Счётчик incremented до удаления")

        let repository = FakeAppDataRepository()
        let viewModel = makeViewModel(
            repository: repository,
            reviewCountersResetter: DataStoreReviewCountersResetter(dataStore: countersStore)
        )

        viewModel.deleteAllData()

        try await waitUntil(
            { viewModel.uiState.result == .deleted },
            "Удаление завершено успешно"
        )
        let after = await FlowCollectors.firstFlowValue(of: countersStore.counters)
        let afterCount = (after as? ReviewCounters)?.createdEntriesCount ?? 0
        #expect(afterCount == 0, "Счётчики review сброшены ровно после успешного удаления")
    }

    @Test("Удаление публикует deleted только после завершения сброса счётчиков review")
    func deleteAllDataPublishesDeletedOnlyAfterResetCompletes() async throws {
        // Android-контракт (AppDataViewModel.kt, onSuccess-ветка
        // deleteAllData): reset() — suspend-вызов, его завершение
        // предшествует возврату DELETED. Гейт-двойник делает момент
        // завершения сброса управляемым: пока сброс не завершён,
        // результат .deleted опубликоваться не может.
        let resetter = GatedReviewCountersResetter()
        let viewModel = makeViewModel(repository: FakeAppDataRepository(), reviewCountersResetter: resetter)

        viewModel.deleteAllData()

        try await waitUntil(
            { resetter.isResetCalled },
            "Сброс счётчиков запрошен веткой успеха удаления"
        )

        // Квант ожидания: fire-and-forget публикация успела бы состояться
        // за этот квант (путь — только хопы MainActor, внешних ожиданий
        // нет); при ожидаемом контракте VM стоит на гейте, результата нет.
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(
            viewModel.uiState.result != .deleted,
            ".deleted не публикуется, пока сброс счётчиков не завершён"
        )

        resetter.release()

        try await waitUntil(
            { viewModel.uiState.result == .deleted },
            "После завершения сброса — результат deleted"
        )
        #expect(!viewModel.uiState.isBusy, "busy сброшен по завершении")
    }

    @Test("Сбой сброса счётчиков не перечёркивает deleted и логируется тихо")
    func deleteAllDataWhenResetFailsStillReportsDeletedWithCrashLog() async throws {
        // Паритет Android deleteAllData_whenResetCountersFails_
        // stillReportsDeletedWithCrashLog: успех удаления не должен
        // зависеть от служебных счётчиков — результат .deleted, сбой —
        // тихий лог через crash-репортер.
        let resetter = GatedReviewCountersResetter()
        let viewModel = makeViewModel(repository: FakeAppDataRepository(), reviewCountersResetter: resetter)

        viewModel.deleteAllData()

        try await waitUntil(
            { resetter.isResetCalled },
            "Сброс счётчиков запрошен веткой успеха удаления"
        )
        resetter.release(NSError(
            domain: "AppDataViewModelTests",
            code: 3,
            userInfo: [NSLocalizedDescriptionKey: "Сбой файла счётчиков"]
        ))

        try await waitUntil(
            { viewModel.uiState.result == .deleted },
            "Сбой сброса счётчиков не перечёркивает успех удаления"
        )
        #expect(!viewModel.uiState.isBusy)
        let entry = try #require(
            crashReporter.logged.first,
            "Сбой сброса фиксируется тихим логом через crash-репортер"
        )
        let message = try #require(entry.message, "В записи лога есть сообщение")
        #expect(
            message.contains(Self.reviewCountersFailureContext),
            "В логе — контекст сбоя хранилища счётчиков"
        )
    }

    @Test("При сбое удаления счётчики review не сбрасываются")
    func deleteAllDataWhenRepositoryFailsDoesNotResetReviewCounters() async throws {
        // Паритет Android deleteAllData_whenRepositoryFails_
        // reviewCountersNotTouched: reset вызывается только в ветке успеха.
        let repository = FakeAppDataRepository()
        repository.deleteAllDataError = NSError(
            domain: "AppDataViewModelTests",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "БД недоступна"]
        )
        let resetter = GatedReviewCountersResetter()
        let viewModel = makeViewModel(repository: repository, reviewCountersResetter: resetter)

        viewModel.deleteAllData()

        try await waitUntil(
            { viewModel.uiState.result == .errorDelete },
            "Сбой массового удаления — ошибка удаления"
        )
        #expect(!resetter.isResetCalled, "Сброс счётчиков вызывается только в ветке успеха")
    }

    @Test("Удаление эмитит user_action DELETE_ALL_DATA")
    func deleteAllDataEmitsUserActionDeleteAllData() async throws {
        let repository = FakeAppDataRepository()
        let viewModel = makeViewModel(repository: repository)

        viewModel.deleteAllData()

        try await waitUntil(
            { viewModel.uiState.result == .deleted },
            "Удаление завершено"
        )
        #expect(analytics.events.count == 1, "На успехе других событий нет")
        #expect(analytics.hasUserAction(.DELETE_ALL_DATA))
    }

    // MARK: - Одноразовый результат

    @Test("clearResult сбрасывает одноразовый результат")
    func clearResultResetsResultToNull() async throws {
        let repository = await makeBoxedFake()
        let viewModel = makeViewModel(repository: repository)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-clear-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        viewModel.exportBackup(to: url)
        try await waitUntil(
            { viewModel.uiState.result == .exported },
            "Экспорт завершён"
        )

        viewModel.clearResult()

        #expect(viewModel.uiState.result == nil, "Одноразовое событие сброшено")
    }
}
