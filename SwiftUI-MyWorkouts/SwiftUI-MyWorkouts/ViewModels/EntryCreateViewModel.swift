import Foundation
import Observation
import SharedKit

// MARK: - ViewModel

/// ViewModel экрана создания записи о выполнении (FAB) — паритет
/// EntryCreateViewModel.kt, design D3: санитайзинг ввода, сброс
/// типозависимого поля при смене типа измерения, клэмп времени на момент
/// открытия, сборка `ExerciseEntry` и сохранение через ядро.
///
/// Сохранение (создание) идёт через `repository.addEntry` — EntryValidator
/// ядра проверяет запись до записи в БД. Review-запрос после успешного
/// создания (паритет хука planReviewMilestone Android-VM: инкремент
/// счётчиков → решение ReviewMilestoneDecider → запуск флоу) —
/// инжектируемый seam: роут (RootView) передаёт вызов
/// `reviewAutoRequestCoordinator.requestReviewIfNeeded()` из своего
/// composition root'а, чтобы unit-тесты не трогали процессовые хранилища
/// счётчиков и VM не зависела от глобальных ссылок.
///
/// Edit-режим (entry-edit-mode, паритет Android-VM): оригинал приходит
/// реактивно — `observeEntry` (полная запись: `createdAt`/`exerciseId`
/// для updateEntry и diff-а `hasChanges`), `entryById` предзаполняет
/// поля формы первой эмиссией (паттерн EntryDetailViewModel); исходное
/// упражнение и выбор пикера резолвятся по id одним снимком каталога/
/// архива (suspend `getExercise` из Swift недоступен — бокс
/// `kotlin.Result` opaque, см. [resolveExerciseById]). `hasChanges`
/// считается diff-ом черновика с оригиналом, сохранение —
/// `repository.updateEntry` с `id`/`createdAt` оригинала (`modifiedAt`
/// ставит репозиторий), review-планирование не вызывается.
///
/// Исход addEntry проверяется реактивно — в списке появляется запись с id
/// больше максимума до записи; исход updateEntry — фасадом `CoreOutcome`
/// (Utilities, design D9: NSError-канал либо бокс «Failure(...)»).
///
/// Не портировано (паритет-гэп против Android-VM): предзаполнение полей из
/// истории упражнения (`exerciseHistory`) в create-режиме.
@Observable
final class EntryCreateViewModel {
    /// Id отсутствующей записи — режим создания (паритет
    /// `Screen.EntryCreate.NO_ENTRY_ID`).
    static let noEntryId: Int64 = -1

    /// UI State экрана: поля ввода + производные каталог/видимость.
    /// Сеттер — тестовый seam: ввод «0» повторов недостижим через
    /// санитайзеры handler'ов; экран читает состояние, мутирует только VM.
    var uiState: EntryCreateUiState

    private let repository: RoomWorkoutDataRepository
    private let nowProvider: () -> Int64
    private let planReviewMilestone: () async -> Void

    /// Момент открытия экрана — фиксируется один раз (паритет openMomentMillis).
    private let openMomentMillis: Int64

    /// Исходное упражнение edit-режима уже резолвится (однократно) —
    /// повторные эмиссии выбор не перетирают (exercises-archive §8.5).
    private var hasResolvedOriginalExercise = false

    /// Id маршрута: [noEntryId] — создание, иначе — редактирование.
    private let entryId: Int64

    /// Реактивный предзаполнитель полей формы edit-режима (первая эмиссия
    /// `entryById`); в create-режиме не подписывается.
    private let entryCollector = ReactiveFlowCollector()

    /// Коллектор полной записи edit-режима (`observeEntry`) — источник
    /// `createdAt`/`exerciseId` оригинала; в create-режиме не подписывается.
    private let originalEntryCollector = ReactiveFlowCollector()

    /// Снимок записи edit-режима (из реактивного `observeEntry`): `id`/
    /// `createdAt`/`exerciseId` — для updateEntry и diff-а `hasChanges`.
    /// `nil` — режим создания или запись не найдена (паритет originalEntry
    /// Android-VM).
    private var originalEntry: ExerciseEntry?

    /// Поля формы уже предзаполнены первой эмиссией `entryById` —
    /// повторные эмиссии предзаполнение не трогают.
    private var hasPrefilledFields = false

    /// Реактивный вход видимости полей DataStore (паритет combine).
    private var visibility: [EntryField: Bool] = [:]
    private let reactiveCollectors: [ReactiveFlowCollector]

    init(
        repository: RoomWorkoutDataRepository,
        entryId: Int64 = EntryCreateViewModel.noEntryId,
        nowProvider: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        dataStore: AppSettingsDataStore? = nil,
        planReviewMilestone: @escaping () async -> Void
    ) {
        let openMoment = nowProvider()
        self.repository = repository
        self.nowProvider = nowProvider
        self.planReviewMilestone = planReviewMilestone
        self.entryId = entryId
        self.openMomentMillis = openMoment
        self.uiState = Self.initialState(
            nowMillis: openMoment,
            isEditMode: entryId != Self.noEntryId
        )

        var collectors = [ReactiveFlowCollector]()
        var visibilityCollector: ReactiveFlowCollector?
        if let dataStore {
            let collector = ReactiveFlowCollector()
            visibilityCollector = collector
            collectors.append(collector)
        }
        if entryId != Self.noEntryId {
            collectors.append(contentsOf: [entryCollector, originalEntryCollector])
        }
        self.reactiveCollectors = collectors

        // Все свойства инициализированы — можно замыкать self.
        if let dataStore, let visibilityCollector {
            visibilityCollector.onValue = { [weak self] value in
                guard let self else { return }
                self.visibility = Self.visibilityMap(value)
                applyVisibility()
            }
            dataStore.entryFieldVisibility.collect(collector: visibilityCollector) { _ in }
        }
        if entryId != Self.noEntryId {
            entryCollector.onValue = { [weak self] value in
                guard let self else { return }
                prefillFields(from: value as? EntryListItem)
            }
            repository.entryById(id: entryId).collect(collector: entryCollector) { _ in }
            originalEntryCollector.onValue = { [weak self] value in
                guard let self else { return }
                consumeOriginalEntry(value as? ExerciseEntry)
            }
            repository.observeEntry(id: entryId).collect(collector: originalEntryCollector) { _ in }
        }
    }

    deinit {
        for collector in reactiveCollectors {
            collector.isStopped = true
        }
    }

    // MARK: - Ввод (паритет handler'ов EntryCreateViewModel.kt)

    /// Rebuild целого state (let-модель, паритет Kotlin copy()): копия с
    /// переопределёнными полями; остальные — из текущего state. Аргумент
    /// без значения (`nil`) — «не менять»; Optional-поля типа (`durationSec`)
    /// — Double-Optional: новый вариант передаётся как `.some(значение)`.
    /// `isEditMode` в rebuild не участвует — задаётся один раз в init.
    private func rebuild(
        selectedExercise: Exercise? = nil,
        setsText: String? = nil,
        repsText: String? = nil,
        durationSec: Int32?? = nil,
        weightText: String? = nil,
        weightTouched: Bool? = nil,
        date: LocalDate? = nil,
        hour: Int32? = nil,
        minute: Int32? = nil,
        comment: String? = nil,
        isSaveError: Bool? = nil,
        hasChanges: Bool? = nil,
        isEntryMissing: Bool? = nil,
        isSetsFieldVisible: Bool? = nil,
        isWeightFieldVisible: Bool? = nil,
        isDateFieldVisible: Bool? = nil,
        isTimeFieldVisible: Bool? = nil,
        isCommentFieldVisible: Bool? = nil
    ) -> EntryCreateUiState {
        let current = uiState
        return EntryCreateUiState(
            selectedExercise: selectedExercise ?? current.selectedExercise,
            setsText: setsText ?? current.setsText,
            repsText: repsText ?? current.repsText,
            durationSec: durationSec ?? current.durationSec,
            weightText: weightText ?? current.weightText,
            weightTouched: weightTouched ?? current.weightTouched,
            date: date ?? current.date,
            hour: hour ?? current.hour,
            minute: minute ?? current.minute,
            openMomentMillis: current.openMomentMillis,
            comment: comment ?? current.comment,
            isSaveError: isSaveError ?? current.isSaveError,
            isEditMode: current.isEditMode,
            hasChanges: hasChanges ?? current.hasChanges,
            isEntryMissing: isEntryMissing ?? current.isEntryMissing,
            isSetsFieldVisible: isSetsFieldVisible ?? current.isSetsFieldVisible,
            isWeightFieldVisible: isWeightFieldVisible ?? current.isWeightFieldVisible,
            isDateFieldVisible: isDateFieldVisible ?? current.isDateFieldVisible,
            isTimeFieldVisible: isTimeFieldVisible ?? current.isTimeFieldVisible,
            isCommentFieldVisible: isCommentFieldVisible ?? current.isCommentFieldVisible
        )
    }

    /// Выбирает упражнение; типозависимое поле стирается только при смене
    /// типа измерения, в пределах одного типа значение сохраняется.
    func onExerciseChange(exercise: Exercise) {
        uiState = rebuild(
            selectedExercise: exercise,
            repsText: exercise.measuredBy === ExerciseMeasuredBy.reps ? nil : "",
            durationSec: exercise.measuredBy === ExerciseMeasuredBy.time ? nil : .some(nil),
            isSaveError: false
        )
        refreshHasChanges()
    }

    /// Ввод подходов: нецифровые символы и ведущие нули отбрасываются.
    func onSetsChange(text: String) {
        uiState = rebuild(setsText: sanitizeNumber(text), isSaveError: false)
        refreshHasChanges()
    }

    /// Ввод повторов: нецифровые символы и ведущие нули отбрасываются.
    func onRepsChange(text: String) {
        uiState = rebuild(repsText: sanitizeNumber(text), isSaveError: false)
        refreshHasChanges()
    }

    /// Ввод доп. веса: десятичный санитайзинг; поле помечается изменённым.
    func onWeightChange(text: String) {
        uiState = rebuild(weightText: sanitizeWeight(text), weightTouched: true, isSaveError: false)
        refreshHasChanges()
    }

    /// Выбор длительности (`nil` — сброс).
    func onDurationChange(durationSec: Int32?) {
        uiState = rebuild(durationSec: .some(durationSec), isSaveError: false)
        refreshHasChanges()
    }

    /// Смена даты выполнения; на дне открытия позднее время клэмпится.
    /// SwiftUI `DatePicker` даёт Foundation `Date` — локальная дата
    /// вычисляется в системной зоне (паритет Kotlin-варианта с LocalDate).
    func onDateChange(date: Date) {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let localDate = LocalDate(
            year: Int32(components.year ?? 1970),
            month: Int32(components.month ?? 1),
            day: Int32(components.day ?? 1)
        )
        let clamped = clampToOpenMoment(date: localDate, hour: uiState.hour, minute: uiState.minute)
        uiState = rebuild(date: localDate, hour: clamped.hour, minute: clamped.minute, isSaveError: false)
        refreshHasChanges()
    }

    /// Смена времени выполнения; на дне открытия время клэмпится на момент
    /// открытия, для дат в прошлом время любое.
    func onTimeChange(hour: Int32, minute: Int32) {
        let clamped = clampToOpenMoment(date: uiState.date, hour: hour, minute: minute)
        uiState = rebuild(hour: clamped.hour, minute: clamped.minute, isSaveError: false)
        refreshHasChanges()
    }

    /// Ввод комментария (опциональное поле).
    func onCommentChange(text: String) {
        uiState = rebuild(comment: text, isSaveError: false)
        refreshHasChanges()
    }

    // MARK: - Выбор упражнения из пикера (exercise-picker-screen)

    /// Упражнение выбрано на экране пикера (design D4): резолв по id —
    /// одним снимком каталога/архива. Успех с ненулевым упражнением —
    /// [onExerciseChange] (сброс типозависимого поля на смене типа);
    /// null/failure — поле не меняется (паритет getExercise → null/failure
    /// Android-VM). Координатор доставляет только id (D4).
    func onExercisePicked(id: Int64) {
        Task { @MainActor [weak self] in
            guard let self, let exercise = await resolveExerciseById(id: id) else { return }
            onExerciseChange(exercise: exercise)
        }
    }

    /// Резолв упражнения по id одним снимком реактивных списков — активный
    /// каталог, затем архив (exercises-archive §8.5); `nil` — id нет ни там,
    /// ни там. Suspend `getExercise` из Swift недоступен: бокс
    /// `kotlin.Result` в ObjC-мосте opaque — completion отдаёт
    /// «Success(...)/Failure(...)» (класс `SharedKit_kobjcc5`), значение
    /// нераспаковываемо (паттерн `firstEntries()` и
    /// `ExerciseDetailViewModel`: снимок каталога с фильтром по id).
    private func resolveExerciseById(id: Int64) async -> Exercise? {
        if let active = await firstCatalog(), let match = active.first(where: { $0.id == id }) {
            return match
        }
        let archived = await firstArchived()
        return archived?.first(where: { $0.id == id })
    }

    /// Свежий снимок активного каталога (первая эмиссия нового collect).
    private func firstCatalog() async -> [Exercise]? {
        let value = await FlowCollectors.firstFlowValue(of: repository.exercises(query: ""))
        return (value as? NSArray) as? [Exercise]
    }

    /// Свежий снимок архива упражнений (первая эмиссия нового collect).
    private func firstArchived() async -> [Exercise]? {
        let value = await FlowCollectors.firstFlowValue(of: repository.archivedExercises())
        return (value as? NSArray) as? [Exercise]
    }

    // MARK: - Сохранение

    /// Сохраняет запись: валидная форма → `ExerciseEntry` → ядро.
    /// Создание — `repository.addEntry` (валидация — EntryValidator ядра;
    /// успех → review-запрос seam → `onSaved`), редактирование —
    /// `repository.updateEntry` с `id`/`createdAt` оригинала, без
    /// review-запроса (паритет EntryCreateViewModel.save). Провал →
    /// `isSaveError`, экран открыт.
    func save(onSaved: @escaping () -> Void) {
        guard uiState.canSave, let draft = draftOf(uiState, originalEntry: originalEntry) else { return }
        if let original = originalEntry {
            repository.updateEntry(entry: draft) { [weak self] value, error in
                Task { @MainActor in
                    guard let self else { return }
                    if !CoreOutcome(error: error, outcome: value).isFailure {
                        onSaved()
                    } else {
                        self.setSaveError()
                    }
                }
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            // Максимум id до записи: новая запись всегда получает больший
            // (autoincrement) — критерий реактивной проверки исхода.
            // Пустой список — maxId 0 (первая запись имеет id ≥ 1).
            guard let before = await firstEntries() else {
                setSaveError()
                return
            }
            let maxId = before.map(\.id).max() ?? 0
            repository.addEntry(entry: draft) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.setSaveError()
                        return
                    }
                    let after = await self.firstEntries()
                    if let after, after.contains(where: { $0.id > maxId }) {
                        // Review-запрос инициируется только здесь — в ветке
                        // успеха создания, до закрытия экрана (паритет
                        // planReviewMilestone в ветке успеха Android-VM).
                        await self.planReviewMilestone()
                        onSaved()
                    } else {
                        self.setSaveError()
                    }
                }
            }
        }
    }

    // MARK: - Приватно

    /// Производный оверлей: видимость опциональных полей из DataStore
    /// (паритет derivedState). Поля ввода не трогаются.
    private func applyVisibility() {
        uiState = rebuild(
            isSetsFieldVisible: visibility[EntryField.sets] ?? true,
            isWeightFieldVisible: visibility[EntryField.weight] ?? true,
            isDateFieldVisible: visibility[EntryField.date] ?? true,
            isTimeFieldVisible: visibility[EntryField.time] ?? true,
            isCommentFieldVisible: visibility[EntryField.comment] ?? true
        )
    }

    /// Свежий снимок реактивного списка записей (первая эмиссия нового collect).
    private func firstEntries() async -> [EntryListItem]? {
        let value = await FlowCollectors.firstFlowValue(of: repository.entries())
        return (value as? NSArray) as? [EntryListItem]
    }

    /// Сборка черновика `ExerciseEntry` из полей формы — единая точка
    /// нормализации для diff-а [refreshHasChanges] и [save] (паритет
    /// draftOf Android-VM). Create-режим: `id = 0` — назначает БД,
    /// createdAt/modifiedAt — «сейчас» из nowProvider; edit-режим:
    /// `id`/`createdAt`/`modifiedAt` оригинала (репозиторий сам
    /// перетирает `modifiedAt`). `nil` — упражнение не выбрано.
    private func draftOf(
        _ state: EntryCreateUiState,
        originalEntry: ExerciseEntry?
    ) -> ExerciseEntry? {
        guard let exercise = state.selectedExercise else { return nil }
        let now = nowProvider()
        return ExerciseEntry(
            id: originalEntry?.id ?? 0,
            exerciseId: exercise.id,
            workoutId: nil,
            date: entryDateMillis(state.date, hour: state.hour, minute: state.minute),
            sets: Int32(state.setsText) ?? 1,
            reps: exercise.measuredBy === ExerciseMeasuredBy.reps
                ? Int32(state.repsText).map { KotlinInt(int: $0) }
                : nil,
            weightKg: Double(state.weightText).flatMap { $0 > 0 ? KotlinDouble(double: $0) : nil },
            durationSec: exercise.measuredBy === ExerciseMeasuredBy.time
                ? state.durationSec.map { KotlinInt(int: $0) }
                : nil,
            comment: state.comment.isEmpty || state.comment.allSatisfy(\.isWhitespace)
                ? nil
                : state.comment,
            createdAt: originalEntry?.createdAt ?? now,
            modifiedAt: originalEntry?.modifiedAt ?? now
        )
    }

    // MARK: - Edit-режим (entry-edit-mode, паритет EntryCreateViewModel.kt)

    /// Снимок полной записи edit-режима из реактивного `observeEntry`
    /// (suspend `getEntry` из Swift недоступен: бокс `kotlin.Result` в
    /// ObjC-мосте opaque, значение бокса нераспаковываемо). `nil`-эмиссия —
    /// записи с id маршрута нет: `isEntryMissing` (Decision 8, паритет
    /// getEntry → null Android-VM).
    private func consumeOriginalEntry(_ entry: ExerciseEntry?) {
        guard let entry else {
            uiState = rebuild(isEntryMissing: true)
            return
        }
        originalEntry = entry
        resolveOriginalExercise(exerciseId: entry.exerciseId)
        refreshHasChanges()
    }

    /// Однократный резолв исходного упражнения edit-режима по `exerciseId`
    /// (снимок каталога/архива через [resolveExerciseById], без фильтра
    /// архива — exercises-archive §8.5): успех с ненулевым упражнением
    /// подставляется, пока пользователь ещё не сделал выбор вручную
    /// (пикер); null/failure — поле остаётся пустым (паритет getExercise →
    /// null/failure Android-VM).
    private func resolveOriginalExercise(exerciseId: Int64) {
        guard !hasResolvedOriginalExercise else { return }
        hasResolvedOriginalExercise = true
        Task { @MainActor [weak self] in
            guard let self, let exercise = await resolveExerciseById(id: exerciseId) else { return }
            if uiState.selectedExercise == nil {
                uiState = rebuild(selectedExercise: exercise)
                refreshHasChanges()
            }
        }
    }

    /// Предзаполнение полей формы первой эмиссией `entryById` (паттерн
    /// EntryDetailViewModel): значения записи — как есть, клэмп на момент
    /// открытия не применяется (паритет prefillState Android-VM). Пустая
    /// эмиссия до предзаполнения — записи нет ([isEntryMissing]).
    private func prefillFields(from item: EntryListItem?) {
        guard !hasPrefilledFields else { return }
        guard let item else {
            uiState = rebuild(isEntryMissing: true)
            return
        }
        hasPrefilledFields = true
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: Double(item.date) / 1000)
        )
        uiState = rebuild(
            setsText: String(item.sets),
            repsText: item.reps.map { "\($0.intValue)" } ?? "",
            durationSec: .some(item.durationSec.map { Int32($0.intValue) }),
            weightText: item.weightKg.map { "\($0.doubleValue)" } ?? "0",
            date: LocalDate(
                year: Int32(components.year ?? 1970),
                month: Int32(components.month ?? 1),
                day: Int32(components.day ?? 1)
            ),
            hour: Int32(components.hour ?? 0),
            minute: Int32(components.minute ?? 0),
            comment: item.comment ?? ""
        )
        refreshHasChanges()
    }

    /// Пересчёт `hasChanges` diff-ом черновика с оригиналом (паритет
    /// derivedState Android-VM): равенство по значимым полям записи —
    /// `id`/`createdAt`/`modifiedAt` черновика взяты из оригинала. В
    /// create-режиме оригинала нет — `hasChanges` остаётся `false`.
    private func refreshHasChanges() {
        guard let original = originalEntry else { return }
        guard let draft = draftOf(uiState, originalEntry: original) else {
            uiState = rebuild(hasChanges: false)
            return
        }
        uiState = rebuild(hasChanges: !Self.entryMatchesOriginal(draft, original))
    }

    /// Признак провала сохранения — rebuild целого state (let-модель).
    private func setSaveError() {
        uiState = rebuild(isSaveError: true)
    }

    /// Значимые поля записи равны (боксинг Kotlin-типов сравнивается по
    /// значениям).
    private static func entryMatchesOriginal(
        _ draft: ExerciseEntry,
        _ original: ExerciseEntry
    ) -> Bool {
        draft.exerciseId == original.exerciseId
            && draft.date == original.date
            && draft.sets == original.sets
            && draft.reps?.intValue == original.reps?.intValue
            && draft.durationSec?.intValue == original.durationSec?.intValue
            && draft.weightKg?.doubleValue == original.weightKg?.doubleValue
            && draft.comment == original.comment
    }

    /// Дата записи: `LocalDate + час/минута` в epoch millis системной зоны
    /// (паритет entryDateMillis в EntryCreateFormatters.kt).
    private func entryDateMillis(_ date: LocalDate, hour: Int32, minute: Int32) -> Int64 {
        var components = DateComponents()
        components.year = Int(date.year)
        components.month = Int(date.month.ordinal) + 1
        components.day = Int(date.day)
        components.hour = Int(hour)
        components.minute = Int(minute)
        let seconds = Calendar.current.date(from: components)?.timeIntervalSince1970 ?? 0
        return Int64(seconds * 1000)
    }

    /// Клэмп времени на момент открытия экрана: на дне открытия время позже
    /// момента открытия заменяется на момент открытия, без сообщения об
    /// ошибке; для дат в прошлом время любое (паритет clampToOpenMoment).
    private func clampToOpenMoment(
        date: LocalDate,
        hour: Int32,
        minute: Int32
    ) -> (hour: Int32, minute: Int32) {
        let openMoment = Date(timeIntervalSince1970: TimeInterval(openMomentMillis) / 1000)
        let open = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: openMoment
        )
        let openDate = LocalDate(
            year: Int32(open.year ?? 1970),
            month: Int32(open.month ?? 1),
            day: Int32(open.day ?? 1)
        )
        if date != openDate {
            return (hour, minute)
        }
        let openHour = Int32(open.hour ?? 0)
        let openMinute = Int32(open.minute ?? 0)
        let selected = hour * 60 + minute
        let limit = openHour * 60 + openMinute
        return selected > limit ? (openHour, openMinute) : (hour, minute)
    }

    /// Начальное состояние: дата/время — «сейчас» из nowProvider (паритет
    /// initialState; момент открытия не пересчитывается).
    private static func initialState(nowMillis: Int64, isEditMode: Bool) -> EntryCreateUiState {
        let now = Date(timeIntervalSince1970: TimeInterval(nowMillis) / 1000)
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: now
        )
        return EntryCreateUiState(
            date: LocalDate(
                year: Int32(components.year ?? 1970),
                month: Int32(components.month ?? 1),
                day: Int32(components.day ?? 1)
            ),
            hour: Int32(components.hour ?? 0),
            minute: Int32(components.minute ?? 0),
            openMomentMillis: nowMillis,
            isEditMode: isEditMode
        )
    }

    /// Снимок Map<EntryField, Boolean> из потока DataStore видимости полей.
    private static func visibilityMap(_ value: Any?) -> [EntryField: Bool] {
        guard let map = value as? NSDictionary else { return [:] }
        var result: [EntryField: Bool] = [:]
        for (key, raw) in map {
            if let field = key as? EntryField, let flag = (raw as? NSNumber)?.boolValue {
                result[field] = flag
            }
        }
        return result
    }
}

/// Оставляет только цифры и отбрасывает ведущие нули («0a1#2» → «12»)
/// (паритет sanitizeNumber).
private func sanitizeNumber(_ input: String) -> String {
    String(input.filter(\.isNumber).drop { $0 == "0" })
}

/// Санитайзинг десятичного ввода веса: только цифры и один десятичный
/// разделитель; запятая нормализуется в точку; ведущие нули отбрасываются,
/// но одиночный ноль перед точкой сохраняется («000.5» → «0.5»); пустой
/// результат — одиночный «0» (паритет sanitizeWeight).
private func sanitizeWeight(_ input: String) -> String {
    let normalized = String(
        input
            .filter { $0.isNumber || $0 == "." || $0 == "," }
            .map { $0 == "," ? "." : $0 }
    )
    // Не более одной точки — первой: «12.3.4» → «12.34»
    let parts = normalized.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    let singleDot: String = if parts.count == 2 {
        String(parts[0]) + "." + String(parts[1].filter(\.isNumber))
    } else {
        normalized
    }
    let withoutLeadingZeros = singleDot.drop { $0 == "0" }
    if withoutLeadingZeros.isEmpty {
        return "0"
    }
    if withoutLeadingZeros.first == "." {
        return "0" + String(withoutLeadingZeros)
    }
    return String(withoutLeadingZeros)
}
