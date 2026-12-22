import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Контент экрана (паритет ExercisesScreenContent + ScreenState)

/// Контент экрана «Упражнения»: заголовок, кнопка архива в toolbar при
/// непустом архиве, таб-переключатель «Упражнения / Категории» (сегментный
/// пикер — стандартный аналог SecondaryTabRow), FAB по вкладке, списки со
/// свайп-действиями строк (design D3, `.swipeActions`), алерты
/// подтверждений удаления/архивации, пустые состояния. Данные и колбэки —
/// параметры: превью передают готовое состояние без ViewModel (паритет
/// `ExercisesScreenState`).
struct ExercisesScreenContent: View {
    let uiState: ExercisesUiState
    var onAddExerciseClick: () -> Void = {}
    var onAddCategoryClick: () -> Void = {}
    var onTabSelect: (ExercisesTab) -> Void = { _ in }
    var onArchivedExercisesClick: () -> Void = {}
    var onRequestEdit: (Exercise) -> Void = { _ in }
    /// Тап строки — открытие деталей упражнения (id) (tasks.md 3.4).
    var onOpenExercise: (Int64) -> Void = { _ in }
    var onRequestArchive: (Exercise) -> Void = { _ in }
    var onRequestDelete: (Exercise) -> Void = { _ in }
    var onConfirmDelete: () -> Void = {}
    var onCancelDelete: () -> Void = {}
    /// Аргумент — значение чекбокса «Больше не показывать» (паритет
    /// suppress в confirmArchive).
    var onConfirmArchive: (Bool) -> Void = { _ in }
    var onCancelArchive: () -> Void = {}
    // SharedKit.Category явно: file-private typealias делал тип свойства
    // приватным у internal-структуры (паттерн CategoryListItemRow)
    var onRequestCategoryEdit: (SharedKit.Category) -> Void = { _ in }
    var onRequestCategoryArchive: (SharedKit.Category) -> Void = { _ in }
    var onRequestCategoryDelete: (SharedKit.Category) -> Void = { _ in }
    var onConfirmCategoryDelete: () -> Void = {}
    var onCancelCategoryDelete: () -> Void = {}
    var onConfirmCategoryArchive: (Bool) -> Void = { _ in }
    var onCancelCategoryArchive: () -> Void = {}

    /// Чекбоксы «Больше не показывать» — по одному на диалог архивации
    /// (паритет suppress в SuccessBody/CategoriesBody); сбрасываются при
    /// смене pending-элемента.
    @State private var suppressExerciseArchive = false
    @State private var suppressCategoryArchive = false

    /// Диалог подтверждения архивации с чекбоксом «Больше не показывать»
    /// (archive-alert-hide): тап по затемнению — отмена (паритет
    /// onDismissRequest), confirm — обычный цвет (операция обратима, паритет
    /// confirmInError = false).
    private struct ArchiveConfirmDialog: View {
        let title: String
        let message: String
        let confirmTitle: String
        let suppressChecked: Binding<Bool>
        let onConfirm: () -> Void
        let onCancel: () -> Void

        var body: some View {
            ZStack {
                Rectangle()
                    .fill(Color.black.opacity(0.3))
                    .ignoresSafeArea()
                    .onTapGesture(perform: onCancel)
                VStack(alignment: .leading, spacing: 16) {
                    Text(title)
                        .font(.headline)
                    Text(message)
                        .font(.subheadline)
                    Toggle(String(localized: .exerciseArchiveDontShowAgain), isOn: suppressChecked)
                        .font(.subheadline)
                    HStack(spacing: 16) {
                        Spacer()
                        Button(String(localized: .cancel), action: onCancel)
                        Button(confirmTitle, action: onConfirm)
                    }
                    .font(.headline)
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(40)
            }
        }
    }

    /// Выбранная вкладка (до первой эмиссии — «Упражнения»: таб-бар и FAB
    /// отрисованы сразу, паритет Android).
    private var selectedTab: ExercisesTab {
        if case let .success(success) = uiState {
            return success.selectedTab
        }
        return .exercises
    }

    private var hasArchived: Bool {
        if case let .success(success) = uiState {
            return success.hasArchived
        }
        return false
    }

    var body: some View {
        Group {
            if case let .success(success) = uiState {
                VStack(spacing: 0) {
                    tabsView
                    if success.selectedTab == .exercises {
                        makeExercisesBodyView(success)
                    } else {
                        makeCategoriesBodyView(success)
                    }
                }
            } else {
                // Loading: списки появятся с первой эмиссией Room-Flow.
                VStack(spacing: 0) {
                    tabsView
                    Spacer()
                }
            }
        }
        .navigationTitle(String(localized: .exercisesTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasArchived {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onArchivedExercisesClick()
                    } label: {
                        Image(systemName: "archivebox")
                            .accessibilityLabel(String(localized: .archiveTitle))
                    }
                }
            }
        }
        .overlay(alignment: .bottomTrailing) { fabView }
        .overlay { archiveDialogsView }
        .alert(
            String(localized: .exerciseDeleteDialogTitle),
            isPresented: Binding(
                get: { pendingDeleteExercise != nil },
                set: {
                    if !$0 {
                        onCancelDelete()
                    }
                }
            ),
            presenting: pendingDeleteExercise
        ) { _ in
            Button(String(localized: .exerciseDeleteDialogConfirm), role: .destructive) {
                onConfirmDelete()
            }
            Button(String(localized: .exerciseDeleteDialogCancel), role: .cancel) {
                onCancelDelete()
            }
        } message: { exercise in
            Text(String(localized: .exerciseDeleteDialogText(exercise.name)))
        }
        .alert(
            String(localized: .categoryDeleteDialogTitle),
            isPresented: Binding(
                get: { pendingDeleteCategory != nil },
                set: {
                    if !$0 {
                        onCancelCategoryDelete()
                    }
                }
            ),
            presenting: pendingDeleteCategory
        ) { _ in
            Button(String(localized: .delete), role: .destructive) {
                onConfirmCategoryDelete()
            }
            Button(String(localized: .cancel), role: .cancel) {
                onCancelCategoryDelete()
            }
        } message: { category in
            Text(String(localized: .categoryDeleteDialogText(CategoryLabels.categoryLabel(category.name))))
        }
        // Свежий чекбокс на каждый открытый диалог архивации (паритет
        // remember-сброса suppress).
        .onChange(of: pendingExerciseArchiveId) { _, _ in suppressExerciseArchive = false }
        .onChange(of: pendingCategoryArchiveId) { _, _ in suppressCategoryArchive = false }
    }

    // MARK: Состояние pending/архива

    private var successState: ExercisesSuccessState? {
        if case let .success(success) = uiState {
            return success
        }
        return nil
    }

    private var pendingDeleteExercise: Exercise? {
        guard let success = successState, let id = success.pendingDeleteId else { return nil }
        return success.exercises.first { $0.id == id }
    }

    private var pendingDeleteCategory: Category? {
        guard let success = successState, let id = success.pendingCategoryDeleteId else { return nil }
        return success.categories.first { $0.id == id }
    }

    private var pendingExerciseArchiveId: Int64? {
        successState?.pendingArchiveId
    }

    private var pendingCategoryArchiveId: Int64? {
        successState?.pendingCategoryArchiveId
    }

    // MARK: Общее (не-версточные хелперы)

    /// «Последний активный» элемент каталога (паритет isLastActive):
    /// флаг видимости «Удалить»/«Архивировать» в свайпах строки —
    /// prevent-from-archiving-all.
    private func isLastActive(_ item: Exercise, in items: [Exercise]) -> Bool {
        items.count == 1 && items[0].id == item.id
    }

    private func isLastActive(_ item: Category, in items: [Category]) -> Bool {
        items.count == 1 && items[0].id == item.id
    }
}

// MARK: - Фрагменты верстки

private extension ExercisesScreenContent {
    /// Таб-переключатель каталога (паритет CatalogTabs/SecondaryTabRow).
    var tabsView: some View {
        Picker("", selection: Binding(
            get: { selectedTab },
            set: { onTabSelect($0) }
        )) {
            Text(String(localized: .exercisesTabExercises)).tag(ExercisesTab.exercises)
            Text(String(localized: .exercisesTabCategories)).tag(ExercisesTab.categories)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// FAB — действует по активной вкладке (паритет ExercisesFab):
    /// contentDescription/a11y-лейбл по вкладке; визуально — общий FabButton.
    var fabView: some View {
        FabButton(
            action: {
                if selectedTab == .categories {
                    onAddCategoryClick()
                } else {
                    onAddExerciseClick()
                }
            },
            accessibilityLabel: selectedTab == .categories
                ? String(localized: .categoriesAddCategory)
                : String(localized: .exercisesAddExercise)
        )
    }

    // MARK: Тело — упражнения

    @ViewBuilder
    func makeExercisesBodyView(_ success: ExercisesSuccessState) -> some View {
        if success.exercises.isEmpty {
            makeEmptyStateView(String(localized: .exercisesListEmpty))
        } else {
            makeExercisesListView(success)
        }
    }

    func makeExercisesListView(_ success: ExercisesSuccessState) -> some View {
        List {
            ForEach(success.exercises, id: \.id) { exercise in
                // Свайпы строки вместо контекст-меню (design D3): видимость
                // пунктов — по isCustom строки и флагу «последний активный».
                ExerciseListItemRow(
                    exercise: exercise,
                    onEdit: onRequestEdit,
                    onArchive: onRequestArchive,
                    onDelete: onRequestDelete,
                    onOpenExercise: { onOpenExercise(exercise.id) },
                    isLastActive: isLastActive(exercise, in: success.exercises)
                )
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.plain)
    }

    // MARK: Тело — категории

    @ViewBuilder
    func makeCategoriesBodyView(_ success: ExercisesSuccessState) -> some View {
        if success.categories.isEmpty {
            makeEmptyStateView(String(localized: .categoriesListEmpty))
        } else {
            makeCategoriesListView(success)
        }
    }

    func makeCategoriesListView(_ success: ExercisesSuccessState) -> some View {
        List {
            ForEach(success.categories, id: \.id) { category in
                // Свайпы строки вместо контекст-меню (design D3, паритет
                // упражнений): видимость пунктов — по isCustom строки и
                // флагу «последний активный».
                CategoryListItemRow(
                    category: category,
                    onEdit: onRequestCategoryEdit,
                    onArchive: onRequestCategoryArchive,
                    onDelete: onRequestCategoryDelete,
                    isLastActive: isLastActive(category, in: success.categories)
                )
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())
            }
        }
        .listStyle(.plain)
    }

    /// Заглушка пустого состояния: один текст по центру (паритет
    /// exercises_list_empty / categories_list_empty).
    func makeEmptyStateView(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Диалоги архивации (с чекбоксом подавления)

    /// Диалоги архивации упражнения и категории: системный `.alert` не
    /// принимает Toggle, поэтому минимальный кастомный оверлей (паритет
    /// ExerciseConfirmDialog + ArchiveSuppressSlot). Подтверждение
    /// передаёт значение чекбокса в onConfirmArchive(suppress:).
    @ViewBuilder
    var archiveDialogsView: some View {
        if let success = successState {
            if let exercise = success.exercises.first(where: { $0.id == success.pendingArchiveId }) {
                ArchiveConfirmDialog(
                    title: String(localized: .exerciseArchiveDialogTitle),
                    message: String(localized: .exerciseArchiveDialogText(exercise.name)),
                    confirmTitle: String(localized: .exerciseArchiveDialogConfirm),
                    suppressChecked: $suppressExerciseArchive,
                    onConfirm: { onConfirmArchive(suppressExerciseArchive) },
                    onCancel: onCancelArchive
                )
                .id(exercise.id)
            }
            if let category = success.categories.first(where: { $0.id == success.pendingCategoryArchiveId }) {
                ArchiveConfirmDialog(
                    title: String(localized: .categoryArchiveDialogTitle),
                    message: String(localized: .categoryArchiveDialogText(CategoryLabels.categoryLabel(category.name))),
                    confirmTitle: String(localized: .categoryArchiveDialogConfirm),
                    suppressChecked: $suppressCategoryArchive,
                    onConfirm: { onConfirmCategoryArchive(suppressCategoryArchive) },
                    onCancel: onCancelCategoryArchive
                )
                .id(category.id)
            }
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension ExercisesScreenContent {
    /// Фикстура каталога: два стандартных + одно кастомное упражнение.
    static func previewExercises() -> [Exercise] {
        func exercise(_ id: Int32, _ name: String, _ category: String, isCustom: Bool = false) -> Exercise {
            Exercise(
                id: Int64(id),
                name: name,
                category: category,
                isCustom: isCustom,
                comment: isCustom ? "Лёгкий вариант" : nil,
                createdAt: 0,
                measuredBy: id == 2 ? ExerciseMeasuredBy.time : ExerciseMeasuredBy.reps,
                isArchived: false,
                iconNumber: KotlinInt(int: id)
            )
        }
        return [
            exercise(13, "Подтягивания", "PULL"),
            exercise(2, "Планка", "CORE"),
            exercise(1, "Разводка гантелей", "PUSH", isCustom: true)
        ]
    }

    /// Фикстура категорий: две стандартных + одна кастомная.
    static func previewCategories() -> [Category] {
        [
            Category(id: 1, name: "PUSH", colorArgb: -1_023_341, isCustom: false, isArchived: false),
            Category(id: 2, name: "PULL", colorArgb: -8_355_712, isCustom: false, isArchived: false),
            Category(id: 3, name: "Спина на тренажёре", colorArgb: -45297, isCustom: true, isArchived: false)
        ]
    }

    static func makePreview(
        uiState: ExercisesUiState
    ) -> ExercisesScreenContent {
        ExercisesScreenContent(uiState: uiState)
    }
}

#Preview("Каталог") {
    NavigationStack {
        ExercisesScreenContent.makePreview(
            uiState: .success(
                ExercisesSuccessState(
                    exercises: ExercisesScreenContent.previewExercises(),
                    categories: ExercisesScreenContent.previewCategories()
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Вкладка категорий") {
    NavigationStack {
        ExercisesScreenContent.makePreview(
            uiState: .success(
                ExercisesSuccessState(
                    exercises: ExercisesScreenContent.previewExercises(),
                    categories: ExercisesScreenContent.previewCategories(),
                    selectedTab: .categories
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пустой каталог") {
    NavigationStack {
        ExercisesScreenContent.makePreview(
            uiState: .success(
                ExercisesSuccessState(
                    exercises: [],
                    categories: []
                )
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
