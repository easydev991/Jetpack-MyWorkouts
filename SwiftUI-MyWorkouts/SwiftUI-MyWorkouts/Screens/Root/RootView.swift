import OSLog
import SharedKit
import SwiftUI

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

    /// Запросы quick action лаунчера «Добавить тренировку» (tasks.md 9.2):
    /// cold — обработаны в `AppDelegate` до построения графа, warm — через
    /// сцену; счётчик растёт → `onChange` доставляет запрос в навигацию.
    @Environment(QuickActionService.self) private var quickActionService

    @State private var selectedTab: RootTab = .main
    /// Путь пушей внутри вкладки (у каждой вкладки свой стек — паттерн
    /// SwiftUI-Days: NavigationStack{TabView} на iOS 26+ не рендерит
    /// navigationTitle/toolbar корней вкладок).
    @State private var mainPath: [Route] = []
    @State private var exercisesPath: [Route] = []
    @State private var morePath: [Route] = []

    /// Координатор выбора упражнения (exercise-picker-screen, design D4):
    /// один инстанс на приложение, передаётся в контейнеры через
    /// `destination(for:)` — форма связывает `onPick` и поддерживает
    /// `selectedId`, пикер/создание доставляют выбор.
    @State private var exercisePickCoordinator = ExercisePickCoordinator()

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

    /// Фаза сцены — триггер потребления quick action при активации
    /// (background->foreground, tasks.md 9.3).
    @Environment(\.scenePhase) private var scenePhase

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
                makeTabStackView(tab: tab)
                    .tabItem {
                        Label(String(localized: String.LocalizationValue(tab.titleKey)), systemImage: tab.systemImage)
                    }
                    .tag(tab)
            }
        }
        // Отложенный показ запроса оценки — ReviewRequestModifier.
        .reviewRequestHandling()
        // Quick action №2+: доставленный в момент background->foreground
        // запрос потребляем при активации сцены (onAppear отработал раз,
        // мутация requestCount могла не доехать до onChange)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                handleQuickActionRequest()
            }
        }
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
        // Quick action лаунчера: cold-запрос потребляется при первом
        // появлении корня, warm — по изменению счётчика сервиса.
        .onAppear { handleQuickActionRequest() }
        .onChange(of: quickActionService.requestCount) { _, _ in
            handleQuickActionRequest()
        }
    }

    /// Видимые вкладки (паритет `val tabs = visibleTabs(showExercisesTab)`,
    /// RootScreen.kt:125).
    private var visibleTabs: [RootTab] {
        RootTab.visibleTabs(showExercisesTab: exercisesTabVisibility.showExercisesTab)
    }

    /// Путь выбранной вкладки (на Android стек один — на iOS ближайший
    /// эквивалент: стек активной вкладки).
    private var currentPathBinding: Binding<[Route]> {
        switch selectedTab {
        case .main: $mainPath
        case .exercises: $exercisesPath
        case .more: $morePath
        }
    }

    /// Обработка одноразового запроса quick action «Добавить тренировку»
    /// (паритет `ShortcutLaunchEffect`): guard смотрит весь путь выбранной
    /// вкладки — форма не открывается повторно ни когда наверху, ни когда
    /// над ней открыт другой экран (например, настройки записи). Матчится
    /// маршрут EntryCreate целиком (паритет сравнения с `Screen.EntryCreate.route`
    /// в Android), включая edit-вариант с реальным entryId. Решение
    /// логируется тем же событием, что и FAB; форма кладётся поверх
    /// текущего стека, вкладка не переключается (паритет Android).
    private func handleQuickActionRequest() {
        let consumed = quickActionService.consumeAddWorkoutRequest()
        let formInPath = currentPathBinding.wrappedValue.contains(where: { route in
            if case .entryCreate = route {
                true
            } else {
                false
            }
        })
        Log.quickAction.debug("потребление: consumed = \(consumed, privacy: .public), форма в пути = \(formInPath, privacy: .public)")
        #if DEBUG
        QuickActionDebugLog.append("потребление: consumed = \(consumed), форма в пути = \(formInPath), вкладка = \(selectedTab)")
        #endif
        guard consumed, !formInPath else { return }
        deps.analyticsProvider.log(event: .UserAction(action: .OPEN_ENTRY_CREATE, value: nil))
        Log.quickAction.debug("push формы в путь вкладки")
        #if DEBUG
        QuickActionDebugLog.append("push формы в путь вкладки \(selectedTab)")
        #endif
        currentPathBinding.wrappedValue.append(Route.entryCreateRoute())
    }
}

// MARK: - Фрагменты верстки

private extension RootView {
    /// Стек вкладки: свой NavigationStack на таб (паттерн SwiftUI-Days).
    @ViewBuilder
    func makeTabStackView(tab: RootTab) -> some View {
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
                .navigationDestination(for: Route.self) {
                    makeDestinationView(for: $0, path: $mainPath, exercisePickCoordinator: exercisePickCoordinator)
                }
            }
        case .exercises:
            NavigationStack(path: $exercisesPath) {
                ExercisesScreen(
                    viewModel: exercisesViewModel,
                    onAddExerciseClick: { exercisesPath.append(Route.exerciseCreateRoute()) },
                    onAddCategoryClick: { exercisesPath.append(Route.categoryCreateRoute()) },
                    onArchivedExercisesClick: { exercisesPath.append(.archivedExercises) },
                    onEditExercise: { exercisesPath.append(.exerciseCreate(exerciseId: $0)) },
                    onEditCategory: { exercisesPath.append(.categoryCreate(categoryId: $0)) },
                    onOpenExercise: { exercisesPath.append(.exerciseDetail(exerciseId: $0)) }
                )
                .toolbar(exercisesPath.isEmpty ? .automatic : .hidden, for: .tabBar)
                .navigationDestination(for: Route.self) {
                    makeDestinationView(for: $0, path: $exercisesPath, exercisePickCoordinator: exercisePickCoordinator)
                }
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
                .navigationDestination(for: Route.self) {
                    makeDestinationView(for: $0, path: $morePath, exercisePickCoordinator: exercisePickCoordinator)
                }
            }
        }
    }

    /// Разводка маршрутов (паритет NavHost-регистрации `composable`):
    /// каждый пуш-маршрут — контейнер (`RouteContainers.swift`), чей `@State`
    /// держит VM один раз на жизнь записи в стеке (Should 7): `destination`
    /// вызывается в `body` корня — сборка VM здесь пересоздавала бы их и
    /// дублировала Room-подписки на каждый ре-рендер.
    @ViewBuilder
    func makeDestinationView(
        for route: Route,
        path: Binding<[Route]>,
        exercisePickCoordinator: ExercisePickCoordinator
    ) -> some View {
        switch route {
        case .main, .exercises, .more:
            // Таб-маршруты — корни стеков вкладок и в path не пушатся:
            // ветка недостижима и нужна только для полноты switch
            // (enum-паритет Screen.kt).
            Color.clear
        case .overview:
            OverviewRouteView(dependencies: deps, path: path)
        case .overviewSettings:
            OverviewSettingsRouteView(dependencies: deps)
        case .appearance:
            AppearanceRouteView(dependencies: deps)
        case .appData:
            AppDataRouteView(dependencies: deps)
        case .archivedExercises:
            ArchivedExercisesRouteView(dependencies: deps)
        case .exercisePicker:
            ExercisePickerRouteView(
                dependencies: deps,
                coordinator: exercisePickCoordinator,
                path: path
            )
        case let .entryCreate(entryId):
            EntryCreateRouteView(
                entryId: entryId,
                dependencies: deps,
                coordinator: exercisePickCoordinator,
                path: path
            )
        case let .entryDetail(entryId):
            EntryDetailRouteView(entryId: entryId, dependencies: deps, path: path)
        case let .exerciseCreate(exerciseId):
            ExerciseCreateRouteView(
                exerciseId: exerciseId,
                dependencies: deps,
                coordinator: exercisePickCoordinator,
                path: path
            )
        case let .exerciseDetail(exerciseId):
            ExerciseDetailRouteView(exerciseId: exerciseId, dependencies: deps, path: path)
        case let .categoryCreate(categoryId):
            CategoryCreateRouteView(categoryId: categoryId, dependencies: deps, path: path)
        case .entrySettings:
            EntrySettingsRouteView(dependencies: deps)
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Корень") {
    let dependencies = AppDependencies()
    return RootView(dependencies: dependencies)
        .environment(dependencies)
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
