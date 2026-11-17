import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Экран создания упражнения (VM-обёртка, паритет ExerciseCreateScreen.kt)

/// Экран создания упражнения (`exerciseId == -1`) и редактирования
/// (`exerciseId != -1`, edit-delete-exercise): VM-обёртка над
/// `ExerciseCreateViewModel` (контракт VM — пакет 1, tasks.md 5.1) —
/// подписка на состояние и колбэки; вся верстка — в
/// `ExerciseCreateScreenContent`.
struct ExerciseCreateScreen: View {
    @State private var viewModel: ExerciseCreateViewModel
    let onBackClick: () -> Void

    init(viewModel: ExerciseCreateViewModel, onBackClick: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
    }

    var body: some View {
        ExerciseCreateScreenContent(
            uiState: viewModel.uiState,
            onNameChange: { viewModel.onNameChange(text: $0) },
            onCategoryChange: { viewModel.onCategoryChange(category: $0) },
            onMeasuredByChange: { viewModel.onMeasuredByChange(measuredBy: $0) },
            onCommentChange: { viewModel.onCommentChange(text: $0) },
            onIconNumberChange: { viewModel.onIconNumberChange(iconNumber: $0) },
            onSaveClick: { viewModel.save(onSaved: onBackClick) },
            onBackClick: onBackClick
        )
    }
}

// MARK: - Контент экрана (паритет ExerciseCreateScreenContent + State)

/// Контент экрана создания упражнения: заголовок по режиму («Новое
/// упражнение» / «Изменить упражнение»), форма (название, пикер иконки,
/// категория, тип измерения, комментарий) и нижняя панель с кнопкой
/// «Сохранить», подсказкой и ошибкой. Системная back-кнопка и свайп —
/// стандарт; при несохранённых изменениях появляется кастомная стрелка с
/// подтверждением (паритет BackHandler + hasUnsavedChanges, design D4).
/// Данные и колбэки — параметры: превью передают готовое состояние без
/// ViewModel (паритет `ExerciseCreateScreenState`).
struct ExerciseCreateScreenContent: View {
    let uiState: ExerciseCreateUiState
    var onNameChange: (String) -> Void = { _ in }
    var onCategoryChange: (String) -> Void = { _ in }
    var onMeasuredByChange: (ExerciseMeasuredBy) -> Void = { _ in }
    var onCommentChange: (String) -> Void = { _ in }
    var onIconNumberChange: (Int?) -> Void = { _ in }
    var onSaveClick: () -> Void = {}
    var onBackClick: () -> Void = {}

    @State private var showConfirmDialog = false

    var body: some View {
        form
            .navigationTitle(
                uiState.isEditMode
                    ? String(localized: "exercise_edit_title")
                    : String(localized: "exercise_create_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            // Системная back-кнопка (и свайп назад) — стандарт; кастомная
            // стрелка с подтверждением появляется только при несохранённых
            // изменениях (скрытие системной кнопки отключает и поп-жест).
            .navigationBarBackButtonHidden(uiState.hasUnsavedChanges)
            .toolbar {
                if uiState.hasUnsavedChanges {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: attemptClose) {
                            Image(systemName: "chevron.backward")
                                .accessibilityLabel(String(localized: "back"))
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                saveBottomBar
            }
            .alert(
                String(localized: "entry_confirm_close_dialog_title"),
                isPresented: $showConfirmDialog
            ) {
                Button(String(localized: "entry_confirm_close"), role: .destructive) {
                    showConfirmDialog = false
                    onBackClick()
                }
                Button(String(localized: "cancel"), role: .cancel) {
                    showConfirmDialog = false
                }
            } message: {
                Text(String(localized: "entry_confirm_close_dialog_message"))
            }
    }

    /// Единая точка закрытия (стрелка и подтверждение back): при
    /// несохранённых изменениях — диалог, иначе выход.
    private func attemptClose() {
        if uiState.hasUnsavedChanges {
            showConfirmDialog = true
        } else {
            onBackClick()
        }
    }

    /// Скроллящаяся форма (паритет ExerciseCreateForm): название, пикер
    /// иконки, категория, тип измерения, комментарий.
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TextField(String(localized: "exercise_field_name"), text: Binding(
                    get: { uiState.name ?? "" },
                    set: { onNameChange($0) }
                ))
                .textFieldStyle(.roundedBorder)

                ExerciseIconPickerSection(
                    selectedIconNumber: uiState.iconNumber,
                    onIconSelect: onIconNumberChange
                )

                categoryField

                measuredByField

                TextField(String(localized: "exercise_field_comment"), text: Binding(
                    get: { uiState.comment ?? "" },
                    set: { onCommentChange($0) }
                ), axis: .vertical)
                    .lineLimit(2 ... 4)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(16)
        }
    }

    /// Выпадающий список категорий (паритет CategoryDropdownField):
    /// локализованные лейблы стандартных, кастомные — имя как есть; пока
    /// категория не выбрана — плейсхолдер.
    private var categoryField: some View {
        Menu {
            ForEach(uiState.dropdownCategories, id: \.id) { category in
                Button(categoryLabel(category.name)) {
                    onCategoryChange(category.name)
                }
            }
        } label: {
            outlinedFieldBox(
                label: String(localized: "exercise_field_category"),
                content: {
                    Text(
                        uiState.categoryName.map { categoryLabel($0) }
                            ?? String(localized: "exercise_field_category_select")
                    )
                    .foregroundStyle(uiState.categoryName == nil ? .secondary : .primary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            )
        }
    }

    /// Тип измерения — сегментный пикер (паритет
    /// SingleChoiceSegmentedButtonRow: REPS/TIME). Selection — индекс
    /// (Int): KotlinEnum-класс SharedKit не conform к Swift Hashable, тег
    /// самим классом невозможен; значений ровно два — маппинг полон.
    private var measuredByField: some View {
        Picker("", selection: Binding(
            get: { uiState.measuredBy === ExerciseMeasuredBy.reps ? 0 : 1 },
            set: { onMeasuredByChange($0 == 0 ? ExerciseMeasuredBy.reps : ExerciseMeasuredBy.time) }
        )) {
            Text(String(localized: "exercise_measured_by_reps")).tag(0)
            Text(String(localized: "exercise_measured_by_time")).tag(1)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }

    /// Рамочное поле в стиле OutlinedTextField (паритет
    /// EntryCreateScreen.outlinedFieldBox).
    private func outlinedFieldBox(
        label: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                content()
                Spacer(minLength: 8)
            }
            .padding(12)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
        }
    }

    /// Нижняя панель (паритет SaveBottomBar): «Сохранить», подсказка
    /// «упражнение не найдено» (edit-режим guard) и ошибка сохранения.
    private var saveBottomBar: some View {
        VStack(spacing: 4) {
            Button(action: onSaveClick) {
                Text(String(localized: "entry_save"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!uiState.canSave)

            if uiState.isExerciseMissing {
                Text(String(localized: "exercise_hint_exercise_missing"))
                    .font(.caption)
            }
            if uiState.isSaveError {
                Text(String(localized: "exercise_save_error"))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Пикер иконки (паритет ExerciseIconPickerSection)

/// Секция выбора иконки: заголовок «Иконка», ячейка «Без иконки» и сетка
/// 19 иконок по номерам `ExerciseIcons`. Сетка — `LazyVGrid` с адаптивными
/// колонками (минимум 40 на ячейку, шаг 16), иконка 36×36. Выбор
/// переключается с анимацией; выбранная ячейка неактивна — повторный тап
/// ничего не делает. Работает и при создании, и при редактировании уже
/// выбранной иконки.
struct ExerciseIconPickerSection: View {
    let selectedIconNumber: Int?
    let onIconSelect: (Int?) -> Void

    /// Адаптивные колонки: минимум 40 на ячейку + 16 между ними.
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 40), spacing: 16, alignment: .leading)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "exercise_field_icon"))
                .font(.headline)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 16) {
                // Ячейки — Button (доступная активация VoiceOver, паритет
                // selectable-ячеек): стиль plain — без дефолтной подсветки.
                let isNoneSelected = selectedIconNumber == nil
                Button {
                    withAnimation { onIconSelect(nil) }
                } label: {
                    ExerciseIconPickerCell(
                        selected: isNoneSelected,
                        testId: "exercise_icon_picker_cell_none"
                    ) {
                        // Лейбл a11y — на самой иконке ячейки (паритет
                        // contentDescription у ячейки «Без иконки»).
                        Image(systemName: "slash.circle")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 36, height: 36)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(String(localized: "exercise_icon_picker_no_icon"))
                    }
                }
                .buttonStyle(.plain)
                .disabled(isNoneSelected)

                ForEach(ExerciseIcons.records, id: \.number) { record in
                    let isSelected = selectedIconNumber == record.number
                    Button {
                        withAnimation { onIconSelect(record.number) }
                    } label: {
                        ExerciseIconPickerCell(
                            selected: isSelected,
                            testId: "exercise_icon_picker_cell_\(record.number)"
                        ) {
                            ExerciseIconView(iconNumber: record.number, size: 36)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(isSelected)
                }
            }
        }
    }
}

/// Ячейка сетки иконок (паритет ExerciseIconPickerCell): иконка 36×36 с
/// внутренним отступом 8; рамка поверх контента — RoundedRectangle радиус 8,
/// выбранная — accent 2pt, остальные — сепаратор 1pt. Обводка поверх
/// контента — layout не сдвигает. Радио-семантика: выбранные ячейки
/// помечаются `.isSelected`, лейбл a11y несёт контент ячейки (паритет
/// selectableGroup/Role.RadioButton + contentDescription «Без иконки»).
private struct ExerciseIconPickerCell<Content: View>: View {
    let selected: Bool
    let testId: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        selected ? Color.accentColor : Color.secondary,
                        lineWidth: selected ? 2 : 1
                    )
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
            .accessibilityIdentifier(testId)
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

private extension ExerciseCreateScreenContent {
    /// Форма превью с опциональным предзаполнением (edit-режим).
    static func previewState(
        name: String? = nil,
        categoryName: String? = nil,
        iconNumber: Int? = nil,
        isEditMode: Bool = false,
        isExerciseMissing: Bool = false
    ) -> ExerciseCreateUiState {
        ExerciseCreateUiState(
            name: name,
            categoryName: categoryName,
            availableCategories: [
                Category(id: 1, name: "PUSH", colorArgb: -1_023_341, isCustom: false, isArchived: false),
                Category(id: 3, name: "Спина на тренажёре", colorArgb: -45297, isCustom: true, isArchived: false)
            ],
            measuredBy: ExerciseMeasuredBy.reps,
            comment: nil,
            iconNumber: iconNumber,
            isEditMode: isEditMode,
            isExerciseMissing: isExerciseMissing
        )
    }
}

#Preview("Новое упражнение — пустая форма (светлая)") {
    NavigationStack {
        ExerciseCreateScreenContent(uiState: ExerciseCreateScreenContent.previewState())
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новое упражнение — пустая форма (тёмная)") {
    NavigationStack {
        ExerciseCreateScreenContent(uiState: ExerciseCreateScreenContent.previewState())
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новое упражнение — заполнено (светлая)") {
    NavigationStack {
        ExerciseCreateScreenContent(
            uiState: ExerciseCreateScreenContent.previewState(
                name: "Разводка гантелей",
                categoryName: "PUSH",
                iconNumber: 9
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новое упражнение — заполнено (тёмная)") {
    NavigationStack {
        ExerciseCreateScreenContent(
            uiState: ExerciseCreateScreenContent.previewState(
                name: "Разводка гантелей",
                categoryName: "PUSH",
                iconNumber: 9
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Изменение упражнения (светлая)") {
    NavigationStack {
        ExerciseCreateScreenContent(
            uiState: ExerciseCreateScreenContent.previewState(
                name: "Подтягивания",
                categoryName: "PULL",
                iconNumber: 13,
                isEditMode: true
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Упражнение не найдено (тёмная)") {
    NavigationStack {
        ExerciseCreateScreenContent(
            uiState: ExerciseCreateScreenContent.previewState(
                name: "Пропавшее упражнение",
                categoryName: "PULL",
                isEditMode: true,
                isExerciseMissing: true
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пикер иконки — выбрана (светлая)") {
    ExerciseIconPickerSection(selectedIconNumber: 9, onIconSelect: { _ in })
        .padding(16)
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пикер иконки — выбрана (тёмная)") {
    ExerciseIconPickerSection(selectedIconNumber: 9, onIconSelect: { _ in })
        .padding(16)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
