import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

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

    var body: some View {
        formView
            .navigationTitle(
                uiState.isEditMode
                    ? String(localized: .exerciseEditTitle)
                    : String(localized: .exerciseCreateTitle)
            )
            .navigationBarTitleDisplayMode(.inline)
            // Перехват закрытия при несохранённых изменениях — общий
            // модификатор форм (паритет BackHandler + hasUnsavedChanges,
            // design D4)
            .unsavedChangesGuard(hasChanges: uiState.hasUnsavedChanges, onClose: onBackClick)
            .liftedBottomBar {
                saveBottomBarView
            }
    }
}

// MARK: - Фрагменты верстки

private extension ExerciseCreateScreenContent {
    /// Форма (паритет ExerciseCreateForm): название, пикер иконки,
    /// категория, тип измерения, комментарий.
    var formView: some View {
        Form {
            TextField(String(localized: .exerciseFieldName), text: Binding(
                get: { uiState.name ?? "" },
                set: { onNameChange($0) }
            ))

            ExerciseIconPickerSection(
                selectedIconNumber: uiState.iconNumber,
                onIconSelect: onIconNumberChange
            )

            categoryFieldView

            measuredByFieldView

            TextField(String(localized: .exerciseFieldComment), text: Binding(
                get: { uiState.comment ?? "" },
                set: { onCommentChange($0) }
            ), axis: .vertical)
                .lineLimit(2 ... 4)
        }
    }

    /// Выбор категории (паритет CategoryDropdownField): пикер с пушем
    /// системного экрана (`NavigationFieldPicker`, 13.1); локализованные
    /// лейблы стандартных, кастомные — имя как есть.
    var categoryFieldView: some View {
        NavigationFieldPicker(
            title: String(localized: .exerciseFieldCategory),
            selection: Binding(
                get: { uiState.categoryName },
                set: {
                    if let category = $0 {
                        onCategoryChange(category)
                    }
                }
            ),
            options: uiState.dropdownCategories.map { category in
                FieldPickerOption(value: category.name, label: CategoryLabels.categoryLabel(category.name))
            }
        )
        .accessibilityIdentifier("exercise_category_picker")
    }

    /// Тип измерения — сегментный пикер (паритет
    /// SingleChoiceSegmentedButtonRow: REPS/TIME). Selection — индекс
    /// (Int): KotlinEnum-класс SharedKit не conform к Swift Hashable, тег
    /// самим классом невозможен; значений ровно два — маппинг полон.
    var measuredByFieldView: some View {
        Picker("", selection: Binding(
            get: { uiState.measuredBy === ExerciseMeasuredBy.reps ? 0 : 1 },
            set: { onMeasuredByChange($0 == 0 ? ExerciseMeasuredBy.reps : ExerciseMeasuredBy.time) }
        )) {
            Text(String(localized: .exerciseMeasuredByReps)).tag(0)
            Text(String(localized: .exerciseMeasuredByTime)).tag(1)
        }
        .pickerStyle(.segmented)
    }

    /// Нижняя панель (паритет SaveBottomBar): «Сохранить», подсказка
    /// «упражнение не найдено» (edit-режим guard) и ошибка сохранения.
    var saveBottomBarView: some View {
        VStack(spacing: 4) {
            Button {
                onSaveClick()
            } label: {
                Text(String(localized: .entrySave))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!uiState.canSave)

            if uiState.isExerciseMissing {
                Text(String(localized: .exerciseHintExerciseMissing))
                    .font(.caption)
            }
            if uiState.isSaveError {
                Text(String(localized: .exerciseSaveError))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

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

#Preview("Новое упражнение — пустая форма") {
    NavigationStack {
        ExerciseCreateScreenContent(uiState: ExerciseCreateScreenContent.previewState())
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новое упражнение — заполнено") {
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

#Preview("Изменение упражнения") {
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

#Preview("Упражнение не найдено") {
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
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пикер иконки — выбрана") {
    ExerciseIconPickerSection(selectedIconNumber: 9, onIconSelect: { _ in })
        .padding(16)
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
