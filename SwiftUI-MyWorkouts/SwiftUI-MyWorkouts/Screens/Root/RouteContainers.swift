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

/// Ленивая коробка VM маршрута.
///
/// `State(initialValue:)` вычисляется на КАЖДЫЙ проход `destination(for:)`,
/// а SwiftUI отбрасывает значение для уже существующей записи стека.
/// Конструкторы VM имеют побочные эффекты — подписки на Room/DataStore-
/// потоки и первый `refresh`, — поэтому собирать их в init нельзя: каждая
/// одноразовая копия контейнера плодила подписки и пересчёты, и цикл
/// «рендер → VM → эмиссия → refresh → рендер» разгонялся сам собой
/// (куча Kotlin/Native росла десятками ГБ без действий пользователя).
/// VM создаётся один раз — при первом обращении из `body` живого
/// экземпляра контейнера; одноразовые копии не трогают `.value` и VM
/// не конструируют вовсе. Все обращения — с MainActor.
private final class LazyRouteVM<VM> {
    private let make: () -> VM
    private var cached: VM?

    init(_ make: @escaping () -> VM) {
        self.make = make
    }

    var value: VM {
        if let cached {
            return cached
        }
        let vm = make()
        cached = vm
        return vm
    }
}

/// Экран «Обзор» (хаб + 4 под-VM).
struct OverviewRouteView: View {
    @State private var vms: LazyRouteVM<OverviewVMs>
    private let path: Binding<[Route]>

    init(dependencies: AppDependencies, path: Binding<[Route]>) {
        _vms = State(initialValue: LazyRouteVM {
            OverviewVMs(dependencies: dependencies)
        })
        self.path = path
    }

    var body: some View {
        let overview = vms.value
        OverviewScreen(
            hubViewModel: overview.hub,
            statsViewModel: overview.stats,
            recordsViewModel: overview.records,
            activityViewModel: overview.activity,
            onOpenSettings: { path.wrappedValue.append(.overviewSettings) }
        )
    }
}

/// Набор VM экрана «Обзор» — собирается лениво, одним блоком.
private struct OverviewVMs {
    let hub: OverviewHubViewModel
    let stats: StatsViewModel
    let records: RecordsViewModel
    let activity: ActivityViewModel

    init(dependencies: AppDependencies) {
        self.hub = OverviewHubViewModel(
            dataStore: dependencies.dataStore,
            analyticsProvider: dependencies.analyticsProvider
        )
        self.stats = StatsViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        )
        self.records = RecordsViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        )
        self.activity = ActivityViewModel(
            repository: dependencies.repository,
            analyticsProvider: dependencies.analyticsProvider
        )
    }
}

/// «Настройки обзора».
struct OverviewSettingsRouteView: View {
    @State private var viewModel: LazyRouteVM<OverviewSettingsViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            OverviewSettingsViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        OverviewSettingsScreen(viewModel: viewModel.value)
    }
}

/// «Оформление».
struct AppearanceRouteView: View {
    @State private var viewModel: LazyRouteVM<AppearanceViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            AppearanceViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        AppearanceScreen(viewModel: viewModel.value)
    }
}

/// «Данные приложения» (бэкап, удаление).
struct AppDataRouteView: View {
    @State private var viewModel: LazyRouteVM<AppDataViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            AppDataViewModel(
                repository: dependencies.repository,
                dataStore: dependencies.dataStore,
                reviewCountersResetter: DataStoreReviewCountersResetter(
                    dataStore: dependencies.reviewCountersDataStore
                ),
                exportUseCase: dependencies.exportBackupUseCase,
                importUseCase: dependencies.importBackupUseCase,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        })
    }

    var body: some View {
        AppDataScreen(viewModel: viewModel.value)
    }
}

/// «Архив упражнений».
struct ArchivedExercisesRouteView: View {
    @State private var viewModel: LazyRouteVM<ArchivedExercisesViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            ArchivedExercisesViewModel(
                repository: dependencies.repository,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        ArchivedExercisesScreen(viewModel: viewModel.value)
    }
}

/// Создание/редактирование записи (`entryId` — режим).
struct EntryCreateRouteView: View {
    @State private var viewModel: LazyRouteVM<EntryCreateViewModel>
    private let path: Binding<[Route]>

    init(entryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            EntryCreateViewModel(
                repository: dependencies.repository,
                entryId: entryId,
                dataStore: dependencies.dataStore,
                planReviewMilestone: {
                    await dependencies.reviewAutoRequestCoordinator.requestReviewIfNeeded()
                }
            )
        })
        self.path = path
    }

    var body: some View {
        EntryCreateScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onOpenSettings: { path.wrappedValue.append(.entrySettings) }
        )
    }
}

/// Детали записи.
struct EntryDetailRouteView: View {
    @State private var viewModel: LazyRouteVM<EntryDetailViewModel>
    private let entryId: Int64
    private let path: Binding<[Route]>

    init(entryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            EntryDetailViewModel(
                repository: dependencies.repository,
                entryId: entryId,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        })
        self.entryId = entryId
        self.path = path
    }

    var body: some View {
        EntryDetailScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onEditClick: { path.wrappedValue.append(.entryCreate(entryId: entryId)) }
        )
    }
}

/// Создание/редактирование упражнения.
struct ExerciseCreateRouteView: View {
    @State private var viewModel: LazyRouteVM<ExerciseCreateViewModel>
    private let path: Binding<[Route]>

    init(exerciseId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            ExerciseCreateViewModel(
                repository: dependencies.repository,
                exerciseId: exerciseId,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
        self.path = path
    }

    var body: some View {
        ExerciseCreateScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() }
        )
    }
}

/// Детали упражнения (просмотр, tasks.md 3.4).
struct ExerciseDetailRouteView: View {
    @State private var viewModel: LazyRouteVM<ExerciseDetailViewModel>
    private let exerciseId: Int64
    private let path: Binding<[Route]>
    /// Лог `EDIT` в точке навигации к редактору (паритет
    /// NavDestinationsExercises.kt, EntryDetail-канон).
    private let analyticsProvider: AnalyticsProvider

    init(exerciseId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            ExerciseDetailViewModel(
                repository: dependencies.repository,
                exerciseId: exerciseId,
                analyticsProvider: dependencies.analyticsProvider,
                crashReporter: dependencies.crashReporter
            )
        })
        self.exerciseId = exerciseId
        self.path = path
        self.analyticsProvider = dependencies.analyticsProvider
    }

    var body: some View {
        ExerciseDetailScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onEditClick: {
                analyticsProvider.log(event: .UserAction(action: .EDIT, value: nil))
                path.wrappedValue.append(.exerciseCreate(exerciseId: exerciseId))
            }
        )
    }
}

/// Создание/редактирование категории.
struct CategoryCreateRouteView: View {
    @State private var viewModel: LazyRouteVM<CategoryCreateViewModel>
    private let path: Binding<[Route]>

    init(categoryId: Int64, dependencies: AppDependencies, path: Binding<[Route]>) {
        _viewModel = State(initialValue: LazyRouteVM {
            CategoryCreateViewModel(
                repository: dependencies.repository,
                categoryId: categoryId,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
        self.path = path
    }

    var body: some View {
        CategoryCreateScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() }
        )
    }
}

/// «Настройки записи».
struct EntrySettingsRouteView: View {
    @State private var viewModel: LazyRouteVM<EntrySettingsViewModel>

    init(dependencies: AppDependencies) {
        _viewModel = State(initialValue: LazyRouteVM {
            EntrySettingsViewModel(
                dataStore: dependencies.dataStore,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
    }

    var body: some View {
        EntrySettingsScreen(viewModel: viewModel.value)
    }
}
