import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Экран «Архив» (VM-обёртка, паритет ArchivedExercisesScreen.kt)

/// Экран «Архив» — реактивные списки архивных упражнений и архивных
/// категорий с таб-переключателем (exercises-archive + custom-categories).
/// Не участвует в нижней навигации — пуш-маршрут `.archivedExercises`
/// (паритет `Screen.ArchivedExercises` вне BottomTabs).
///
/// VM-обёртка над `ArchivedExercisesViewModel` (контракт VM — пакет 1,
/// tasks.md 5.1); вся верстка — в `ArchivedExercisesScreenContent`.
struct ArchivedExercisesScreen: View {
    @State private var viewModel: ArchivedExercisesViewModel

    init(viewModel: ArchivedExercisesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ArchivedExercisesScreenContent(
            uiState: viewModel.uiState,
            onTabSelect: { viewModel.selectTab(tab: $0) },
            onUnarchiveExercise: { viewModel.unarchive(id: $0) },
            onUnarchiveCategory: { viewModel.unarchiveCategory(id: $0) }
        )
    }
}

// MARK: - Контент экрана (паритет ArchivedExercisesScreenContent + State)

/// Контент экрана «Архив»: заголовок «Архив», таб-бар только при двух
/// непустых коллекциях (паритет видимости таб-бара), списки по вкладке или
/// заглушка пустого архива, long-press меню «Вернуть». Данные и колбэки —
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
                        tabs
                    }
                    content(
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
        .navigationTitle(String(localized: "archive_title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Разводка контента (паритет when в ArchivedExercisesScreenContent):
    /// обе коллекции пусты — заглушка (экран не закрывается); один непустой
    /// тип — его список, вкладка не важна; оба — контент по вкладке.
    @ViewBuilder
    private func content(
        exercises: [Exercise],
        categories: [Category],
        selectedTab: ArchivedTab
    ) -> some View {
        if exercises.isEmpty, categories.isEmpty {
            emptyStub
        } else if categories.isEmpty {
            exercisesList(exercises)
        } else if exercises.isEmpty {
            categoriesList(categories)
        } else if selectedTab == .exercises {
            exercisesList(exercises)
        } else {
            categoriesList(categories)
        }
    }

    /// Таб-переключатель архива (паритет CatalogTabs).
    private var tabs: some View {
        Picker("", selection: Binding(
            get: { selectedTab },
            set: { onTabSelect($0) }
        )) {
            Text(String(localized: "exercises_tab_exercises")).tag(ArchivedTab.exercises)
            Text(String(localized: "exercises_tab_categories")).tag(ArchivedTab.categories)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Заглушка пустого архива: «В архиве пусто» по центру (паритет
    /// ArchivedEmptyStub), показывается только когда пусты ОБЕ коллекции.
    private var emptyStub: some View {
        Text(String(localized: "archived_exercises_empty"))
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func exercisesList(_ exercises: [Exercise]) -> some View {
        List {
            ForEach(exercises, id: \.id) { exercise in
                ExerciseListItemRow(exercise: exercise)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .contextMenu {
                        Button {
                            onUnarchiveExercise(exercise.id)
                        } label: {
                            Label(
                                String(localized: "exercise_list_menu_unarchive"),
                                systemImage: "tray.and.arrow.up"
                            )
                        }
                    }
            }
        }
        .listStyle(.plain)
    }

    private func categoriesList(_ categories: [Category]) -> some View {
        List {
            ForEach(categories, id: \.id) { category in
                CategoryListItemRow(category: category)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .contextMenu {
                        Button {
                            onUnarchiveCategory(category.id)
                        } label: {
                            Label(
                                String(localized: "exercise_list_menu_unarchive"),
                                systemImage: "tray.and.arrow.up"
                            )
                        }
                    }
            }
        }
        .listStyle(.plain)
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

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

#Preview("Архив — обе вкладки — светлая") {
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

#Preview("Архив — обе вкладки — тёмная") {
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
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив — только упражнения — светлая") {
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

#Preview("Архив — только категории — тёмная") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(
                ArchivedExercisesSuccessState(
                    categories: ArchivedExercisesScreenContent.previewCategories()
                )
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив пуст — светлая") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(ArchivedExercisesSuccessState())
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Архив пуст — тёмная") {
    NavigationStack {
        ArchivedExercisesScreenContent.makePreview(
            uiState: .success(ArchivedExercisesSuccessState())
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
