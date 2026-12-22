import SharedKit
import SwiftUI

/// Экран выбора упражнения (exercise-picker-screen, design D4/D6):
/// строка → onPick + возврат на форму, кнопка создания → пуш экрана
/// создания. Запрос пикера сохраняется при возврате — VM живёт в
/// `@State` контейнера, пока запись в стеке (design D1).
struct ExercisePickerRouteView: View {
    @State private var viewModel: LazyRouteVM<ExercisePickerViewModel>
    private let coordinator: ExercisePickCoordinator
    private let path: Binding<[Route]>
    /// Лог просмотра экрана и кнопки создания (design D9, паритет
    /// RootScreen.kt routeToScreen / NavDestinationsEntry.kt).
    private let analyticsProvider: AnalyticsProvider

    init(
        dependencies: AppDependencies,
        coordinator: ExercisePickCoordinator,
        path: Binding<[Route]>
    ) {
        _viewModel = State(initialValue: LazyRouteVM {
            ExercisePickerViewModel(
                repository: dependencies.repository,
                initialSelectedId: coordinator.selectedId
            )
        })
        self.coordinator = coordinator
        self.path = path
        self.analyticsProvider = dependencies.analyticsProvider
    }

    var body: some View {
        ExercisePickerScreen(
            viewModel: viewModel.value,
            onPick: { id in
                coordinator.pick(id: id)
                path.wrappedValue.removeLast()
            },
            onCreateClick: {
                analyticsProvider.log(event: .UserAction(action: .OPEN_EXERCISE_CREATE, value: nil))
                path.wrappedValue.append(Route.exerciseCreateRoute())
            }
        )
        .onAppear {
            // Просмотр экрана — breadcrumbs навигации (design D9, паритет
            // Android ScreenView по routeToScreen).
            analyticsProvider.log(event: .ScreenView(screen: .ExercisePickerScreen))
        }
    }
}
