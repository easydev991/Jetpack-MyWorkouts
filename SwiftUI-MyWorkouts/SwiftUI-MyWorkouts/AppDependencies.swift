import Foundation
import Observation
import SharedKit

/// Композиционный корень SwiftUI-приложения (ios-convert tasks.md 2.3,
/// design D2): сборка зависимостей над ядром SharedKit по образцу Android
/// `MyWorkoutsApplication` — один инстанс БД/DataStore/репозитория на
/// процесс приложения, `lazy` сохраняет время холодного старта.
///
/// Нейминг-таблица KMP → Swift (design D8):
///
/// | Kotlin (`:shared`) | Swift (SharedKit) |
/// |---|---|
/// | `MyWorkoutsApplication` | `AppDependencies` |
/// | `IosPlatformContext` (object) | `IosPlatformContext.shared` |
/// | `standardExercises()` (iosMain) | `StandardExercisesKt.standardExercises()` |
/// | `CoroutineScope(SupervisorJob() + Dispatchers.IO)` | `CoroutineScopeKt.CoroutineScope(context: SupervisorKt.SupervisorJob(parent:
/// nil).plus(context: Dispatchers.shared.IO))` |
/// | `WorkoutDatabaseFactory.create(context, list)` | `WorkoutDatabaseFactory.shared.create(context:standardExercises:)` |
/// | `AppSettingsDataStore.create(context, scope)` | `AppSettingsDataStore.companion.create(context:scope:)` |
/// | `ReviewCountersDataStore.create(context, scope)` | `ReviewCountersDataStore.companion.create(context:scope:)` |
/// | `RoomWorkoutDataRepository(db, list)` | `RoomWorkoutDataRepository(database:standardExercises:)` |
/// | `ExportBackupUseCase(repo, crash)` | `ExportBackupUseCase(repository:crashReporter:)` |
/// | `ImportBackupUseCase(repo, crash)` | `ImportBackupUseCase(repository:crashReporter:)` |
/// | `ReviewMilestoneDecider()` | `ReviewMilestoneDecider()` |
/// | `decide(counters, hasSessionAutoRequestRun)` | `decide(counters:hasSessionAutoRequestRun:)` |
/// | `ReviewMilestoneDecision.Plan(n)` / `.None` | `ReviewMilestoneDecisionPlan(milestone:)` / `ReviewMilestoneDecisionNone.shared` |
/// | `counters.first()` (Flow) | `FlowCollectors.firstFlowValue(of:)` (коллектор первого значения, sentinel-остановка, без SKIE) |
/// | `suspend launch(): ReviewFlowOutcome` | `launch(completionHandler:)` (completion-бокс, без SKIE) |
/// | `ReviewFlowOutcome.Shown` / `.Error(e)` | `ReviewFlowOutcomeShown.shared` / `ReviewFlowOutcomeError(errorType:)` |
/// | `REVIEW_COUNTERS_FAILURE_CONTEXT` | `ReviewCountersDataStore.companion.REVIEW_COUNTERS_FAILURE_CONTEXT` |
/// | `Throwable` → Crashlytics | `KotlinThrowable.asError()` (KotlinThrowable — не Swift Error) |
///
/// Инъекция во view-слой — environment-DI: инстанс ставится в окружение
/// окна (`.environment(dependencies)` в `SwiftUI_MyWorkoutsApp`) и
/// читается экранами через `@Environment(AppDependencies.self)`.
/// `@Observable` нужен контракту `.environment(_:)`; состав корня после
/// сборки не мутирует, поэтому lazy-зависимости помечены
/// `@ObservationIgnored` (макрос `@Observable` не работает с `lazy`).
/// Единственная инициализация — composition root `SwiftUI_MyWorkoutsApp`;
/// `RootView` принимает корень init-параметром (для одноразовой сборки
/// `@State` — environment в init view недоступен), превью создают
/// собственные локальные инстансы.
@Observable
final class AppDependencies {
    /// Application-lifetime scope для DataStore (design D5): паритет
    /// `CoroutineScope(SupervisorJob() + Dispatchers.IO)` Android-корня —
    /// SupervisorJob (сбой одной записи не роняет соседние) + IO-диспетчер.
    /// Живёт столько же, сколько процесс, — DataStore не остаётся без scope.
    private let dataStoreScope = CoroutineScopeKt.CoroutineScope(
        context: SupervisorKt.SupervisorJob(parent: nil)
            .plus(context: Dispatchers.shared.IO)
    )

    /// Настройки оформления: файл `appearance_prefs` (`*.preferences_pb`
    /// в NSDocumentDirectory). `lazy` — process-singleton: повторный
    /// `create` на тот же файл бросил бы `IllegalStateException` из DataStore.
    @ObservationIgnored lazy var dataStore: AppSettingsDataStore =
        .companion.create(context: IosPlatformContext.shared, scope: dataStoreScope)

    /// Хранилище счётчиков review-майлстоунов (design D3): отдельный файл
    /// `review_counters`, тот же scope, что у [dataStore]. Process-singleton
    /// по образцу [dataStore]/[repository].
    @ObservationIgnored lazy var reviewCountersDataStore: ReviewCountersDataStore =
        .companion.create(context: IosPlatformContext.shared, scope: dataStoreScope)

    /// Репозиторий над файловой БД `workout_database` (NSDocumentDirectory);
    /// prepopulate стандартного набора — при первом открытии БД.
    @ObservationIgnored lazy var repository: RoomWorkoutDataRepository = {
        let standardList = StandardExercisesKt.standardExercises()
        let database = WorkoutDatabaseFactory.shared.create(
            context: IosPlatformContext.shared,
            standardExercises: standardList
        )
        return RoomWorkoutDataRepository(database: database, standardExercises: standardList)
    }()

    // Порт телеметрии сбоев: noop в debug, Firebase Crashlytics в release
    // (паритет выбора по BuildConfig.DEBUG в MainActivity.kt, tasks.md 3.3).
    #if DEBUG
    let crashReporter: CrashReporter = NoopCrashReporter()
    #else
    let crashReporter: CrashReporter = FirebaseCrashReporter()
    #endif

    // Провайдер аналитики: noop в debug, Firebase в release (выбор там же).
    #if DEBUG
    let analyticsProvider: AnalyticsProvider = NoopAnalyticsProvider()
    #else
    let analyticsProvider: AnalyticsProvider = FirebaseAnalyticsProvider()
    #endif

    /// Флаг отложенного запроса оценки (паттерн ReviewService Днейсов):
    /// [reviewFlowLauncher] ставит флаг, показ выполняет view-модификатор
    /// `.reviewRequestHandling()` на корне. Наблюдаемый (`@Observable`) —
    /// `.task(id:)` модификатора следит за сменой флага. Не `lazy` —
    /// нужен модификатору сразу.
    let reviewRequestService = ReviewRequestService()

    /// Лаунчер нативной формы оценки (tasks.md 3.3): ставит флаг в
    /// [reviewRequestService]; исход запуска — всегда Shown.
    @ObservationIgnored lazy var reviewFlowLauncher: ReviewFlowLauncher =
        StoreReviewFlowLauncher(service: reviewRequestService)

    /// Флаг сессии «авто-запрос выполнялся» (паритет ReviewSessionHolder.kt):
    /// process-singleton, не персистится.
    let reviewSessionHolder = ReviewSessionHolder()

    /// Декидер review-майлстоунов (stateless, сборка зависимостей — tasks.md 2.3).
    @ObservationIgnored lazy var reviewMilestoneDecider = ReviewMilestoneDecider()

    /// Use-case экспорта бэкапа (сборка зависимостей, tasks.md 2.3) —
    /// над [repository] и портом сбоев.
    @ObservationIgnored lazy var exportBackupUseCase = ExportBackupUseCase(repository: repository, crashReporter: crashReporter)

    /// Use-case импорта бэкапа (сборка зависимостей, tasks.md 2.3).
    @ObservationIgnored lazy var importBackupUseCase = ImportBackupUseCase(repository: repository, crashReporter: crashReporter)

    // MARK: Review-триггер (перенос из показа главного экрана в сохранение записи)

    /// Оркестратор запроса оценки приложения: единственная точка запуска
    /// review-флоу — ветка успеха создания записи (вызывается из
    /// EntryCreateViewModel.save через seam planReviewMilestone). Показ
    /// главного экрана триггером не является. Производственные
    /// зависимости — process-singleton'ы выше; тесты собирают
    /// [ReviewAutoRequestCoordinator] над фейками напрямую.
    @ObservationIgnored lazy var reviewAutoRequestCoordinator = ReviewAutoRequestCoordinator(
        countersStore: DataStoreReviewCountersStore(dataStore: reviewCountersDataStore),
        decider: reviewMilestoneDecider,
        sessionHolder: reviewSessionHolder,
        launcher: reviewFlowLauncher,
        analytics: analyticsProvider,
        crashReporter: crashReporter
    )

    /// Доступен composition root'у (`SwiftUI_MyWorkoutsApp`) и превью —
    /// глобальной точки сборки у корня нет.
    init() {}

    /// Прогрев при старте (tasks.md 2.3): Room `build()` файл БД не открывает —
    /// snapshot-запрос открывает БД (prepopulate отрабатывает на первом
    /// открытии).
    ///
    /// DataStore создаёт файл только при первой ЗАПИСИ с ИЗМЕНЕНИЕМ
    /// состояния: read при отсутствии файла эмитит пустые preferences, не
    /// создавая файл; edit с равным состоянием (reset поверх пустого)
    /// запись пропускает (проверено на симуляторе, ios-convert 2.3).
    /// Поэтому при отсутствии файла выполняется нейтральная запись:
    /// файла нет ⇒ хранилище пусто ⇒ запись дефолта эквивалентна состоянию
    /// «ключа нет» (`dontShowArchiveDialog` = false; для review_counters —
    /// increment+reset, см. ниже) — файлы `*.preferences_pb` появляются
    /// детерминированно, пользовательские данные не затрагиваются.
    func warmUp() {
        repository.getAllExercises { _, error in
            if let error {
                NSLog("warmUp: getAllExercises упал: \(error)")
            }
        }
        // Имена файлов — паритет iosMain `DataStorePath.ios.kt`
        // (preferencesDataStorePath: `<Documents>/<name>.preferences_pb`).
        if !documentsFileExists("appearance_prefs.preferences_pb") {
            dataStore.setDontShowArchiveDialog(value: false) { error in
                NSLog("warmUp: создание appearance_prefs.preferences_pb, ошибка: \(String(describing: error))")
            }
        }
        if !documentsFileExists("review_counters.preferences_pb") {
            // reset() поверх пустого хранилища не пишет на диск: DataStore 1.3
            // пропускает запись при равном состоянии (проверено на симуляторе).
            // Файл материализуют двумя правками с реальным изменением:
            // increment (0→1 — первая запись создаёт файл), затем reset
            // (1→∅ — запись с корректным пустым содержимым). Промежуточное
            // count=1 читается только review-флоу после создания первой
            // записи — на старте читателей нет; паритет Android, где файл
            // появляется при первом increment (первая сохранённая запись).
            reviewCountersDataStore.incrementCreatedEntriesCount { error in
                if let error {
                    NSLog("warmUp: increment для review_counters, ошибка: \(error)")
                    return
                }
                self.reviewCountersDataStore.reset { error in
                    NSLog("warmUp: создание review_counters.preferences_pb, ошибка: \(String(describing: error))")
                }
            }
        }
    }

    /// Проверка файла `<Documents>/<name>` — путь паритетен iosMain
    /// `documentDirectoryPath` (NSDocumentDirectory).
    private func documentsFileExists(_ name: String) -> Bool {
        guard let documents = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first
        else { return false }
        return FileManager.default.fileExists(atPath: documents.appendingPathComponent(name).path)
    }
}

/// Noop-реализация порта телеметрии сбоев для debug-сборки (tasks.md 3.3,
/// паритет BuildConfig.DEBUG-выбора в MainActivity.kt).
private final class NoopCrashReporter: CrashReporter {
    func logException(throwable _: KotlinThrowable, message _: String?) {}
}
