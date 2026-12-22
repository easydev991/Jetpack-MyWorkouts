import SharedKit
import SwiftUI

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
