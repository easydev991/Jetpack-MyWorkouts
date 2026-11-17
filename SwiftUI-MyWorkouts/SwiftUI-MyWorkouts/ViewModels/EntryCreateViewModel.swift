import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет EntryCreateUiState.kt)

/// UI State экрана создания записи о выполнении. Поля ввода мутабельны;
/// `canSave`/`hasUnsavedChanges` вычисляемые (паритет formValid/canSave/
/// hasUnsavedChanges). `date`/`openMomentMillis` без дефолтов — задаёт
/// `EntryCreateViewModel.initialState` моментом открытия экрана.
struct EntryCreateUiState {
    var exercises: [Exercise] = []
    var selectedExercise: Exercise?
    /// Текст поля «Подходы» (только цифры, префилл «1»).
    var setsText = "1"
    /// Текст поля «Повторы» (только для REPS-упражнений).
    var repsText = ""
    /// Длительность в секундах (только для TIME-упражнений).
    var durationSec: Int32?
    /// Текст поля «Доп. вес» (дефолт «0» — без доп. веса, десятичный ввод).
    var weightText = "0"
    /// Поле веса изменено пользователем — предзаполнение его не тронет.
    var weightTouched = false
    /// Дата выполнения.
    var date: LocalDate
    /// Час/минута времени выполнения; на дне открытия позднее время клэмпится.
    var hour: Int32 = 0
    var minute: Int32 = 0
    /// Момент открытия экрана (epoch millis) — граница доступных даты/времени.
    var openMomentMillis: Int64
    var comment = ""
    /// Признак провала последнего сохранения.
    var isSaveError = false
    /// Экран открыт с `entryId != noEntryId` — режим редактирования.
    var isEditMode = false
    /// Есть отличия формы от загруженной записи (edit-режим).
    var hasChanges = false
    var isEntryMissing = false
    // Видимость опциональных полей (entry-settings-screen).
    var isSetsFieldVisible = true
    var isWeightFieldVisible = true
    var isDateFieldVisible = true
    var isTimeFieldVisible = true
    var isCommentFieldVisible = true

    /// Валидная форма: упражнение выбрано, подходы ≥ 1, типозависимое поле
    /// заполнено (паритет formValid).
    private var formValid: Bool {
        guard let exercise = selectedExercise, (Int32(setsText) ?? 0) >= 1 else { return false }
        if exercise.measuredBy === ExerciseMeasuredBy.reps {
            return Int32(repsText) != nil
        }
        return durationSec != nil
    }

    /// Режим создания — валидная форма; режим редактирования — форма и
    /// отличия от записи (паритет canSave).
    var canSave: Bool {
        formValid && (!isEditMode || hasChanges)
    }

    /// «Есть что терять» при закрытии без сохранения: вес сравнивается
    /// численно, дата/время не учитываются (паритет hasUnsavedChanges).
    var hasUnsavedChanges: Bool {
        isEditMode ? canSave : createModeChanges
    }

    private var createModeChanges: Bool {
        selectedExercise != nil ||
            Int32(setsText) != 1 ||
            !repsText.isEmpty ||
            durationSec != nil ||
            (Double(weightText) ?? 0) != 0 ||
            !comment.isEmpty
    }
}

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
/// Edit-режим (entry-edit-mode, паритет Android-VM): оригинал и его
/// упражнение приходят реактивно — `observeEntry` (полная запись:
/// `createdAt`/`exerciseId` для updateEntry и diff-а `hasChanges`) и
/// `entryById` (предзаполнение полей формы первой эмиссией, паттерн
/// EntryDetailViewModel); suspend `getEntry`/`getExercise` из Swift
/// недоступны — бокс `kotlin.Result` в ObjC-мосте opaque (описание
/// «Success(...)/Failure(...)», значение нераспаковываемо). `hasChanges`
/// считается diff-ом черновика с оригиналом, сохранение —
/// `repository.updateEntry` с `id`/`createdAt` оригинала (`modifiedAt`
/// ставит репозиторий), review-планирование не вызывается.
///
/// Исход addEntry проверяется реактивно — в списке появляется запись с id
/// больше максимума до записи; исход updateEntry — по описанию бокса
/// канала завершения (NSError с kotlinException либо «Failure(...)»,
/// паритет дискриминации AppDataViewModel).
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

    /// Id маршрута: [noEntryId] — создание, иначе — редактирование.
    private let entryId: Int64

    /// Реактивный предзаполнитель полей формы edit-режима (первая эмиссия
    /// `entryById`); в create-режиме не подписывается.
    private let entryCollector = ReactiveFlowCollector()

    /// Коллектор полной записи edit-режима (`observeEntry`) — источник
    /// `createdAt`/`exerciseId` оригинала; в create-режиме не подписывается.
    private let originalEntryCollector = ReactiveFlowCollector()

    /// Коллектор архива упражнений — резерв для архивного исходного
    /// упражнения записи edit-режима; в create-режиме не подписывается.
    private let archivedExercisesCollector = ReactiveFlowCollector()

    /// Снимок записи edit-режима (из реактивного `observeEntry`): `id`/
    /// `createdAt`/`exerciseId` — для updateEntry и diff-а `hasChanges`.
    /// `nil` — режим создания или запись не найдена (паритет originalEntry
    /// Android-VM).
    private var originalEntry: ExerciseEntry?

    /// Снимок упражнения записи edit-режима (exercises-archive §8.9):
    /// резолвится по `originalEntry.exerciseId` без фильтра архива —
    /// архивное исходное остаётся в опциях списка до сохранения.
    private var originalExercise: Exercise?

    /// Архивные упражнения (реактивный список): поиск архивного исходного
    /// упражнения записи edit-режима по `exerciseId`.
    private var archivedExercises: [Exercise] = []

    /// Имя упражнения записи edit-режима (из эмиссии `entryById`):
    /// fallback-резолв выбранного упражнения по каталогу, пока снимок
    /// `observeEntry` не пришёл.
    private var resolvedExerciseName: String?

    /// Поля формы уже предзаполнены первой эмиссией `entryById` —
    /// повторные эмиссии предзаполнение не трогают.
    private var hasPrefilledFields = false

    /// Реактивные входы (паритет combine): каталог и видимость полей.
    private var catalog: [Exercise] = []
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
        openMomentMillis = openMoment
        uiState = Self.initialState(
            nowMillis: openMoment,
            isEditMode: entryId != Self.noEntryId
        )

        let catalogCollector = ReactiveFlowCollector()
        var collectors = [catalogCollector]
        var visibilityCollector: ReactiveFlowCollector?
        if let dataStore {
            let collector = ReactiveFlowCollector()
            visibilityCollector = collector
            collectors.append(collector)
        }
        if entryId != Self.noEntryId {
            collectors.append(contentsOf: [entryCollector, originalEntryCollector, archivedExercisesCollector])
        }
        reactiveCollectors = collectors

        // Все свойства инициализированы — можно замыкать self.
        catalogCollector.onValue = { [weak self] value in
            guard let self else { return }
            catalog = (value as? NSArray) as? [Exercise] ?? []
            rederive()
        }
        repository.exercises(query: "").collect(collector: catalogCollector) { _ in }
        if let dataStore, let visibilityCollector {
            visibilityCollector.onValue = { [weak self] value in
                guard let self else { return }
                visibility = Self.visibilityMap(value)
                rederive()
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
            archivedExercisesCollector.onValue = { [weak self] value in
                guard let self else { return }
                archivedExercises = (value as? NSArray) as? [Exercise] ?? []
                rederive()
            }
            repository.archivedExercises().collect(collector: archivedExercisesCollector) { _ in }
        }
    }

    deinit {
        for collector in reactiveCollectors {
            collector.isStopped = true
        }
    }

    // MARK: - Ввод (паритет handler'ов EntryCreateViewModel.kt)

    /// Выбирает упражнение; типозависимое поле стирается только при смене
    /// типа измерения, в пределах одного типа значение сохраняется.
    func onExerciseChange(exercise: Exercise) {
        uiState.selectedExercise = exercise
        if exercise.measuredBy !== ExerciseMeasuredBy.reps {
            uiState.repsText = ""
        }
        if exercise.measuredBy !== ExerciseMeasuredBy.time {
            uiState.durationSec = nil
        }
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Ввод подходов: нецифровые символы и ведущие нули отбрасываются.
    func onSetsChange(text: String) {
        uiState.setsText = sanitizeNumber(text)
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Ввод повторов: нецифровые символы и ведущие нули отбрасываются.
    func onRepsChange(text: String) {
        uiState.repsText = sanitizeNumber(text)
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Ввод доп. веса: десятичный санитайзинг; поле помечается изменённым.
    func onWeightChange(text: String) {
        uiState.weightText = sanitizeWeight(text)
        uiState.weightTouched = true
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Выбор длительности (`nil` — сброс).
    func onDurationChange(durationSec: Int32?) {
        uiState.durationSec = durationSec
        uiState.isSaveError = false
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
        uiState.date = localDate
        uiState.hour = clamped.hour
        uiState.minute = clamped.minute
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Смена времени выполнения; на дне открытия время клэмпится на момент
    /// открытия, для дат в прошлом время любое.
    func onTimeChange(hour: Int32, minute: Int32) {
        let clamped = clampToOpenMoment(date: uiState.date, hour: hour, minute: minute)
        uiState.hour = clamped.hour
        uiState.minute = clamped.minute
        uiState.isSaveError = false
        refreshHasChanges()
    }

    /// Ввод комментария (опциональное поле).
    func onCommentChange(text: String) {
        uiState.comment = text
        uiState.isSaveError = false
        refreshHasChanges()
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
            repository.updateEntry(entry: draft) { [weak self] outcome, error in
                Task { @MainActor in
                    guard let self else { return }
                    if error == nil, !Self.isFailureBox(outcome) {
                        onSaved()
                    } else {
                        self.uiState.isSaveError = true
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
                uiState.isSaveError = true
                return
            }
            let maxId = before.map(\.id).max() ?? 0
            repository.addEntry(entry: draft) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.uiState.isSaveError = true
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
                        self.uiState.isSaveError = true
                    }
                }
            }
        }
    }

    // MARK: - Приватно

    /// Производный оверлей (паритет derivedState): опции выпадающего списка
    /// (активный каталог плюс архивное исходное упражнение edit-режима),
    /// подстановка выбранного упражнения оригинала и видимость опциональных
    /// полей из DataStore. Поля ввода не трогаются.
    private func rederive() {
        var options = catalog
        if let original = originalExercise,
           !catalog.contains(where: { $0.id == original.id })
        {
            options.append(original)
        }
        uiState.exercises = options
        tryResolveSelectedExercise()
        uiState.isSetsFieldVisible = visibility[EntryField.sets] ?? true
        uiState.isWeightFieldVisible = visibility[EntryField.weight] ?? true
        uiState.isDateFieldVisible = visibility[EntryField.date] ?? true
        uiState.isTimeFieldVisible = visibility[EntryField.time] ?? true
        uiState.isCommentFieldVisible = visibility[EntryField.comment] ?? true
    }

    /// Подставляет выбранное упражнение edit-режима, пока выбор не сделан
    /// вручную (паритет derivedState Android-VM, оба порядка эмита снимка
    /// и каталога): по `exerciseId` из снимка `observeEntry` — без фильтра
    /// архива (exercises-archive §8.5: активный каталог, затем архив);
    /// пока снимок не пришёл — fallback по имени из эмиссии `entryById`.
    /// Архивный исходный запоминается в [originalExercise] и тут же
    /// добирается в опции списка через [rederive] (§8.9).
    private func tryResolveSelectedExercise() {
        guard uiState.selectedExercise == nil else { return }
        let match: Exercise? = if let originalEntry {
            catalog.first(where: { $0.id == originalEntry.exerciseId })
                ?? archivedExercises.first(where: { $0.id == originalEntry.exerciseId })
        } else if let name = resolvedExerciseName {
            catalog.first(where: { $0.name == name })
                ?? archivedExercises.first(where: { $0.name == name })
        } else {
            nil
        }
        guard let match else { return }
        uiState.selectedExercise = match
        if !catalog.contains(where: { $0.id == match.id }) {
            originalExercise = match
            rederive()
        }
    }

    /// Свежий снимок реактивного списка записей (первая эмиссия нового collect).
    private func firstEntries() async -> [EntryListItem]? {
        let value = await firstFlowValue(of: repository.entries())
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
            uiState.isEntryMissing = true
            return
        }
        originalEntry = entry
        rederive()
        refreshHasChanges()
    }

    /// Предзаполнение полей формы первой эмиссией `entryById` (паттерн
    /// EntryDetailViewModel): значения записи — как есть, клэмп на момент
    /// открытия не применяется (паритет prefillState Android-VM). Пустая
    /// эмиссия до предзаполнения — записи нет ([isEntryMissing]).
    private func prefillFields(from item: EntryListItem?) {
        guard !hasPrefilledFields else { return }
        guard let item else {
            uiState.isEntryMissing = true
            return
        }
        hasPrefilledFields = true
        resolvedExerciseName = item.exerciseName
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: Double(item.date) / 1000)
        )
        uiState.setsText = String(item.sets)
        uiState.repsText = item.reps.map { "\($0.intValue)" } ?? ""
        uiState.durationSec = item.durationSec.map { Int32($0.intValue) }
        uiState.weightText = item.weightKg.map { "\($0.doubleValue)" } ?? "0"
        uiState.date = LocalDate(
            year: Int32(components.year ?? 1970),
            month: Int32(components.month ?? 1),
            day: Int32(components.day ?? 1)
        )
        uiState.hour = Int32(components.hour ?? 0)
        uiState.minute = Int32(components.minute ?? 0)
        uiState.comment = item.comment ?? ""
        tryResolveSelectedExercise()
        refreshHasChanges()
    }

    /// Пересчёт `hasChanges` diff-ом черновика с оригиналом (паритет
    /// derivedState Android-VM): равенство по значимым полям записи —
    /// `id`/`createdAt`/`modifiedAt` черновика взяты из оригинала. В
    /// create-режиме оригинала нет — `hasChanges` остаётся `false`.
    private func refreshHasChanges() {
        guard let original = originalEntry else { return }
        guard let draft = draftOf(uiState, originalEntry: original) else {
            uiState.hasChanges = false
            return
        }
        uiState.hasChanges = !Self.entryMatchesOriginal(draft, original)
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

    /// Признак failure в Result-боксе канала завершения: бокс приходит
    /// неразвёрнутым с описанием «Success(...)/Failure(...)», NSError-канал —
    /// бросок через мост с kotlinException (паритет isFailure
    /// AppDataViewModel).
    private static func isFailureBox(_ outcome: Any?) -> Bool {
        guard let outcome else { return false }
        return String(describing: outcome).hasPrefix("Failure(")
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
