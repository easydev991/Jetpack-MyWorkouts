import SharedKit
import SwiftUI

// MARK: - Маршруты (паритет Screen.kt)

/// Маршруты экранов приложения — enum-паритет всех 13 кейсов `Screen.kt`
/// (design D4): таб-маршруты + пуш-маршруты с path/query-аргументами.
/// Имена кейсов зеркалят имена Kotlin-object'ов; маршруты exercises-флоу —
/// реальные экраны секции 5, маршруты секции 6 (`overview`, `appearance`
/// и др.) объявлены сразу, контент — заглушки до своей секции (порядок
/// секций tasks.md — по зависимостям навигации).
enum Route: Hashable {
    case main
    case exercises
    case more
    case overview
    case overviewSettings
    case appearance
    case appData
    case entrySettings
    case archivedExercises
    /// `entry_create?entryId={entryId}`: `noEntryId` — создание, иначе
    /// редактирование записи (паритет Screen.EntryCreate).
    case entryCreate(entryId: Int64)
    /// `entry_detail/{entryId}` — детали записи.
    case entryDetail(entryId: Int64)
    /// `exercise_create?exerciseId={exerciseId}` (секция 5).
    case exerciseCreate(exerciseId: Int64)
    /// `category_create?categoryId={categoryId}` (секция 5).
    case categoryCreate(categoryId: Int64)

    /// Id «запись не передана» — режим создания (паритет
    /// `Screen.EntryCreate.NO_ENTRY_ID`).
    static let noEntryId: Int64 = -1

    /// Id «упражнение не передано» — режим создания (паритет
    /// `Screen.ExerciseCreate.NO_EXERCISE_ID`).
    static let noExerciseId: Int64 = -1

    /// Id «категория не передана» — режим создания (паритет
    /// `Screen.CategoryCreate.NO_CATEGORY_ID`).
    static let noCategoryId: Int64 = -1

    /// Route для навигации: создание записи (паритет
    /// `Screen.EntryCreate.createRoute()` с дефолтом NO_ENTRY_ID).
    static func entryCreateRoute() -> Route {
        .entryCreate(entryId: noEntryId)
    }

    /// Route для навигации: создание упражнения (паритет
    /// `Screen.ExerciseCreate.createRoute()`).
    static func exerciseCreateRoute() -> Route {
        .exerciseCreate(exerciseId: noExerciseId)
    }

    /// Route для навигации: создание категории (паритет
    /// `Screen.CategoryCreate.createRoute()`).
    static func categoryCreateRoute() -> Route {
        .categoryCreate(categoryId: noCategoryId)
    }
}

// MARK: - Табы (паритет BottomTabs в Screen.kt)

/// Нижние вкладки в порядке отрисовки слева направо (паритет `BottomTabs`,
/// Screen.kt:223): тренировки → упражнения → ещё. Рантайм-видимость вкладки
/// упражнений (`visibleTabs`, настройка с MoreScreen) — секция 6: сейчас
/// все 3 таба.
enum RootTab: Hashable, CaseIterable {
    case main
    case exercises
    case more

    /// Ключ заголовка вкладки (паритет titleResId BottomTab).
    var titleKey: String {
        switch self {
        case .main: "workouts_title"
        case .exercises: "exercises_title"
        case .more: "more_title"
        }
    }

    /// SF Symbol иконки (паритет icon BottomTab: Home/FitnessCenter/Menu).
    var systemImage: String {
        switch self {
        case .main: "house.fill"
        case .exercises: "dumbbell.fill"
        case .more: "line.3.horizontal"
        }
    }

    /// Видимые вкладки = все минус «Упражнения» при выключенной настройке
    /// (паритет `visibleTabs`, Screen.kt:251).
    static func visibleTabs(showExercisesTab: Bool) -> [RootTab] {
        RootTab.allCases.filter { showExercisesTab || $0 != .exercises }
    }
}

// MARK: - Видимость вкладки «Упражнения» (паритет RootScreen.kt:119)

/// Реактивная видимость вкладки «Упражнения» (tasks.md 6.4, паритет
/// `dataStore.showExercisesTab.collectAsState(initial = false)`,
/// RootScreen.kt:119-120): DataStore-флоу → @Observable-состояние корня.
/// Настройка меняется тоглом на MoreScreen; фильтр табов корня —
/// [RootTab.visibleTabs].
@Observable
private final class ExercisesTabVisibility {
    /// Дефолт — паритет `collectAsState(initial = false)`: до первой
    /// эмиссии вкладка скрыта; флоу DataStore эмитит значение сразу.
    private(set) var showExercisesTab = false

    private let collector = ReactiveFlowCollector()

    init(dataStore: AppSettingsDataStore) {
        // Kotlin Boolean приходит в Swift как NSNumber (бридж
        // KotlinBoolean, прецедент ExercisesViewModel.swift:185).
        collector.onValue = { [weak self] value in
            guard let self else { return }
            showExercisesTab = (value as? NSNumber)?.boolValue ?? false
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore.showExercisesTab.collect(collector: collector) { _ in }
    }

    deinit {
        collector.isStopped = true
    }
}

// MARK: - Тема приложения (паритет RootScreen.kt → MyWorkoutsTheme)

/// Реактивная схема темы корня (паритет `appTheme.isDark(systemDark)`
/// в Theme.kt:102 — RootScreen оборачивает контент MaterialTheme):
/// DataStore-флоу `theme` → `ColorScheme?` корня. `nil` — системная
/// схема (`AppTheme.SYSTEM`, дефолт до первой эмиссии).
@Observable
final class AppThemeScheme {
    private(set) var colorScheme: ColorScheme?

    private let collector = ReactiveFlowCollector()

    init(dataStore: AppSettingsDataStore) {
        // Kotlin enum приходит в Swift как SharedKitAppTheme (прецедент
        // AppearanceViewModel.swift:43).
        collector.onValue = { [weak self] value in
            guard let self else { return }
            colorScheme = Self.colorScheme(for: (value as? AppTheme) ?? .system)
        }
        // DataStore-Flow не завершается штатно: комплит — только при
        // sentinel-остановке/ошибке.
        dataStore.theme.collect(collector: collector) { _ in }
    }

    deinit {
        collector.isStopped = true
    }

    /// Единая точка AppTheme→ColorScheme (паритет `AppTheme.isDark`,
    /// AppTheme.kt:27): LIGHT/DARK — принудительная схема, SYSTEM —
    /// nil (схема ОС). Не private: юнит-тест маппинга. KMP-enum в
    /// Swift — ObjC-константы без compile-time exhaustiveness, поэтому
    /// default повторяет SYSTEM (фолбэк на системную для неизвестных).
    static func colorScheme(for theme: AppTheme) -> ColorScheme? {
        switch theme {
        case .light: .light
        case .dark: .dark
        default: nil
        }
    }
}

// MARK: - Корень навигации (паритет RootScreen)

/// Корень приложения (tasks.md 4.2, design D4): `TabView` по видимым
/// табам (паритет `BottomTabs` минус `visibleTabs`-фильтр) под одним
/// `NavigationStack` на вкладку; пуш-маршруты — enum-паритет `Screen.kt`.
/// Экран вне табов покрывает TabView целиком — нижний бар скрыт, как
/// контрактом `currentRoute in tabs.map` на Android.
struct RootView: View {
    /// Зависимости композиционного корня из environment (инъекция
    /// `.environment(dependencies)` в `SwiftUI_MyWorkoutsApp`): источник
    /// VM-фабрик body — `tabStack`/`destination(for:)`. В init environment
    /// недоступен, поэтому корень принимает зависимости init-параметром:
    /// они собирают объекты одноразовой сборки `@State` (ниже), body
    /// читает тот же инстанс из environment.
    @Environment(AppDependencies.self) private var deps

    @State private var selectedTab: RootTab = .main
    /// Путь пушей внутри вкладки (у каждой вкладки свой стек — паттерн
    /// SwiftUI-Days: NavigationStack{TabView} на iOS 26+ не рендерит
    /// navigationTitle/toolbar корней вкладок).
    @State private var mainPath: [Route] = []
    @State private var exercisesPath: [Route] = []
    @State private var morePath: [Route] = []

    /// VM главного экрана — создается один раз на жизнь корня (State
    /// удерживает @Observable-инстанс).
    @State private var mainViewModel: MainViewModel

    /// VM экрана «Упражнения» (вкладка) — тоже один раз на жизнь корня.
    @State private var exercisesViewModel: ExercisesViewModel

    /// Видимость вкладки «Упражнения» (настройка с MoreScreen, tasks 6.4).
    @State private var exercisesTabVisibility: ExercisesTabVisibility

    /// Выбранная тема приложения (настройка экрана «Оформление», гейт 8.1
    /// чек-лист «тема»): применяется в body через preferredColorScheme.
    @State private var appThemeScheme: AppThemeScheme

    /// - Parameter dependencies: Зависимости композиционного корня —
    ///   инстанс `AppDependencies` из `SwiftUI_MyWorkoutsApp` (или свой
    ///   локальный инстанс в превью).
    init(dependencies: AppDependencies) {
        _mainViewModel = State(initialValue: MainViewModel(repository: dependencies.repository))
        _exercisesViewModel = State(
            initialValue: ExercisesViewModel(
                repository: dependencies.repository,
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        )
        _exercisesTabVisibility = State(
            initialValue: ExercisesTabVisibility(dataStore: dependencies.dataStore)
        )
        _appThemeScheme = State(
            initialValue: AppThemeScheme(dataStore: dependencies.dataStore)
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(visibleTabs, id: \.self) { tab in
                tabStack(tab)
                    .tabItem {
                        Label(NSLocalizedString(tab.titleKey, comment: ""), systemImage: tab.systemImage)
                    }
                    .tag(tab)
            }
        }
        // Отложенный показ запроса оценки — ReviewRequestModifier.
        .reviewRequestHandling()
        .onChange(of: exercisesTabVisibility.showExercisesTab) { _, show in
            // Скрытая вкладка не может оставаться выбранной: тогл живёт на
            // MoreScreen, но страхуемся — уводим выбор на «Ещё».
            if !show, selectedTab == .exercises {
                selectedTab = .more
            }
        }
        // Принудительная схема по выбору пользователя; nil — схема ОС
        // (паритет AppTheme.SYSTEM → isDark(systemDark)).
        .preferredColorScheme(appThemeScheme.colorScheme)
    }

    /// Видимые вкладки (паритет `val tabs = visibleTabs(showExercisesTab)`,
    /// RootScreen.kt:125).
    private var visibleTabs: [RootTab] {
        RootTab.visibleTabs(showExercisesTab: exercisesTabVisibility.showExercisesTab)
    }

    /// Стек вкладки: свой NavigationStack на таб (паттерн SwiftUI-Days).
    @ViewBuilder
    private func tabStack(_ tab: RootTab) -> some View {
        switch tab {
        case .main:
            NavigationStack(path: $mainPath) {
                MainScreen(
                    viewModel: mainViewModel,
                    onAddEntryClick: { mainPath.append(Route.entryCreateRoute()) },
                    onEditEntryClick: { mainPath.append(.entryCreate(entryId: $0)) },
                    onOverviewClick: { mainPath.append(.overview) },
                    onOpenEntryClick: { mainPath.append(.entryDetail(entryId: $0)) }
                )
                .toolbar(mainPath.isEmpty ? .automatic : .hidden, for: .tabBar)
                .navigationDestination(for: Route.self) { destination(for: $0, path: $mainPath) }
            }
        case .exercises:
            NavigationStack(path: $exercisesPath) {
                ExercisesScreen(
                    viewModel: exercisesViewModel,
                    onAddExerciseClick: { exercisesPath.append(Route.exerciseCreateRoute()) },
                    onAddCategoryClick: { exercisesPath.append(Route.categoryCreateRoute()) },
                    onArchivedExercisesClick: { exercisesPath.append(.archivedExercises) },
                    onEditExercise: { exercisesPath.append(.exerciseCreate(exerciseId: $0)) },
                    onEditCategory: { exercisesPath.append(.categoryCreate(categoryId: $0)) }
                )
                .toolbar(exercisesPath.isEmpty ? .automatic : .hidden, for: .tabBar)
                .navigationDestination(for: Route.self) { destination(for: $0, path: $exercisesPath) }
            }
        case .more:
            NavigationStack(path: $morePath) {
                MoreScreen(
                    showExercisesTab: exercisesTabVisibility.showExercisesTab,
                    onShowExercisesTabChange: { show in
                        // Запись настройки — в корне (паритет: suspend-setter
                        // из RootScreen, MoreScreen только тап-ивент)
                        deps.dataStore.setShowExercisesTab(show: show) { _ in }
                    },
                    onNavigateAppearance: { morePath.append(.appearance) },
                    onNavigateAppData: { morePath.append(.appData) }
                )
                .toolbar(morePath.isEmpty ? .automatic : .hidden, for: .tabBar)
                .navigationDestination(for: Route.self) { destination(for: $0, path: $morePath) }
            }
        }
    }

    /// Разводка маршрутов (паритет NavHost-регистрации `composable`):
    /// entry-флоу и exercises-флоу — реальные экраны секций 4/5; overview-блок
    /// и настройки — секция 6 (VM создаются на маршруте из deps —
    /// environment-зависимости корня, по прецеденту entry-флоу).
    @ViewBuilder
    private func destination(for route: Route, path: Binding<[Route]>) -> some View {
        switch route {
        case .main, .exercises, .more:
            // Таб-маршруты не пушатся в стек; кейс нужен для полноты enum-паритета
            SectionPlaceholderScreen(title: "Тренировки", section: nil)
        case .overview:
            // Хаб-экран-контейнер (design D4): под-VM конструируются корнем
            // и передаются через init (контракт OverviewScreen).
            OverviewScreen(
                hubViewModel: OverviewHubViewModel(
                    dataStore: deps.dataStore,
                    analyticsProvider: deps.analyticsProvider
                ),
                statsViewModel: StatsViewModel(
                    repository: deps.repository,
                    analyticsProvider: deps.analyticsProvider
                ),
                recordsViewModel: RecordsViewModel(
                    repository: deps.repository,
                    analyticsProvider: deps.analyticsProvider
                ),
                activityViewModel: ActivityViewModel(
                    repository: deps.repository,
                    analyticsProvider: deps.analyticsProvider
                ),
                onOpenSettings: { path.wrappedValue.append(.overviewSettings) }
            )
        case .overviewSettings:
            OverviewSettingsScreen(
                viewModel: OverviewSettingsViewModel(
                    dataStore: deps.dataStore,
                    analyticsProvider: deps.analyticsProvider
                )
            )
        case .appearance:
            AppearanceScreen(
                viewModel: AppearanceViewModel(
                    dataStore: deps.dataStore,
                    analyticsProvider: deps.analyticsProvider
                )
            )
        case .appData:
            AppDataScreen(
                viewModel: AppDataViewModel(
                    repository: deps.repository,
                    dataStore: deps.dataStore,
                    reviewCountersResetter: DataStoreReviewCountersResetter(
                        dataStore: deps.reviewCountersDataStore
                    ),
                    exportUseCase: deps.exportBackupUseCase,
                    importUseCase: deps.importBackupUseCase,
                    analyticsProvider: deps.analyticsProvider,
                    crashReporter: deps.crashReporter
                )
            )
        case .archivedExercises:
            ArchivedExercisesScreen(
                viewModel: ArchivedExercisesViewModel(
                    repository: deps.repository,
                    analyticsProvider: deps.analyticsProvider
                )
            )
        case let .entryCreate(entryId):
            EntryCreateScreen(
                viewModel: EntryCreateViewModel(
                    repository: deps.repository,
                    entryId: entryId,
                    dataStore: deps.dataStore,
                    planReviewMilestone: {
                        await deps.reviewAutoRequestCoordinator.requestReviewIfNeeded()
                    }
                ),
                onBackClick: { path.wrappedValue.removeLast() },
                onOpenSettings: { path.wrappedValue.append(.entrySettings) }
            )
        case let .entryDetail(entryId):
            EntryDetailScreen(
                viewModel: EntryDetailViewModel(
                    repository: deps.repository,
                    entryId: entryId,
                    analyticsProvider: deps.analyticsProvider,
                    crashReporter: deps.crashReporter
                ),
                onBackClick: { path.wrappedValue.removeLast() },
                onEditClick: { path.wrappedValue.append(.entryCreate(entryId: entryId)) }
            )
        case let .exerciseCreate(exerciseId):
            ExerciseCreateScreen(
                viewModel: ExerciseCreateViewModel(
                    repository: deps.repository,
                    exerciseId: exerciseId,
                    analyticsProvider: deps.analyticsProvider
                ),
                onBackClick: { path.wrappedValue.removeLast() }
            )
        case let .categoryCreate(categoryId):
            CategoryCreateScreen(
                viewModel: CategoryCreateViewModel(
                    repository: deps.repository,
                    categoryId: categoryId,
                    analyticsProvider: deps.analyticsProvider
                ),
                onBackClick: { path.wrappedValue.removeLast() }
            )
        case .entrySettings:
            EntrySettingsScreen(
                viewModel: EntrySettingsViewModel(
                    dataStore: deps.dataStore,
                    analyticsProvider: deps.analyticsProvider
                )
            )
        }
    }
}

// MARK: - Заглушки маршрутов секций 5/6

/// Text-заглушка не-таб маршрута или таба своей секции (tasks.md 5/6):
/// явная пометка секции, чтобы заглушку было видно в рантайме и превью.
struct SectionPlaceholderScreen: View {
    /// Готовый дев-титул заглушки (строковый ресурс — в своей секции).
    let title: String

    /// Секция tasks.md, где экран будет реализован (`nil` — без пометки).
    let section: String?

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.title2)
            Text(note)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var note: String {
        guard let section else { return "" }
        return "Заглушка — секция \(section)"
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Корень — светлая") {
    let dependencies = AppDependencies()
    return RootView(dependencies: dependencies)
        .environment(dependencies)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Корень — тёмная") {
    let dependencies = AppDependencies()
    return RootView(dependencies: dependencies)
        .environment(dependencies)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
