import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет AppDataResult.kt / AppDataUiState.kt)

/// Одноразовый результат операции управления данными (паритет
/// `AppDataResult`): успехи и обобщённые ошибки для маппинга в
/// сообщение экрана.
enum AppDataResult {
    /// Резервная копия создана.
    case exported

    /// Данные восстановлены из копии.
    case restored

    /// Все данные удалены.
    case deleted

    /// Ошибка записи файла копии.
    case errorExport

    /// Файл копии не прошёл проверку формата.
    case errorInvalidFile

    /// Ошибка вставки данных при восстановлении.
    case errorImport

    /// Ошибка удаления данных.
    case errorDelete
}

/// UI State экрана «Данные приложения» (паритет `AppDataUiState.kt`):
/// взаимоисключающих визуальных состояний нет — ошибки одноразовые
/// события (`result`), а не состояние экрана.
struct AppDataUiState {
    /// Есть записи, пользовательские упражнения или пользовательские
    /// категории (активные и архивные — архивация не отменяет «данных
    /// пользователя»); стандартный набор данными пользователя не считается.
    var hasData = false

    /// Идёт любая операция — все кнопки экрана заблокированы.
    var isBusy = false

    /// Одноразовый результат операции; `nil` — нечего показывать,
    /// экран сбрасывает его после показа через `clearResult()`.
    var result: AppDataResult?
}

// MARK: - Интероп-помощники openStream (без SKIE, design D3)

/// suspend-фабрика потока записи для openStream-лямбды экспорта (паритет
/// `openStream` Android-VM): `OutputStream` по file URL → `RawSink`
/// (`AppleCoreKt.asSink`) → buffered `Sink` (`CoreKt.buffered`). Сбой
/// открытия потока Android-VM гасит в `null` — use-case превращает его в
/// `BackupException(EXPORT)`; ошибки записи поток поднимает при записи,
/// use-case оборачивает их той же ошибкой. Вызывается Kotlin-воркером
/// (Dispatchers.IO) — nonisolated по образцу `ReactiveFlowCollector`.
private final nonisolated class ExportStreamFactory: NSObject, KotlinSuspendFunction0 {
    private let url: URL

    init(url: URL) {
        self.url = url
    }

    func invoke(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        guard let stream = OutputStream(url: url, append: false) else {
            completionHandler(nil, nil)
            return
        }
        stream.open()
        completionHandler(CoreKt.buffered(AppleCoreKt.asSink(stream)), nil)
    }
}

/// suspend-фабрика потока чтения для openStream-лямбды импорта: байты
/// файла в памяти → `InputStream(data:)` → `RawSource`
/// (`AppleCoreKt.asSource`) → buffered `Source` (`CoreKt.buffered(__:)`).
private final nonisolated class ImportStreamFactory: NSObject, KotlinSuspendFunction0 {
    private let data: Data

    init(data: Data) {
        self.data = data
    }

    func invoke(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        let stream = InputStream(data: data)
        stream.open()
        completionHandler(CoreKt.buffered(__: AppleCoreKt.asSource(stream)), nil)
    }
}

/// Фабрика «поток недоступен» (паритет `openStream → null` Android-VM,
/// когда файл не читается): use-case маппит `null` в
/// `BackupException(INVALID_FILE)`.
private final nonisolated class NullStreamFactory: NSObject, KotlinSuspendFunction0 {
    func invoke(completionHandler: @escaping (Any?, (any Error)?) -> Void) {
        completionHandler(nil, nil)
    }
}

// MARK: - Seam сброса счётчиков review

/// Seam сброса счётчиков review-майлстоунов для AppDataViewModel (по
/// образцу `ReviewCountersStoring`): производственная реализация —
/// [DataStoreReviewCountersResetter] (мост к Kotlin
/// `ReviewCountersDataStore`), тесты — гейт-двойник с управляемым
/// завершением (Kotlin-класс не мокается: финальный, DataStore-фикстуры
/// из Swift не собираются — `PreferenceDataStoreFactory` не
/// экспортирована). Контракт Android-паритета (AppDataViewModel.kt,
/// onSuccess-ветка `deleteAllData`): `reset()` — suspend-вызов, его
/// завершение предшествует возврату `DELETED`.
protocol ReviewCountersResetting: AnyObject {
    /// Полный сброс счётчиков; ошибка — сбой хранилища (гасится тихим
    /// логом, результат удаления не меняется).
    func reset() async -> (any Error)?
}

/// Производственный мост [ReviewCountersResetting] над Kotlin
/// `ReviewCountersDataStore.reset()`: completion-бокс suspend-вызова
/// без SKIE.
final class DataStoreReviewCountersResetter: ReviewCountersResetting {
    private let dataStore: ReviewCountersDataStore

    init(dataStore: ReviewCountersDataStore) {
        self.dataStore = dataStore
    }

    func reset() async -> (any Error)? {
        await withCheckedContinuation { continuation in
            dataStore.reset { continuation.resume(returning: $0) }
        }
    }
}

// MARK: - ViewModel

/// ViewModel экрана «Данные приложения» — паритет AppDataViewModel.kt
/// (tasks.md 6.4, design D3): экспорт и восстановление резервной копии
/// через use-case'ы ядра, удаление всех данных прямым вызовом
/// репозитория, сброс счётчиков review в ветке успеха удаления.
///
/// Один `uiState.isBusy` на все операции: любая запущенная блокирует все
/// кнопки, параллельные операции исключены по построению.
///
/// Интероп против Android-VM (бокс kotlin.Result непрозрачен,
/// DatabaseInteropSmokeTests.swift:44-48): исход suspend-вызовов
/// дискриминируется по каналу завершения — NSError (бросок через мост,
/// оригинальное исключение через `kotlinException`) либо неразвёрнутый
/// Result-бокс «Failure(...Exception...)». Настройки бэкапа v2 для
/// `applyBackupSettings` берутся чистым парсингом ядра того же файла
/// (`BackupFileDtoKt.parseBackupJson`), что и use-case, — из
/// Result-бокса значение недоступно.
///
/// `dataStore`/`reviewCountersResetter` — `nil` — тестовый seam без
/// DataStore (паттерн опционального dataStore ExercisesViewModel):
/// фабрика тестовых DataStore из Swift недоступна
/// (`PreferenceDataStoreFactory` не экспортирована), создавать второй
/// инстанс на файле приложения нельзя; производственный сброс счётчиков —
/// [DataStoreReviewCountersResetter] над хранилищем счётчиков корня.
/// Роут конструирует VM из своего composition root'а (environment
/// `AppDependencies` в RootView).
@Observable
final class AppDataViewModel {
    private(set) var uiState = AppDataUiState()

    private let repository: any WorkoutDataRepository

    /// Настройки приложения: настройки вкладок обзора входят в резервную
    /// копию (design D8); `nil` — тестовый seam.
    private let dataStore: AppSettingsDataStore?

    /// Сброс счётчиков review-майлстоунов: вызывается в ветке успеха
    /// полного удаления (design D3); `nil` — тестовый seam.
    private let reviewCountersResetter: (any ReviewCountersResetting)?

    private let exportUseCase: ExportBackupUseCase
    private let importUseCase: ImportBackupUseCase
    private let analyticsProvider: AnalyticsProvider
    private let crashReporter: CrashReporter

    // Источники hasData (MainActor) — паритет combine 4 потоков репозитория.
    private var entries: [EntryListItem] = []
    private var exercises: [Exercise] = []
    private var categories: [SharedKit.Category] = []
    private var archivedCategories: [SharedKit.Category] = []

    private let entriesCollector = ReactiveFlowCollector()
    private let exercisesCollector = ReactiveFlowCollector()
    private let categoriesCollector = ReactiveFlowCollector()
    private let archivedCategoriesCollector = ReactiveFlowCollector()

    /// Контекст тихого лога сброса счётчиков — общий с Kotlin-портом.
    private static let reviewCountersFailureContext =
        ReviewCountersDataStore.companion.REVIEW_COUNTERS_FAILURE_CONTEXT as String

    init(
        repository: any WorkoutDataRepository,
        dataStore: AppSettingsDataStore?,
        reviewCountersResetter: (any ReviewCountersResetting)?,
        exportUseCase: ExportBackupUseCase,
        importUseCase: ImportBackupUseCase,
        analyticsProvider: AnalyticsProvider,
        crashReporter: CrashReporter
    ) {
        self.repository = repository
        self.dataStore = dataStore
        self.reviewCountersResetter = reviewCountersResetter
        self.exportUseCase = exportUseCase
        self.importUseCase = importUseCase
        self.analyticsProvider = analyticsProvider
        self.crashReporter = crashReporter

        // Все свойства инициализированы — можно замыкать self.
        entriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            entries = (value as? NSArray) as? [EntryListItem] ?? []
            refreshHasData()
        }
        repository.entries().collect(collector: entriesCollector) { _ in }

        exercisesCollector.onValue = { [weak self] value in
            guard let self else { return }
            exercises = (value as? NSArray) as? [Exercise] ?? []
            refreshHasData()
        }
        repository.exercises(query: "").collect(collector: exercisesCollector) { _ in }

        categoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            categories = (value as? NSArray) as? [SharedKit.Category] ?? []
            refreshHasData()
        }
        repository.categories().collect(collector: categoriesCollector) { _ in }

        archivedCategoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            archivedCategories = (value as? NSArray) as? [SharedKit.Category] ?? []
            refreshHasData()
        }
        repository.archivedCategories().collect(collector: archivedCategoriesCollector) { _ in }
    }

    deinit {
        entriesCollector.isStopped = true
        exercisesCollector.isStopped = true
        categoriesCollector.isStopped = true
        archivedCategoriesCollector.isStopped = true
    }

    // MARK: Операции (паритет exportBackup/restoreFromBackup/deleteAllData)

    /// Экспорт резервной копии в файл `url`: настройки вкладок читаются
    /// снапшотом из dataStore (design D8), открытие потока записи
    /// передаётся в use-case suspend-фабрикой — файл открывается только
    /// после успешного снимка и сборки JSON, при сбое существующий
    /// документ не обнуляется. Действие логируется независимо от исхода;
    /// сбой — в crash-репортер и `AppError` (design D8, D10).
    func exportBackup(to url: URL) {
        analyticsProvider.log(event: .UserAction(action: .CREATE_BACKUP, value: nil))
        runOperation { [self] in
            await exportOperation(url: url)
        }
    }

    /// Экспорт в temp-файл перед открытием пикера «сохранить копию».
    /// Экспортный UIDocumentPickerViewController работает в режиме
    /// `asCopy: true` — система сама копирует ГОТОВЫЙ файл в назначение,
    /// прав записи в возвращённый URL приложение не получает, поэтому
    /// полный JSON пишется в temp до показа пикера. Успех не ставит
    /// пользовательский канал `result` — алерт «создана» экран показывает
    /// после выбора назначения (паритет Android: toast после write);
    /// сбой идёт обычным каналом (`result = .errorExport`), пикер не
    /// открывается.
    func exportBackupToTemp(
        _ url: URL,
        onSuccess: @escaping () -> Void
    ) {
        analyticsProvider.log(event: .UserAction(action: .CREATE_BACKUP, value: nil))
        Task { @MainActor [weak self] in
            guard let self else { return }
            uiState.isBusy = true
            let outcome = await exportOperation(url: url)
            uiState.isBusy = false
            if outcome == .exported {
                onSuccess()
            } else {
                uiState.result = outcome
            }
        }
    }

    /// Восстановление данных из копии `url` слиянием: настройки из файла
    /// применяются к dataStore только после успешного восстановления
    /// (`applyBackupSettings`, design D8); сбой записи настроек не
    /// проваливает операцию — данные уже в БД. Действие логируется
    /// независимо от исхода; сбой — в crash-репортер и `AppError`.
    func restoreFromBackup(from url: URL) {
        analyticsProvider.log(event: .UserAction(action: .RESTORE_BACKUP, value: nil))
        runOperation { [self] in
            await restoreOperation(url: url)
        }
    }

    /// Удаление всех данных с восстановлением стандартного набора. В
    /// ветке успеха дополнительно сбрасываются счётчики review-майлстоунов
    /// — завершение сброса ожидается до публикации результата (паритет
    /// suspend-вызова `reset()` в onSuccess-ветке Android-VM); сбой сброса
    /// успех удаления не «перечёркивает» — тихий лог через crash-репортер,
    /// результат остаётся `deleted`.
    func deleteAllData() {
        analyticsProvider.log(event: .UserAction(action: .DELETE_ALL_DATA, value: nil))
        runOperation { [self] in
            await deleteOperation()
        }
    }

    /// Сброс одноразового результата после показа сообщения.
    func clearResult() {
        uiState.result = nil
    }

    /// Публикует успешный исход экспорта в канал `result` — вызывается
    /// экраном из `onDismiss` пикера «сохранить копию»: выбор назначения
    /// состоялся, файл скопирован системой (паритет Android toast после
    /// write; сам write в temp завершается до показа пикера).
    func completeExportSuccess() {
        uiState.result = .exported
    }

    // MARK: Приватно: каркас операций

    /// Единый каркас операции (паритет `launchOperation`): busy на время
    /// выполнения, результат — атомарно по завершении; порядок записи
    /// исключает состояние «результат есть, а busy ещё не сброшен».
    private func runOperation(operation: @escaping () async -> AppDataResult) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            uiState.isBusy = true
            let outcome = await operation()
            uiState.isBusy = false
            uiState.result = outcome
        }
    }

    private func exportOperation(url: URL) async -> AppDataResult {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let settings = await backupSettingsSnapshot() else {
            // Сбой чтения настроек (повреждённые preferences) — паритет
            // guard launchOperation: ERROR_EXPORT, use-case не вызывается
            return .errorExport
        }
        let (outcome, error) = await invokeUseCase { completion in
            exportUseCase.invoke(
                settings: settings,
                openStream: ExportStreamFactory(url: url),
                completionHandler: completion
            )
        }
        if Self.isFailure(error: error, outcome: outcome) {
            // Любой сбой экспорта мапится в ошибку экспорта: BackupException
            // use-case'а типизирован EXPORT, прочие — fallback (паритет
            // toAppDataResult)
            onOperationFailure(
                throwable: Self.asThrowable(error: error, outcome: outcome),
                operation: .CREATE_BACKUP,
                message: "Экспорт резервной копии"
            )
            return .errorExport
        }
        return .exported
    }

    private func restoreOperation(url: URL) async -> AppDataResult {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        // Файл читается в память: байты уходят в use-case источником,
        // настройки бэкапа v2 снимаются с тех же байт чистым парсингом ядра
        let raw = try? String(contentsOf: url, encoding: .utf8)
        let (outcome, error) = await invokeUseCase { completion in
            if let raw {
                importUseCase.invoke(
                    openStream: ImportStreamFactory(data: Data(raw.utf8)),
                    completionHandler: completion
                )
            } else {
                // Файл недоступен — паритет openStream → null: use-case
                // маппит его в BackupException(INVALID_FILE)
                importUseCase.invoke(
                    openStream: NullStreamFactory(),
                    completionHandler: completion
                )
            }
        }
        if Self.isFailure(error: error, outcome: outcome) {
            let throwable = Self.asThrowable(error: error, outcome: outcome)
            onOperationFailure(throwable: throwable, operation: .RESTORE_BACKUP, message: "Восстановление резервной копии")
            // BackupException (включая INVALID_FILE от недоступного потока)
            // — ошибка формата файла, прочие сбои БД «как есть» — ошибка
            // импорта (паритет toAppDataResult)
            return Self.isBackupException(error: error, outcome: outcome) ? .errorInvalidFile : .errorImport
        }
        // Настройки применяются только после успешного восстановления
        // (design D8): напрямую из результата недоступны (бокс Result
        // непрозрачен) — снимок с тех же байт чистым парсером ядра;
        // `nil` (бэкап v1) — DataStore не трогается
        let settings: BackupSettings? = if let unwrapped = outcome as? BackupSettings {
            unwrapped
        } else if let raw {
            BackupFileDtoKt.parseBackupJson(raw: raw).settings
        } else {
            // Файл не прочитан — success невозможен (use-case отверг бы
            // null-поток); ветка для полноты типов
            nil
        }
        applyBackupSettings(settings)
        return .restored
    }

    private func deleteOperation() async -> AppDataResult {
        let (outcome, error) = await invokeUseCase { completion in
            repository.deleteAllData(completionHandler: completion)
        }
        if Self.isFailure(error: error, outcome: outcome) {
            onOperationFailure(
                throwable: Self.asThrowable(error: error, outcome: outcome),
                operation: .DELETE_ALL_DATA,
                message: "Удаление всех данных"
            )
            return .errorDelete
        }
        await resetReviewCounters()
        return .deleted
    }

    // MARK: Приватно: ветки успеха и сбоев

    /// Снапшот настроек вкладок обзора для экспорта (паритет
    /// `dataStore.overviewTabVisibility.first()`): сбой чтения — `nil`
    /// (операция завершится ошибкой экспорта); nil-seam — дефолт
    /// (`BackupSettings.defaults()`), как у пустого хранилища.
    private func backupSettingsSnapshot() async -> BackupSettings? {
        guard let dataStore else {
            return BackupSettings.companion.defaults()
        }
        guard let visibilityValue = await firstFlowValue(of: dataStore.overviewTabVisibility),
              let lastTabValue = await firstFlowValue(of: dataStore.lastOverviewTab)
        else {
            return nil
        }
        // Kotlin Map<OverviewTab, Boolean> бриджится как NSDictionary со
        // значениями KotlinBoolean (прецедент EntrySettingsViewModel)
        let visibility = (visibilityValue as? NSDictionary) as? [OverviewTab: KotlinBoolean]
            ?? Dictionary(
                uniqueKeysWithValues: OverviewTab.entries.map { ($0, KotlinBoolean(value: true)) }
            )
        let lastTab = (lastTabValue as? OverviewTab) ?? .stats
        return BackupSettings(tabVisibility: visibility, lastOverviewTab: lastTab)
    }

    /// Применяет настройки бэкапа к dataStore (паритет `try applyBackupSettings`
    /// в ветке успеха): сбой записи настроек гасится тихим логом —
    /// успешное восстановление не превращается в «импорт не удался».
    private func applyBackupSettings(_ settings: BackupSettings?) {
        guard let dataStore else { return }
        dataStore.applyBackupSettings(settings: settings) { [weak self] error in
            guard let error else { return }
            Task { @MainActor in
                self?.logOperationFailure(
                    throwable: KotlinThrowable(message: error.localizedDescription),
                    message: "Восстановление резервной копии: сбой применения настроек"
                )
            }
        }
    }

    /// Сброс счётчиков review-майлстоунов после успешного удаления
    /// (design D3): паритет Android-VM — suspend-вызов `reset()` в
    /// onSuccess-ветке, его завершение ожидается до возврата `DELETED`,
    /// поэтому результат `.deleted` публикуется только после фактического
    /// сброса (fire-and-forget публиковал «удалено» при ещё не сброшенных
    /// счётчиках — гонка с чтением счётчиков). Сбой хранилища гасится
    /// тихим логом — успех удаления не должен зависеть от служебных
    /// счётчиков.
    private func resetReviewCounters() async {
        guard let reviewCountersResetter else { return }
        let error = await reviewCountersResetter.reset()
        guard let error else { return }
        logOperationFailure(
            throwable: KotlinThrowable(
                message: "\(Self.reviewCountersFailureContext): \(error.localizedDescription)"
            ),
            message: Self.reviewCountersFailureContext
        )
    }

    /// Общий failure-путь операции: crash-репортер + `AppError` + лог
    /// (паритет onFailure-веток Android-VM).
    private func onOperationFailure(
        throwable: KotlinThrowable,
        operation: AppErrorOperation,
        message: String
    ) {
        logOperationFailure(throwable: throwable, message: message)
        analyticsProvider.log(event: .AppError(operation: operation, throwable: throwable))
    }

    private func logOperationFailure(throwable: KotlinThrowable, message: String) {
        crashReporter.logException(throwable: throwable, message: message)
        // KotlinThrowable не NSError — message из ядра (паритет Log.e)
        NSLog("\(message): \(throwable.message ?? "nil")")
    }

    private func refreshHasData() {
        uiState.hasData = !entries.isEmpty
            || exercises.contains { $0.isCustom }
            || categories.contains { $0.isCustom }
            || archivedCategories.contains { $0.isCustom }
    }

    // MARK: Приватно: дискриминация исходов ядра (интероп без SKIE)

    /// Мост suspend-вызова use-case'а/репозитория в async: пара
    /// «значение | ошибка» без SKIE (прецедент AppDependencies.countersError).
    private func invokeUseCase(
        _ call: (@escaping (Any?, (any Error)?) -> Void) -> Void
    ) async -> (Any?, (any Error)?) {
        await withCheckedContinuation { continuation in
            call { outcome, error in
                continuation.resume(returning: (outcome, error))
            }
        }
    }

    /// Исход suspend-вызова, возвращающего Kotlin Result: failure приходит
    /// либо NSError'ом (бросок через мост), либо неразвёрнутым Result-боксом
    /// «Failure(...Exception...)» (возвращённый Result.failure). Успех —
    /// нераспаковываемый бокс «Success(...)»: значение из бокса из Swift
    /// недоступно, поэтому настройки снимаются парсингом сырого файла.
    private static func isFailure(error: (any Error)?, outcome: Any?) -> Bool {
        if error != nil {
            return true
        }
        guard let outcome else { return false }
        return String(describing: outcome).hasPrefix("Failure(")
    }

    /// KotlinThrowable для телеметрии: оригинал из NSError-канала либо
    /// синтезированный из описания канала завершения (прецедент
    /// ExercisesViewModel.asThrowable).
    private static func asThrowable(error: (any Error)?, outcome: Any?) -> KotlinThrowable {
        if let nsError = error as NSError?,
           let exception = nsError.kotlinException as? KotlinThrowable
        {
            return exception
        }
        let description = error.map(String.init(describing:)) ?? String(describing: outcome)
        return KotlinThrowable(message: description)
    }

    /// Признак BackupException в каналах завершения: типизированная
    /// проверка по `kotlinException` (NSError-канал) либо имя класса в
    /// описании Result-бокса.
    private static func isBackupException(error: (any Error)?, outcome: Any?) -> Bool {
        if let nsError = error as NSError?, nsError.kotlinException is BackupException {
            return true
        }
        return String(describing: outcome).contains("BackupException")
    }
}
