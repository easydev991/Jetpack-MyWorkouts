import SharedKit
import SwiftUI

/// Создание/редактирование записи (`entryId` — режим).
struct EntryCreateRouteView: View {
    @State private var viewModel: LazyRouteVM<EntryCreateViewModel>
    /// Координатор выбора упражнения (design D4): в `body` контейнер
    /// связывает `onPick` (выбор пикера/создания → VM) и поддерживает
    /// `selectedId` по текущему выбору формы — галочка пикера.
    private let coordinator: ExercisePickCoordinator
    private let path: Binding<[Route]>

    init(
        entryId: Int64,
        dependencies: AppDependencies,
        coordinator: ExercisePickCoordinator,
        path: Binding<[Route]>
    ) {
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
        self.coordinator = coordinator
        self.path = path
    }

    var body: some View {
        EntryCreateScreen(
            viewModel: viewModel.value,
            onBackClick: { path.wrappedValue.removeLast() },
            onOpenSettings: { path.wrappedValue.append(.entrySettings) },
            onOpenExercisePicker: { path.wrappedValue.append(.exercisePicker) }
        )
        .onAppear {
            // Назначение идемпотентно при ре-рендерах; при двух формах в
            // стеке onPick перезаписывается верхней (пикер открывается
            // только с верхней формы — design D4). VM — weak: координатор
            // переживает форму, сильный захват держал бы снятую со стека
            // форму с её потоками DataStore/Room до следующего открытия.
            let vm = viewModel.value
            coordinator.onPick = { [weak vm] id in
                vm?.onExercisePicked(id: id)
            }
            // Координатор живёт всё приложение: без синхронизации с выбором
            // формы выбор прошлой сессии протаскивался в пикер новой —
            // галочка на упражнении, которого в форме нет.
            coordinator.selectedId = viewModel.value.uiState.selectedExercise?.id
        }
        .onChange(of: viewModel.value.uiState.selectedExercise?.id) { _, selectedId in
            // Форма — источник текущего выбора для галочки пикера; резолв
            // исходного упражнения edit-режима прилетает после пуша —
            // изменение подхватится здесь.
            coordinator.selectedId = selectedId
        }
    }
}
