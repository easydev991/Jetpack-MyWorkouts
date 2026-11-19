import SharedKit
import SwiftUI

// MARK: - Маршрутные контейнеры (Should 7)

// VM пуш-маршрута живёт в `@State` контейнера маршрута, а не собирается
// в `RootView.destination(for:)`: `destination` вызывается в `body`
// корня — любая мутация состояния корня (пуш по пути, тема, видимость
// вкладки) пересобирала VM и дублировала Room-подписки ядра. Идентичность
// контейнера = элемент пути NavigationStack: `@State` создаётся один раз
// на жизнь записи в стеке и переживает ре-рендеры корня. Обратные
// колбэки экрана получают `Binding` пути как параметр init.

/// Экран «Обзор» (хаб + 4 под-VM).
struct OverviewRouteView: View {
    @State private var hubViewModel: OverviewHubViewModel
    @State private var statsViewModel: StatsViewModel
    @State private var recordsViewModel: RecordsViewModel
    @State private var activityViewModel: ActivityViewModel
    private let path: Binding<[Route]>

    init(dependencies: AppDependencies, path: Binding<[Route]>) {
        _hubViewModel = State(initialValue: OverviewHubViewModel(
            dataStore: dependencies.dataStore,
            analyticsProvider: dependencies.analyticsProvider
        ))
        _statsViewModel = State(initialValue: StatsViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        ))
        _recordsViewModel = State(initialValue: RecordsViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        ))
        _activityViewModel = State(initialValue: ActivityViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        ))
        self.path = path
    }

    var body: some View {
        OverviewScreen(
            hubViewModel: hubViewModel,
            statsViewModel: statsViewModel,
            recordsViewModel: recordsViewModel,
            activityViewModel: activityViewModel,
            onOpenSettings: { path.wrappedValue.append(.overviewSettings) }
        )
    }
}

/// «Настройки обзора».
struct OverviewSettingsRouteView: View {
    @State private var viewModel: OverviewSettingsViewModel

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: OverviewSettingsViewModel(
            dataStore: dependencies.dataStore,
            analyticsProvider: dependencies.analyticsProvider
        ))
    }

    var body: some View {
        OverviewSettingsScreen(viewModel: viewModel)
    }
}

/// «Оформление».
struct AppearanceRouteView: View {
    @State private var viewModel: AppearanceViewModel

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: AppearanceViewModel(
            dataStore: dependencies.dataStore,
            analyticsProvider: dependencies.analyticsProvider
        ))
    }

    var body: some View {
        AppearanceScreen(viewModel: viewModel)
    }
}

/// «Данные приложения» (бэкап, удаление).
struct AppDataRouteView: View {
    @State private var viewModel: AppDataViewModel

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: AppDataViewModel(
            repository: dependencies.repository,
            dataStore: dependencies.dataStore,
            reviewCountersResetter: DataStoreReviewCountersResetter(
                dataStore: dependencies.reviewCountersDataStore
            ),
            exportUseCase: dependencies.exportBackupUseCase,
            importUseCase: dependencies.importBackupUseCase,
            analyticsProvider: dependencies.analyticsProvider,
            crashReporter: dependencies.crashReporter
        ))
    }

    var body: some View {
        AppDataScreen(viewModel: viewModel)
    }
}

/// «Архив упражнений».
struct ArchivedExercisesRouteView: View {
    @State private var viewModel: ArchivedExercisesViewModel

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: ArchivedExercisesViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        ))
    }

    var body: some View {
        ArchivedExercisesScreen(viewModel: viewModel)
    }
}

/// Создание/редактирование записи (`entryId` — режим).
struct EntryCreateRouteView: View {
    @State private var viewModel: EntryCreateViewModel
    private let path: Binding<[Route]>

    init(entryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: EntryCreateViewModel(
            repository: dependencies.repository,
            entryId: entryId,
            dataStore: dependencies.dataStore,
            planReviewMilestone: {
                await dependencies.reviewAutoRequestCoordinator.requestReviewIfNeeded()
            }
        ))
        self.path = path
    }

    var body: some View {
        EntryCreateScreen(
            viewModel: viewModel,
            onBackClick: { path.wrappedValue.removeLast() },
            onOpenSettings: { path.wrappedValue.append(.entrySettings) }
        )
    }
}

/// Детали записи.
struct EntryDetailRouteView: View {
    @State private var viewModel: EntryDetailViewModel
    private let entryId: Int64
    private let path: Binding<[Route]>

    init(entryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: EntryDetailViewModel(
            repository: dependencies.repository,
            entryId: entryId,
            analyticsProvider: dependencies.analyticsProvider,
            crashReporter: dependencies.crashReporter
        ))
        self.entryId = entryId
        self.path = path
    }

    var body: some View {
        EntryDetailScreen(
            viewModel: viewModel,
            onBackClick: { path.wrappedValue.removeLast() },
            onEditClick: { path.wrappedValue.append(.entryCreate(entryId: entryId)) }
        )
    }
}

/// Создание/редактирование упражнения.
struct ExerciseCreateRouteView: View {
    @State private var viewModel: ExerciseCreateViewModel
    private let path: Binding<[Route]>

    init(exerciseId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: ExerciseCreateViewModel(
            repository: dependencies.repository,
            exerciseId: exerciseId,
            analyticsProvider: dependencies.analyticsProvider
        ))
        self.path = path
    }

    var body: some View {
        ExerciseCreateScreen(
            viewModel: viewModel,
            onBackClick: { path.wrappedValue.removeLast() }
        )
    }
}

/// Создание/редактирование категории.
struct CategoryCreateRouteView: View {
    @State private var viewModel: CategoryCreateViewModel
    private let path: Binding<[Route]>

    init(categoryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: CategoryCreateViewModel(
            repository: dependencies.repository,
            categoryId: categoryId,
            analyticsProvider: dependencies.analyticsProvider
        ))
        self.path = path
    }

    var body: some View {
        CategoryCreateScreen(
            viewModel: viewModel,
            onBackClick: { path.wrappedValue.removeLast() }
        )
    }
}

/// «Настройки записи».
struct EntrySettingsRouteView: View {
    @State private var viewModel: EntrySettingsViewModel

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: EntrySettingsViewModel(
            dataStore: dependencies.dataStore,
            analyticsProvider: dependencies.analyticsProvider
        ))
    }

    var body: some View {
        EntrySettingsScreen(viewModel: viewModel)
    }
}
