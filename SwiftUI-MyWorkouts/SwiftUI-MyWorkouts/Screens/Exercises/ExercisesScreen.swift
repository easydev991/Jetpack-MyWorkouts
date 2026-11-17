import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Экран «Упражнения» (VM-обёртка, паритет ExercisesScreen.kt)

/// Экран «Упражнения» — вкладка каталога: VM-обёртка над `ExercisesViewModel`
/// (контракт VM — пакет 1, tasks.md 5.1) — подписка на `uiState`,
/// one-shot снекбар ошибок (паритет `ExercisesErrorSnackbar`: типизированные
/// причины удаления/архивации упражнений и категорий, упражнения
/// приоритетнее категорий). Вся верстка — в `ExercisesScreenContent`.
struct ExercisesScreen: View {
    @State private var viewModel: ExercisesViewModel
    let onAddExerciseClick: () -> Void
    let onAddCategoryClick: () -> Void
    let onArchivedExercisesClick: () -> Void
    var onEditExercise: (Int64) -> Void = { _ in }
    var onEditCategory: (Int64) -> Void = { _ in }

    /// Текст one-shot снекбара; `nil` — скрыт (паритет SnackbarHostState).
    @State private var snackbarText: String?

    /// Провайдер аналитики из environment (tap-события экрана, design D10):
    /// инъекция — `.environment(\.analyticsService)` в корне окна,
    /// Noop-дефолт накрывает превью и isolated-рендеры без инъекции.
    @Environment(\.analyticsService) private var analytics

    /// Длительность показа снекбара (паритет duration SnackbarDefaults.Short
    /// ≈ 3 с у Android-аналога).
    private static let snackbarDurationMs: UInt64 = 3000

    init(
        viewModel: ExercisesViewModel,
        onAddExerciseClick: @escaping () -> Void,
        onAddCategoryClick: @escaping () -> Void,
        onArchivedExercisesClick: @escaping () -> Void,
        onEditExercise: @escaping (Int64) -> Void = { _ in },
        onEditCategory: @escaping (Int64) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onAddExerciseClick = onAddExerciseClick
        self.onAddCategoryClick = onAddCategoryClick
        self.onArchivedExercisesClick = onArchivedExercisesClick
        self.onEditExercise = onEditExercise
        self.onEditCategory = onEditCategory
    }

    var body: some View {
        ExercisesScreenContent(
            uiState: viewModel.uiState,
            onAddExerciseClick: {
                // FAB-событие в точке нажатия (паритет design D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_EXERCISE_CREATE, value: nil)
                )
                onAddExerciseClick()
            },
            onAddCategoryClick: {
                analytics.log(
                    event: .UserAction(action: .OPEN_CATEGORY_CREATE, value: nil)
                )
                onAddCategoryClick()
            },
            onTabSelect: { viewModel.selectTab(tab: $0) },
            onArchivedExercisesClick: onArchivedExercisesClick,
            onRequestEdit: { exercise in
                onEditExercise(exercise.id)
            },
            onRequestArchive: { viewModel.requestArchive(item: $0) },
            onRequestDelete: { viewModel.requestDelete(item: $0) },
            onConfirmDelete: { viewModel.confirmDelete() },
            onCancelDelete: { viewModel.cancelDelete() },
            onConfirmArchive: { viewModel.confirmArchive(suppress: $0) },
            onCancelArchive: { viewModel.cancelArchive() },
            onRequestCategoryEdit: { onEditCategory($0.id) },
            onRequestCategoryArchive: { viewModel.requestCategoryArchive(id: $0.id) },
            onRequestCategoryDelete: { viewModel.requestCategoryDelete(category: $0) },
            onConfirmCategoryDelete: { viewModel.confirmCategoryDelete() },
            onCancelCategoryDelete: { viewModel.cancelCategoryDelete() },
            onConfirmCategoryArchive: { viewModel.confirmCategoryArchive(suppress: $0) },
            onCancelCategoryArchive: { viewModel.cancelCategoryArchive() }
        )
        // Снекбар one-shot: приход ошибки (смена Equatable-проекции) —
        // показ текста, немедленный сброс канала VM (паритет onErrorShown
        // после showSnackbar), локальный текст живёт 3 с независимо.
        .onChange(of: errorTrigger) { _, new in
            guard let message = snackbarMessage(for: new) else { return }
            snackbarText = message
            if new.exerciseDelete != nil || new.exerciseArchive {
                viewModel.onErrorShown()
            } else {
                viewModel.onCategoryErrorShown()
            }
        }
        .task(id: snackbarText) {
            guard snackbarText != nil else { return }
            try? await Task.sleep(nanoseconds: Self.snackbarDurationMs * 1_000_000)
            if !Task.isCancelled {
                snackbarText = nil
            }
        }
        .overlay(alignment: .bottom) { snackbar }
    }

    // MARK: Снекбар ошибок (паритет ExercisesErrorSnackbar)

    /// Equatable-проекция one-shot ошибок UiState: SharedKit-классы ошибок
    /// не Equatable, поэтому для `.onChange` ошибки сворачиваются в enum-
    /// виды. `nil`/false — канала нет.
    private struct ErrorTrigger: Equatable {
        var exerciseDelete: ExerciseDeleteErrorKind?
        var exerciseArchive = false
        var categoryDelete: CategoryDeleteErrorKind?
        var categoryArchive = false
    }

    /// Вид ошибки удаления упражнения (паритет DeleteExerciseError).
    private enum ExerciseDeleteErrorKind: Equatable {
        case hasLinkedEntries
        case standardExercise
        case lastActive
        case other
    }

    /// Вид ошибки удаления категории (паритет DeleteCategoryError).
    private enum CategoryDeleteErrorKind: Equatable {
        case usedByExercises
        case standardCategory
        case lastActive
        case other
    }

    private var errorTrigger: ErrorTrigger {
        guard case let .success(success) = viewModel.uiState else { return ErrorTrigger() }
        return ErrorTrigger(
            exerciseDelete: exerciseDeleteKind(success.deleteError),
            exerciseArchive: success.archiveError,
            categoryDelete: categoryDeleteKind(success.categoryDeleteError),
            categoryArchive: success.categoryArchiveError
        )
    }

    private func exerciseDeleteKind(_ error: DeleteExerciseError?) -> ExerciseDeleteErrorKind? {
        // Варианты sealed-класса импортируются вложенными типами
        // (swift_name «DeleteExerciseError.HasLinkedEntries»)
        if error is DeleteExerciseError.HasLinkedEntries {
            return .hasLinkedEntries
        }
        if error is DeleteExerciseError.StandardExercise {
            return .standardExercise
        }
        if error is DeleteExerciseError.LastActive {
            return .lastActive
        }
        if error is DeleteExerciseError.Other {
            return .other
        }
        return nil
    }

    private func categoryDeleteKind(_ error: DeleteCategoryError?) -> CategoryDeleteErrorKind? {
        if error is DeleteCategoryError.UsedByExercises {
            return .usedByExercises
        }
        if error is DeleteCategoryError.StandardCategory {
            return .standardCategory
        }
        if error is DeleteCategoryError.LastActive {
            return .lastActive
        }
        if error is DeleteCategoryError.Other {
            return .other
        }
        return nil
    }

    /// Локализованный текст ошибки для снекбара (паритет
    /// deleteErrorText/categoryDeleteErrorText + флаги архивации):
    /// упражнения приоритетнее категорий.
    private func snackbarMessage(for trigger: ErrorTrigger) -> String? {
        if let kind = trigger.exerciseDelete {
            switch kind {
            case .hasLinkedEntries:
                return String(localized: "exercise_delete_error_used_in_workouts")
            case .standardExercise:
                return String(localized: "exercise_delete_error_standard")
            case .lastActive:
                return String(localized: "exercise_last_active_delete_error")
            case .other:
                return String(localized: "exercise_delete_error_generic")
            }
        }
        if trigger.exerciseArchive {
            return String(localized: "exercise_last_active_archive_error")
        }
        if let kind = trigger.categoryDelete {
            switch kind {
            case .usedByExercises:
                return String(localized: "category_delete_error_used_by_exercises")
            case .standardCategory:
                return String(localized: "category_delete_error_standard")
            case .lastActive:
                return String(localized: "category_last_active_delete_error")
            case .other:
                return String(localized: "category_delete_error_generic")
            }
        }
        if trigger.categoryArchive {
            return String(localized: "category_last_active_archive_error")
        }
        return nil
    }

    /// Плашка снекбара: инверсная подложка (паритет тёмного Snackbar M3).
    @ViewBuilder
    private var snackbar: some View {
        if let snackbarText {
            Text(snackbarText)
                .font(.subheadline)
                .foregroundStyle(Color(.systemBackground))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.9), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
    }
}

// MARK: - Контент экрана (паритет ExercisesScreenContent + ScreenState)

/// Контент экрана «Упражнения»: заголовок, кнопка архива в toolbar при
/// непустом архиве, таб-переключатель «Упражнения / Категории» (сегментный
/// пикер — стандартный аналог SecondaryTabRow), FAB по вкладке, списки с
/// long-press контекстным меню (стандартный `.contextMenu`), алерты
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
                    tabs
                    if success.selectedTab == .exercises {
                        exercisesBody(success)
                    } else {
                        categoriesBody(success)
                    }
                }
            } else {
                // Loading: списки появятся с первой эмиссией Room-Flow.
                VStack(spacing: 0) {
                    tabs
                    Spacer()
                }
            }
        }
        .navigationTitle(String(localized: "exercises_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasArchived {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onArchivedExercisesClick) {
                        Image(systemName: "archivebox")
                            .accessibilityLabel(String(localized: "archive_title"))
                    }
                }
            }
        }
        .overlay(alignment: .bottomTrailing) { fab }
        .overlay { archiveDialogs }
        .alert(
            String(localized: "exercise_delete_dialog_title"),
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
            Button(String(localized: "exercise_delete_dialog_confirm"), role: .destructive) {
                onConfirmDelete()
            }
            Button(String(localized: "exercise_delete_dialog_cancel"), role: .cancel) {
                onCancelDelete()
            }
        } message: { exercise in
            Text(String(format: String(localized: "exercise_delete_dialog_text"), exercise.name))
        }
        .alert(
            String(localized: "category_delete_dialog_title"),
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
            Button(String(localized: "delete"), role: .destructive) {
                onConfirmCategoryDelete()
            }
            Button(String(localized: "cancel"), role: .cancel) {
                onCancelCategoryDelete()
            }
        } message: { category in
            Text(String(format: String(localized: "category_delete_dialog_text"), categoryLabel(category.name)))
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

    // MARK: Табы и FAB

    /// Таб-переключатель каталога (паритет CatalogTabs/SecondaryTabRow).
    private var tabs: some View {
        Picker("", selection: Binding(
            get: { selectedTab },
            set: { onTabSelect($0) }
        )) {
            Text(String(localized: "exercises_tab_exercises")).tag(ExercisesTab.exercises)
            Text(String(localized: "exercises_tab_categories")).tag(ExercisesTab.categories)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// FAB — действует по активной вкладке (паритет ExercisesFab):
    /// contentDescription/a11y-лейбл по вкладке.
    private var fab: some View {
        Button(action: {
            if selectedTab == .categories {
                onAddCategoryClick()
            } else {
                onAddExerciseClick()
            }
        }) {
            Image(systemName: "plus")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Color.accentColor))
                .accessibilityLabel(
                    selectedTab == .categories
                        ? String(localized: "categories_add_category")
                        : String(localized: "exercises_add_exercise")
                )
        }
        .padding(24)
    }

    // MARK: Тело — упражнения

    @ViewBuilder
    private func exercisesBody(_ success: ExercisesSuccessState) -> some View {
        if success.exercises.isEmpty {
            emptyState(String(localized: "exercises_list_empty"))
        } else {
            exercisesList(success)
        }
    }

    private func exercisesList(_ success: ExercisesSuccessState) -> some View {
        List {
            ForEach(success.exercises, id: \.id) { exercise in
                ExerciseListItemRow(exercise: exercise)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .contextMenuIfNotEmpty(
                        isPresent: exercise.isCustom || !isLastActive(exercise, in: success.exercises)
                    ) {
                        exerciseMenu(exercise: exercise, isLastActive: isLastActive(exercise, in: success.exercises))
                    }
            }
        }
        .listStyle(.plain)
    }

    /// Пункты меню строки каталога (паритет ActiveContextMenu): кастомный —
    /// Изменить/Архивировать/Удалить (последние два скрываются у последнего
    /// активного), стандартный — только Архивировать.
    @ViewBuilder
    private func exerciseMenu(exercise: Exercise, isLastActive: Bool) -> some View {
        if exercise.isCustom {
            Button {
                onRequestEdit(exercise)
            } label: {
                Label(String(localized: "exercise_list_menu_edit"), systemImage: "pencil")
            }
        }
        if !isLastActive {
            Button {
                onRequestArchive(exercise)
            } label: {
                Label(String(localized: "exercise_list_menu_archive"), systemImage: "archivebox")
            }
            if exercise.isCustom {
                Button(role: .destructive) {
                    onRequestDelete(exercise)
                } label: {
                    Label(String(localized: "exercise_list_menu_delete"), systemImage: "trash")
                }
            }
        }
    }

    // MARK: Тело — категории

    @ViewBuilder
    private func categoriesBody(_ success: ExercisesSuccessState) -> some View {
        if success.categories.isEmpty {
            emptyState(String(localized: "categories_list_empty"))
        } else {
            categoriesList(success)
        }
    }

    private func categoriesList(_ success: ExercisesSuccessState) -> some View {
        List {
            ForEach(success.categories, id: \.id) { category in
                CategoryListItemRow(category: category)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
                    .contextMenuIfNotEmpty(
                        isPresent: category.isCustom || !isLastActive(category, in: success.categories)
                    ) {
                        categoryMenu(category: category, isLastActive: isLastActive(category, in: success.categories))
                    }
            }
        }
        .listStyle(.plain)
    }

    /// Пункты меню категории (паритет ActiveContextMenu с текстами
    /// category_list_menu_*): кастомная — три пункта, стандартная —
    /// только Архивировать.
    @ViewBuilder
    private func categoryMenu(category: Category, isLastActive: Bool) -> some View {
        if category.isCustom {
            Button {
                onRequestCategoryEdit(category)
            } label: {
                Label(String(localized: "category_list_menu_edit"), systemImage: "pencil")
            }
        }
        if !isLastActive {
            Button {
                onRequestCategoryArchive(category)
            } label: {
                Label(String(localized: "category_list_menu_archive"), systemImage: "archivebox")
            }
            if category.isCustom {
                Button(role: .destructive) {
                    onRequestCategoryDelete(category)
                } label: {
                    Label(String(localized: "category_list_menu_delete"), systemImage: "trash")
                }
            }
        }
    }

    // MARK: Общее

    /// «Последний активный» элемент каталога (паритет isLastActive):
    /// guard видимости пунктов меню — prevent-from-archiving-all.
    private func isLastActive(_ item: Exercise, in items: [Exercise]) -> Bool {
        items.count == 1 && items[0].id == item.id
    }

    private func isLastActive(_ item: Category, in items: [Category]) -> Bool {
        items.count == 1 && items[0].id == item.id
    }

    /// Заглушка пустого состояния: один текст по центру (паритет
    /// exercises_list_empty / categories_list_empty).
    private func emptyState(_ text: String) -> some View {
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
    private var archiveDialogs: some View {
        if let success = successState {
            if let exercise = success.exercises.first(where: { $0.id == success.pendingArchiveId }) {
                ArchiveConfirmDialog(
                    title: String(localized: "exercise_archive_dialog_title"),
                    message: String(
                        format: String(localized: "exercise_archive_dialog_text"),
                        exercise.name
                    ),
                    confirmTitle: String(localized: "exercise_archive_dialog_confirm"),
                    suppressChecked: $suppressExerciseArchive,
                    onConfirm: { onConfirmArchive(suppressExerciseArchive) },
                    onCancel: onCancelArchive
                )
                .id(exercise.id)
            }
            if let category = success.categories.first(where: { $0.id == success.pendingCategoryArchiveId }) {
                ArchiveConfirmDialog(
                    title: String(localized: "category_archive_dialog_title"),
                    message: String(
                        format: String(localized: "category_archive_dialog_text"),
                        categoryLabel(category.name)
                    ),
                    confirmTitle: String(localized: "category_archive_dialog_confirm"),
                    suppressChecked: $suppressCategoryArchive,
                    onConfirm: { onConfirmCategoryArchive(suppressCategoryArchive) },
                    onCancel: onCancelCategoryArchive
                )
                .id(category.id)
            }
        }
    }
}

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
                Toggle(String(localized: "exercise_archive_dont_show_again"), isOn: suppressChecked)
                    .font(.subheadline)
                HStack(spacing: 16) {
                    Spacer()
                    Button(String(localized: "cancel"), action: onCancel)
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

// MARK: - Условное контекстное меню

extension View {
    /// Подключает `.contextMenu` только когда меню непусто (паритет
    /// подавления long-press у пустого меню последнего активного
    /// стандартного элемента: пустое меню на iOS не открывается вовсе).
    @ViewBuilder
    func contextMenuIfNotEmpty(
        isPresent: Bool,
        @ViewBuilder content: () -> some View
    ) -> some View {
        if isPresent {
            contextMenu { content() }
        } else {
            self
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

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

#Preview("Каталог — светлая") {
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

#Preview("Каталог — тёмная") {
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
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Вкладка категорий — светлая") {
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

#Preview("Вкладка категорий — тёмная") {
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
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пустой каталог — светлая") {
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

#Preview("Пустой каталог — тёмная") {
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
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
