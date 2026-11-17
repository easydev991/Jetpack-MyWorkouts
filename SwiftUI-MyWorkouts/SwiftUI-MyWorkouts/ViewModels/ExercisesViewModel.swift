import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет ExercisesUiState.kt)

/// Вкладка экрана «Упражнения» (custom-categories, design Decision 6):
/// хранится в VM, НЕ персистится между запусками приложения. Raw-значения —
/// имена Kotlin-констант (значение события аналитики — имя в lowercase).
enum ExercisesTab: String {
    /// Список упражнений (каталог).
    case exercises = "EXERCISES"

    /// Список активных категорий.
    case categories = "CATEGORIES"
}

/// UI State экрана «Упражнения» (вкладка каталога + вкладка категорий) —
/// паритет ExercisesUiState.kt: иерархия Loading/Success без отдельного
/// Error — единственный источник — офлайн Room-Flow. Пустое состояние
/// вычисляется из списков на use site, без отдельного case.
enum ExercisesUiState {
    /// Начальное состояние до первых эмиссий репозитория.
    case loading

    /// Загруженное состояние: каталог + категории + вкладка + pending-
    /// состояния подтверждений + one-shot ошибки + признак непустого архива.
    case success(ExercisesSuccessState)
}

/// Поля Success экрана «Упражнения» (зеркало ExercisesUiState.Success.kt).
struct ExercisesSuccessState {
    /// Список упражнений каталога (может быть пустым).
    var exercises: [Exercise] = []

    /// Активные категории — стандартные и кастомные, сортировка на стороне
    /// SQL (custom-categories, spec «Вкладка „Категории“ — список»).
    var categories: [SharedKit.Category] = []

    /// Выбранная вкладка (переживает пересоздание view, не персистится).
    var selectedTab: ExercisesTab = .exercises

    /// Идентификатор упражнения с открытым алертом подтверждения удаления
    /// (`nil` — алерт закрыт; паритет pendingDeleteId, design Decision 3).
    var pendingDeleteId: Int64?

    /// Причина ошибки удаления упражнения для одноразового снекбара;
    /// `nil` — нет ошибки. Сбрасывается через onErrorShown() после показа.
    var deleteError: DeleteExerciseError?

    /// Флаг ошибки архивации упражнения для одноразового снекбара (guard
    /// последнего активного, prevent-from-archiving-all); `false` — нет
    /// ошибки. Сбрасывается через onErrorShown() вместе с deleteError.
    var archiveError = false

    /// Идентификатор упражнения с открытым алертом подтверждения архивации
    /// (`nil` — закрыт; паттерн pendingDeleteId, design Decision 7).
    var pendingArchiveId: Int64?

    /// Идентификатор категории с открытым алертом подтверждения удаления
    /// (`nil` — закрыт).
    var pendingCategoryDeleteId: Int64?

    /// Причина ошибки удаления категории для одноразового снекбара.
    var categoryDeleteError: DeleteCategoryError?

    /// Флаг ошибки архивации категории для одноразового снекбара.
    var categoryArchiveError = false

    /// Идентификатор категории с открытым алертом подтверждения архивации.
    var pendingCategoryArchiveId: Int64?

    /// Реактивный признак «в архиве есть упражнения или категории» —
    /// условная видимость кнопки архива (exercises-archive design Decision 2).
    var hasArchived = false
}

// MARK: - ViewModel

/// ViewModel экрана «Упражнения» (вкладки каталога и категорий) — паритет
/// ExercisesViewModel.kt, design D3: тонкий @Observable над реактивными
/// потоками ядра. Списки приходят реактивно (весь каталог — `exercises("")`,
/// НЕ разовый `getAllExercises()`), будущие создание/удаление обновляют
/// состояние без ручного refresh.
///
/// Удаление упражнения — двухшаговое: requestDelete → pre-check FK по
/// реактивному кешу `exerciseIdsWithLinkedEntries` → либо снекбар
/// HasLinkedEntries без алерта, либо pendingDeleteId; confirmDelete маппит
/// исход ядра в типизированные причины снекбара (LinkedEntries/Standard/
/// LastActive → соответствующие варианты DeleteExerciseError, прочее →
/// Other). Категории — тот же паттерн с pre-check
/// `categoryNamesWithLinkedExercises` по имени.
///
/// Особенности интеропа против Android-VM (бокс kotlin.Result непрозрачен,
/// DatabaseInteropSmokeTests.swift:44-48): исход suspend-вызовов
/// (`deleteExercise`/`setArchived`/`deleteCategory`/`setCategoryArchived`)
/// дискриминируется по каналу завершения — NSError (оригинальное исключение
/// через `kotlinException`) либо неразвёрнутый Result-бокс (класс исключения
/// виден в описании «Failure(...Exception...)»). Loading снимается после
/// первых эмиссий всех пяти потоков — списков каталога/категорий/архива и
/// pre-check кешей: паритет stateIn(WhileSubscribed) с небольшим запасом,
/// гарантирующим прогрев pre-check кешей к первому тапу (на Android их
/// прогревает SharingStarted.Eagerly).
@Observable
final class ExercisesViewModel {
    private(set) var uiState: ExercisesUiState = .loading

    private let repository: RoomWorkoutDataRepository
    /// Настройки приложения (opt-out диалога архивации, archive-alert-hide);
    /// `nil` — тестовый seam без DataStore: opt-out недостижим, всегда путь
    /// диалога (паттерн опционального dataStore EntryCreateViewModel).
    private let dataStore: AppSettingsDataStore?
    private let analyticsProvider: AnalyticsProvider
    private let crashReporter: CrashReporter

    // Источники состояния (MainActor) — паритет combine-каскада Kotlin:
    // обновление списков не сбрасывает открытые алерты и one-shot ошибки.
    private var exercises: [Exercise] = []
    private var categories: [SharedKit.Category] = []
    private var hasArchived = false
    private var selectedTab: ExercisesTab = .exercises
    private var pendingDeleteId: Int64?
    private var deleteError: DeleteExerciseError?
    private var archiveError = false
    private var pendingArchiveId: Int64?
    private var pendingCategoryDeleteId: Int64?
    private var categoryDeleteError: DeleteCategoryError?
    private var categoryArchiveError = false
    private var pendingCategoryArchiveId: Int64?

    // Реактивные pre-check кеши (паритет Eagerly stateIn с initialValue
    // пусто): решение на тапе синхронное по кешу — без async-обвязки.
    private var exerciseIdsWithLinkedEntries: Set<Int64> = []
    private var categoryNamesWithLinkedExercises: Set<String> = []

    private var exercisesLoaded = false
    private var categoriesLoaded = false
    private var hasArchivedLoaded = false
    private var linkedIdsLoaded = false
    private var categoryNamesLoaded = false

    private let exercisesCollector = ReactiveFlowCollector()
    private let categoriesCollector = ReactiveFlowCollector()
    private let hasArchivedCollector = ReactiveFlowCollector()
    private let linkedIdsCollector = ReactiveFlowCollector()
    private let categoryNamesCollector = ReactiveFlowCollector()

    init(
        repository: RoomWorkoutDataRepository,
        dataStore: AppSettingsDataStore? = nil,
        analyticsProvider: AnalyticsProvider,
        crashReporter: CrashReporter
    ) {
        self.repository = repository
        self.dataStore = dataStore
        self.analyticsProvider = analyticsProvider
        self.crashReporter = crashReporter

        // Все свойства инициализированы — можно замыкать self.
        exercisesCollector.onValue = { [weak self] value in
            guard let self else { return }
            exercises = (value as? NSArray) as? [Exercise] ?? []
            exercisesLoaded = true
            refreshUiState()
        }
        repository.exercises(query: "").collect(collector: exercisesCollector) { _ in }

        categoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            categories = (value as? NSArray) as? [SharedKit.Category] ?? []
            categoriesLoaded = true
            refreshUiState()
        }
        repository.categories().collect(collector: categoriesCollector) { _ in }

        hasArchivedCollector.onValue = { [weak self] value in
            guard let self else { return }
            hasArchived = (value as? NSNumber)?.boolValue ?? false
            hasArchivedLoaded = true
            refreshUiState()
        }
        repository.hasArchived().collect(collector: hasArchivedCollector) { _ in }

        linkedIdsCollector.onValue = { [weak self] value in
            guard let self else { return }
            // Kotlin Set бриджится как NSSet (прецедент ReviewCounters.passedMilestones)
            let set = value as? NSSet ?? NSSet()
            exerciseIdsWithLinkedEntries = Set(set.compactMap { ($0 as? NSNumber)?.int64Value })
            linkedIdsLoaded = true
            refreshUiState()
        }
        repository.exerciseIdsWithLinkedEntries().collect(collector: linkedIdsCollector) { _ in }

        categoryNamesCollector.onValue = { [weak self] value in
            guard let self else { return }
            let set = value as? NSSet ?? NSSet()
            categoryNamesWithLinkedExercises = Set(set.compactMap { $0 as? String })
            categoryNamesLoaded = true
            refreshUiState()
        }
        repository.categoryNamesWithLinkedExercises().collect(collector: categoryNamesCollector) { _ in }
    }

    deinit {
        exercisesCollector.isStopped = true
        categoriesCollector.isStopped = true
        hasArchivedCollector.isStopped = true
        linkedIdsCollector.isStopped = true
        categoryNamesCollector.isStopped = true
    }

    // MARK: - Удаление упражнения

    /// Запрашивает удаление упражнения: если на него ссылаются записи (FK) —
    /// сразу снекбар HasLinkedEntries без открытия алерта; иначе —
    /// pendingDeleteId для алерта. Решение синхронное по кешу
    /// (design Decision 8).
    func requestDelete(item: Exercise) {
        if exerciseIdsWithLinkedEntries.contains(item.id) {
            deleteError = DeleteExerciseError.HasLinkedEntries.shared
            refreshUiState()
            return
        }
        pendingDeleteId = item.id
        refreshUiState()
    }

    /// Закрывает алерт подтверждения удаления без удаления.
    func cancelDelete() {
        pendingDeleteId = nil
        refreshUiState()
    }

    /// Подтверждает удаление из алерта: deleteExercise через ядро; pending
    /// сбрасывается при любом исходе, failure маппится в снекбар-причину
    /// (паритет confirmDelete, design Decision 3). Аналитика — user_action
    /// DELETE на вызове операции (design D10); сбой — AppError(DELETE_EXERCISE)
    /// + crash-репортер + лог.
    func confirmDelete() {
        guard let id = pendingDeleteId else { return }
        analyticsProvider.log(event: .UserAction(action: .DELETE, value: nil))
        repository.deleteExercise(id: id) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.pendingDeleteId = nil
                if let mapped = Self.deleteExerciseError(error: error, outcome: outcome) {
                    let throwable = Self.asThrowable(error: error, outcome: outcome)
                    self.crashReporter.logException(throwable: throwable, message: "Удаление упражнения")
                    self.analyticsProvider.log(
                        event: .AppError(operation: .DELETE_EXERCISE, throwable: throwable)
                    )
                    NSLog(
                        "deleteExercise failed for id=\(id): \(Self.outcomeDescription(error: error, outcome: outcome))"
                    )
                    self.deleteError = mapped
                } else {
                    self.deleteError = nil
                }
                self.refreshUiState()
            }
        }
    }

    /// Сбрасывает пару каналов ошибок упражнения — deleteError и archiveError
    /// — после показа снекбара, one-shot семантика (design Decision 6).
    func onErrorShown() {
        deleteError = nil
        archiveError = false
        refreshUiState()
    }

    // MARK: - Архивация упражнения (exercises-archive, §3.5)

    /// Запрашивает архивацию: opt-out-флаг читается на тапе (паритет
    /// `dataStore.dontShowArchiveDialog.first()`) — при «больше не показывать»
    /// архивация выполняется сразу (guard-фейл — тот же archiveError, design
    /// Decision 1 — второй барьер), иначе — pendingArchiveId для алерта.
    /// Архивация без pre-check: FK-ограничений нет, доступна всем типам.
    func requestArchive(item: Exercise) {
        guard let dataStore else {
            // Без хранилища настроек (тестовый seam) opt-out недостижим.
            pendingArchiveId = item.id
            refreshUiState()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let raw = await firstFlowValue(of: dataStore.dontShowArchiveDialog)
            if (raw as? NSNumber)?.boolValue ?? false {
                // Диалог не показывается: фактическое действие — здесь
                // (design D10 — user_action на точке действия).
                analyticsProvider.log(event: .UserAction(action: .ARCHIVE, value: nil))
                archiveExercise(id: item.id)
                return
            }
            pendingArchiveId = item.id
            refreshUiState()
        }
    }

    /// Закрывает алерт подтверждения архивации без архивации.
    func cancelArchive() {
        pendingArchiveId = nil
        refreshUiState()
    }

    /// Подтверждает архивацию из алерта: setArchived(true); pending
    /// сбрасывается при любом исходе — failure не показывается (архивация
    /// обратима, повторный requestArchive достаточен), кроме guard-фейла
    /// последнего активного → снекбар archiveError (design Decision 5).
    /// `suppress` — вместе с архивацией записать флаг «больше не показывать»
    /// в DataStore (archive-alert-hide).
    func confirmArchive(suppress: Bool = false) {
        guard let id = pendingArchiveId else { return }
        analyticsProvider.log(event: .UserAction(action: .ARCHIVE, value: nil))
        repository.setArchived(id: id, isArchived: true) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.handleExerciseArchiveOutcome(error: error, outcome: outcome, id: id)
                self.pendingArchiveId = nil
                if suppress, let dataStore = self.dataStore {
                    dataStore.setDontShowArchiveDialog(value: true) { _ in }
                }
                self.refreshUiState()
            }
        }
    }

    // MARK: - Вкладки и категории (custom-categories, этап 5)

    /// Выбирает вкладку экрана; выбор не персистится. Аналитика — имя вкладки
    /// в value (канон OverviewViewModel.selectTab, design D11).
    func selectTab(tab: ExercisesTab) {
        analyticsProvider.log(
            event: .UserAction(action: .SELECT_CATEGORIES_TAB, value: tab.rawValue.lowercased())
        )
        selectedTab = tab
        refreshUiState()
    }

    /// Запрашивает удаление категории: если на неё ссылается хотя бы одно
    /// упражнение — сразу снекбар UsedByExercises без алерта; иначе —
    /// pendingCategoryDeleteId (design Decision 4).
    func requestCategoryDelete(category: SharedKit.Category) {
        if categoryNamesWithLinkedExercises.contains(category.name) {
            categoryDeleteError = DeleteCategoryError.UsedByExercises.shared
            refreshUiState()
            return
        }
        pendingCategoryDeleteId = category.id
        refreshUiState()
    }

    /// Закрывает алерт удаления категории без удаления.
    func cancelCategoryDelete() {
        pendingCategoryDeleteId = nil
        refreshUiState()
    }

    /// Подтверждает удаление категории из алерта: deleteCategory через ядро;
    /// pending сбрасывается при любом исходе, failure маппится в
    /// снекбар-причину (паритет confirmCategoryDelete, design Decision 4).
    func confirmCategoryDelete() {
        guard let id = pendingCategoryDeleteId else { return }
        analyticsProvider.log(event: .UserAction(action: .DELETE_CATEGORY, value: nil))
        repository.deleteCategory(id: id) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.pendingCategoryDeleteId = nil
                if let mapped = Self.deleteCategoryError(error: error, outcome: outcome) {
                    let throwable = Self.asThrowable(error: error, outcome: outcome)
                    self.crashReporter.logException(throwable: throwable, message: "Удаление категории")
                    self.analyticsProvider.log(
                        event: .AppError(operation: .DELETE_CATEGORY, throwable: throwable)
                    )
                    NSLog(
                        "deleteCategory failed for id=\(id): \(Self.outcomeDescription(error: error, outcome: outcome))"
                    )
                    self.categoryDeleteError = mapped
                } else {
                    self.categoryDeleteError = nil
                }
                self.refreshUiState()
            }
        }
    }

    /// Сбрасывает пару каналов ошибок категории — categoryDeleteError и
    /// categoryArchiveError (паттерн onErrorShown).
    func onCategoryErrorShown() {
        categoryDeleteError = nil
        categoryArchiveError = false
        refreshUiState()
    }

    /// Запрашивает архивацию категории: при dontShowCategoryArchiveDialog —
    /// немедленная архивация без алерта (guard-фейл — categoryArchiveError);
    /// иначе — pendingCategoryArchiveId (design Decision 8, паттерн
    /// requestArchive). Флаг упражнений dontShowArchiveDialog НЕ читается —
    /// ключи независимы.
    func requestCategoryArchive(id: Int64) {
        guard let dataStore else {
            pendingCategoryArchiveId = id
            refreshUiState()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let raw = await firstFlowValue(of: dataStore.dontShowCategoryArchiveDialog)
            if (raw as? NSNumber)?.boolValue ?? false {
                analyticsProvider.log(event: .UserAction(action: .ARCHIVE_CATEGORY, value: nil))
                archiveCategory(id: id)
                return
            }
            pendingCategoryArchiveId = id
            refreshUiState()
        }
    }

    /// Закрывает алерт архивации категории без архивации.
    func cancelCategoryArchive() {
        pendingCategoryArchiveId = nil
        refreshUiState()
    }

    /// Подтверждает архивацию категории из алерта: setCategoryArchived(true);
    /// pending сбрасывается при любом исходе (архивация обратима), кроме
    /// guard-фейла последней активной → снекбар categoryArchiveError.
    /// `suppress` — записать отдельный категорийный флаг «больше не
    /// показывать».
    func confirmCategoryArchive(suppress: Bool = false) {
        guard let id = pendingCategoryArchiveId else { return }
        analyticsProvider.log(event: .UserAction(action: .ARCHIVE_CATEGORY, value: nil))
        repository.setCategoryArchived(id: id, isArchived: true) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.handleCategoryArchiveOutcome(error: error, outcome: outcome, id: id)
                self.pendingCategoryArchiveId = nil
                if suppress, let dataStore = self.dataStore {
                    dataStore.setDontShowCategoryArchiveDialog(value: true) { _ in }
                }
                self.refreshUiState()
            }
        }
    }

    // MARK: - Приватно

    /// Успешное состояние собирается из источников; до первых эмиссий всех
    /// пяти потоков остаёмся в Loading (паритет initialValue stateIn —
    /// с запасом на прогрев pre-check кешей, см. doc класса).
    private var hasLoaded: Bool {
        exercisesLoaded && categoriesLoaded && hasArchivedLoaded && linkedIdsLoaded && categoryNamesLoaded
    }

    private func refreshUiState() {
        guard hasLoaded else { return }
        uiState = .success(ExercisesSuccessState(
            exercises: exercises,
            categories: categories,
            selectedTab: selectedTab,
            pendingDeleteId: pendingDeleteId,
            deleteError: deleteError,
            archiveError: archiveError,
            pendingArchiveId: pendingArchiveId,
            pendingCategoryDeleteId: pendingCategoryDeleteId,
            categoryDeleteError: categoryDeleteError,
            categoryArchiveError: categoryArchiveError,
            pendingCategoryArchiveId: pendingCategoryArchiveId,
            hasArchived: hasArchived
        ))
    }

    /// Немедленная архивация упражнения (opt-out-путь requestArchive):
    /// только guard-фейл ломает тишину (design Decision 5).
    private func archiveExercise(id: Int64) {
        repository.setArchived(id: id, isArchived: true) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.handleExerciseArchiveOutcome(error: error, outcome: outcome, id: id)
                self.refreshUiState()
            }
        }
    }

    /// Немедленная архивация категории (opt-out-путь requestCategoryArchive).
    private func archiveCategory(id: Int64) {
        repository.setCategoryArchived(id: id, isArchived: true) { [weak self] outcome, error in
            Task { @MainActor in
                guard let self else { return }
                self.handleCategoryArchiveOutcome(error: error, outcome: outcome, id: id)
                self.refreshUiState()
            }
        }
    }

    /// Единый обработчик исхода архивации упражнения (паритет
    /// onFailure-веток): только guard-фейл «последний активный»
    /// (LastActiveExerciseException) выставляет archiveError с телеметрией;
    /// race «не найдено» остаётся тихим — повторный запрос.
    private func handleExerciseArchiveOutcome(error: Error?, outcome: Any?, id: Int64) {
        let throwable = Self.lastActiveException(
            error: error,
            outcome: outcome,
            exceptionType: "LastActiveExerciseException"
        )
        onArchiveGuardFailure(
            throwable: throwable,
            operation: .ARCHIVE_EXERCISE,
            logMessage: "Архивация упражнения заблокирована: id=\(id)"
        ) {
            archiveError = true
        }
    }

    /// Аналог для категорий (LastActiveCategoryException → categoryArchiveError).
    private func handleCategoryArchiveOutcome(error: Error?, outcome: Any?, id: Int64) {
        let throwable = Self.lastActiveException(
            error: error,
            outcome: outcome,
            exceptionType: "LastActiveCategoryException"
        )
        onArchiveGuardFailure(
            throwable: throwable,
            operation: .ARCHIVE_CATEGORY,
            logMessage: "Архивация категории заблокирована: id=\(id)"
        ) {
            categoryArchiveError = true
        }
    }

    /// Единый обработчик guard-фейла «последний активный» (паритет
    /// onArchiveGuardFailure): Crashlytics + AppError + NSLog + выставление
    /// ошибки в канал UiState. `throwable` nil — не guard-фейл, тихий выход.
    private func onArchiveGuardFailure(
        throwable: KotlinThrowable?,
        operation: AppErrorOperation,
        logMessage: String,
        setError: () -> Void
    ) {
        guard let throwable else { return }
        crashReporter.logException(throwable: throwable, message: logMessage)
        analyticsProvider.log(event: .AppError(operation: operation, throwable: throwable))
        // KotlinThrowable не NSError — message из ядра (паритет error.message Android)
        NSLog("\(logMessage): \(throwable.message ?? "nil")")
        setError()
    }

    // MARK: - Дискриминация исходов ядра (интероп без SKIE)

    /// Описание исхода suspend-вызова ядра, возвращающего Kotlin Result:
    /// бокс непрозрачен (DatabaseInteropSmokeTests.swift:44-48) — failure
    /// приходит либо NSError'ом (оригинальное исключение через
    /// `kotlinException`), либо неразвёрнутым Result-боксом — класс
    /// исключения виден только в описании «Failure(...Exception...)».
    private static func outcomeDescription(error: Error?, outcome: Any?) -> String {
        if let nsError = error as NSError?, let exception = nsError.kotlinException {
            return String(describing: type(of: exception))
        }
        return String(describing: outcome)
    }

    /// KotlinThrowable для телеметрии: оригинал из NSError-канала либо
    /// синтезированный из описания Result-бокса.
    private static func asThrowable(error: Error?, outcome: Any?) -> KotlinThrowable {
        if let nsError = error as NSError?,
           let exception = nsError.kotlinException as? KotlinThrowable
        {
            return exception
        }
        return KotlinThrowable(message: outcomeDescription(error: error, outcome: outcome))
    }

    /// Извлекает исключение указанного типа из каналов завершения (паритет
    /// `if (error is LastActiveExerciseException)`); `nil` — не оно.
    private static func lastActiveException(
        error: Error?,
        outcome: Any?,
        exceptionType: String
    ) -> KotlinThrowable? {
        let description = outcomeDescription(error: error, outcome: outcome)
        guard description.contains(exceptionType) else { return nil }
        if let nsError = error as NSError?,
           let exception = nsError.kotlinException as? KotlinThrowable
        {
            return exception
        }
        return KotlinThrowable(message: description)
    }

    /// Маппинг failure-ветки deleteExercise в причину снекбара (паритет
    /// confirmDelete): LinkedEntries → HasLinkedEntries, Standard →
    /// StandardExercise, LastActive → LastActive, прочий failure → Other;
    /// success (известных исключений нет) → nil.
    private static func deleteExerciseError(error: Error?, outcome: Any?) -> DeleteExerciseError? {
        let description = outcomeDescription(error: error, outcome: outcome)
        if description.contains("LinkedEntriesDeletionException") {
            return DeleteExerciseError.HasLinkedEntries.shared
        }
        if description.contains("StandardExerciseDeletionException") {
            return DeleteExerciseError.StandardExercise.shared
        }
        if description.contains("LastActiveExerciseException") {
            return DeleteExerciseError.LastActive.shared
        }
        if error != nil || description.contains("DeletionException") {
            return DeleteExerciseError.Other.shared
        }
        return nil
    }

    /// Маппинг failure-ветки deleteCategory (паритет confirmCategoryDelete):
    /// CategoryInUse → UsedByExercises, Standard → StandardCategory,
    /// LastActive → LastActive, прочий failure → Other.
    private static func deleteCategoryError(error: Error?, outcome: Any?) -> DeleteCategoryError? {
        let description = outcomeDescription(error: error, outcome: outcome)
        if description.contains("CategoryInUseDeletionException") {
            return DeleteCategoryError.UsedByExercises.shared
        }
        if description.contains("StandardCategoryDeletionException") {
            return DeleteCategoryError.StandardCategory.shared
        }
        if description.contains("LastActiveCategoryException") {
            return DeleteCategoryError.LastActive.shared
        }
        if error != nil || description.contains("DeletionException") {
            return DeleteCategoryError.Other.shared
        }
        return nil
    }
}
