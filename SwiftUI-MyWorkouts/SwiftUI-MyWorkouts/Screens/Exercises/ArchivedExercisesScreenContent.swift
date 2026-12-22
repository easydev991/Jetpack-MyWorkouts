import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Контент экрана (паритет ArchivedExercisesScreenContent + State)

/// Контент экрана «Архив»: заголовок «Архив», таб-бар только при двух
/// непустых коллекциях (паритет видимости таб-бара), списки по вкладке или
/// заглушка пустого архива, свайп «Вернуть». Данные и колбэки —
/// параметры: превью передают готовое состояние без ViewModel (паритет
/// `ArchivedExercisesState`).
struct ArchivedExercisesScreenContent: View {
    let uiState: ArchivedExercisesUiState
    var onTabSelect: (ArchivedTab) -> Void = { _ in }
    var onUnarchiveExercise: (Int64) -> Void = { _ in }
    var onUnarchiveCategory: (Int64) -> Void = { _ in }

    /// Выбранная вкладка (до первой эмиссии — «Упражнения», паритет Android).
    private var selectedTab: ArchivedTab {
        if case let .success(success) = uiState {
            return success.selectedTab
        }
        return .exercises
    }

    var body: some View {
        Group {
            if case let .success(success) = uiState {
                VStack(spacing: 0) {
                    // Таб-бар только при двух непустых коллекциях (паритет
                    // «таб-бар при ≥ 2 видимых вкладках»).
                    if !success.exercises.isEmpty, !success.categories.isEmpty {
                        tabsView
                    }
                    makeContentView(
                        exercises: success.exercises,
                        categories: success.categories,
                        selectedTab: success.selectedTab
                    )
                }
            } else {
                // Loading: контент появится с первой эмиссией Room-Flow.
                Color.clear
            }
        }
        .navigationTitle(String(localized: .archiveTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Фрагменты верстки

private extension ArchivedExercisesScreenContent {
    /// Разводка контента (паритет when в ArchivedExercisesScreenContent):
    /// обе коллекции пусты — заглушка (экран не закрывается); один непустой
    /// тип — его список, вкладка не важна; оба — контент по вкладке.
    @ViewBuilder
    func makeContentView(
        exercises: [Exercise],
        categories: [Category],
        selectedTab: ArchivedTab
    ) -> some View {
        if exercises.isEmpty, categories.isEmpty {
            emptyStubView
        } else if categories.isEmpty {
            makeExercisesListView(exercises)
        } else if exercises.isEmpty {
            makeCategoriesListView(categories)
        } else if selectedTab == .exercises {
            makeExercisesListView(exercises)
        } else {
            makeCategoriesListView(categories)
        }
    }

    /// Таб-переключатель архива (паритет CatalogTabs).
    var tabsView: some View {
        Picker("", selection: Binding(
            get: { selectedTab },
            set: { onTabSelect($0) }
        )) {
            Text(String(localized: .exercisesTabExercises)).tag(ArchivedTab.exercises)
            Text(String(localized: .exercisesTabCategories)).tag(ArchivedTab.categories)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Заглушка пустого архива: «В архиве пусто» по центру (паритет
    /// ArchivedEmptyStub), показывается только когда пусты ОБЕ коллекции.
    var emptyStubView: some View {
        Text(String(localized: .archivedExercisesEmpty))
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func makeExercisesListView(_ exercises: [Exercise]) -> some View {
        List {
            ForEach(exercises, id: \.id) { exercise in
                ExerciseListItemRow(exercise: exercise)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        SwipeRestoreButton(title: String(localized: .exerciseListMenuUnarchive)) {
                            onUnarchiveExercise(exercise.id)
                        }
                    }
            }
        }
        .listStyle(.plain)
    }

    func makeCategoriesListView(_ categories: [Category]) -> some View {
        List {
            ForEach(categories, id: \.id) { category in
                CategoryListItemRow(category: category)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        SwipeRestoreButton(title: String(localized: .exerciseListMenuUnarchive)) {
                            onUnarchiveCategory(category.id)
                        }
                    }
            }
        }
        .listStyle(.plain)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension ArchivedExercisesScreenContent {
    static func previewExercises() -> [Exercise] {
        [
            Exercise(
                id: 15, name: "Отжимания", category: "PUSH", isCustom: false,
                comment: nil, createdAt: 0, measuredBy: ExerciseMeasuredBy.reps,
                isArchived: true, iconNumber: KotlinInt(int: 15)
            ),
            Exercise(
                id: 20, name: "Жим стоя с гантелями", category: "PUSH", isCustom: true,
                comment: "Гантели 8 кг", createdAt: 0, measuredBy: ExerciseMeasuredBy.reps,
                isArchived: true, iconNumber: nil
            )
        ]
    }

    static func previewCategories() -> [Category] {
        [
            Category(id: 4, name: "Спина на тренажёре", colorArgb: -45297, isCustom: true, isArchived: true)
        ]
    }

    static func makePreview(
        uiState: ArchivedExercisesUiState
    ) -> ArchivedExercisesScreenContent {
        ArchivedExercisesScreenContent(uiState: uiState)
    }
}

#Preview("Архив — обе вкладки") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(
                ArchivedExercisesSuccessState(
                    exercises: ArchivedExercisesScreenContent.previewExercises(),
                    categories: ArchivedExercisesScreenContent.previewCategories()
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив — только упражнения") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(
                ArchivedExercisesSuccessState(
                    exercises: ArchivedExercisesScreenContent.previewExercises()
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив — только категории") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(
                ArchivedExercisesSuccessState(
                    categories: ArchivedExercisesScreenContent.previewCategories()
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив пуст") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(ArchivedExercisesSuccessState())
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
