import SharedKit
import SwiftUI

/// Создание/редактирование упражнения.
struct ExerciseCreateRouteView: View {
    @State private var viewModel: LazyRouteVM<ExerciseCreateViewModel>
    /// Координатор выбора упражнения (design D4): создание, открытое с
    /// пикера, после сохранения возвращает выбор сразу на форму записи.
    private let coordinator: ExercisePickCoordinator
    private let path: Binding<[Route]>

    init(
        exerciseId: Int64,
        dependencies: AppDependencies,
        coordinator: ExercisePickCoordinator,
        path: Binding<[Route]>
    ) {
        _viewModel = State(initialValue: LazyRouteVM {
            ExerciseCreateViewModel(
                repository: dependencies.repository,
                exerciseId: exerciseId,
                analyticsProvider: dependencies.analyticsProvider
            )
        })
        self.coordinator = coordinator
        self.path = path
    }

    var body: some View {
        ExerciseCreateScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onSaved: { id in
                if isFromPicker {
                    coordinator.pick(id: id)
                    // Снимает и создание, и пикер — сразу форма записи
                    // (design D4, спека «Сохранение возвращает на форму
                    // записи с выбранным»).
                    path.wrappedValue.removeLast(2)
                } else {
                    path.wrappedValue.removeLast()
                }
            }
        )
    }

    /// Создание открыто с пикера: под верхним элементом пути — пикер
    /// (design D4); форма записи достижима в стеке только через пикер,
    /// иначе создание пушат каталог/детали упражнения.
    private var isFromPicker: Bool {
        path.wrappedValue.dropLast().last == .exercisePicker
    }
}
