import SharedKit
import SwiftUI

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
