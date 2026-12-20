import SharedKit
import SwiftUI

// MARK: - Экран создания категории (VM-обёртка, паритет CategoryCreateScreen.kt)

/// Экран создания категории (`categoryId == -1`) и переименования
/// (`categoryId != -1`, custom-categories): VM-обёртка над
/// `CategoryCreateViewModel` (контракт VM — пакет 1, tasks.md 5.1) —
/// подписка на состояние и колбэки; вся верстка — в
/// `CategoryCreateScreenContent` (уменьшенная копия
/// `ExerciseCreateScreenContent`).
struct CategoryCreateScreen: View {
    @State private var viewModel: CategoryCreateViewModel
    let onBackClick: () -> Void

    init(viewModel: CategoryCreateViewModel, onBackClick: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
    }

    var body: some View {
        CategoryCreateScreenContent(
            uiState: viewModel.uiState,
            onNameChange: { viewModel.onNameChange(text: $0) },
            onRegenerateColorClick: { viewModel.onRegenerateColorClick() },
            onSaveClick: { viewModel.save(onSaved: onBackClick) },
            onBackClick: onBackClick
        )
    }
}

// MARK: - Контент экрана (паритет CategoryCreateScreenContent + State)

/// Контент экрана категории: заголовок по режиму («Новая категория» /
/// «Изменить категорию»), форма — поле «Название» с подсказкой о дубликате
/// и пикер цвета под ним, нижняя панель с кнопкой «Сохранить» и ошибкой.
/// Закрытие — единая точка: при несохранённых изменениях (`hasChanges`) —
/// подтверждение (паритет BackHandler + hasChanges; строки
/// `entry_confirm_close_*` переиспользуются без новых ключей).
struct CategoryCreateScreenContent: View {
    let uiState: CategoryCreateUiState
    var onNameChange: (String) -> Void = { _ in }
    var onRegenerateColorClick: () -> Void = {}
    var onSaveClick: () -> Void = {}
    var onBackClick: () -> Void = {}

    var body: some View {
        form
            .navigationTitle(
                uiState.isEditMode
                    ? String(localized: .categoryEditTitle)
                    : String(localized: .categoryCreateTitle)
            )
            .navigationBarTitleDisplayMode(.inline)
            // Перехват закрытия при несохранённых изменениях — общий
            // модификатор форм (паритет BackHandler + hasChanges; строки
            // entry_confirm_close_* переиспользуются без новых ключей)
            .unsavedChangesGuard(hasChanges: uiState.hasChanges, onClose: onBackClick)
            .safeAreaInset(edge: .bottom) {
                // Без keyboardLift: обход регрессии iOS 26 (KeyboardLift)
                // нужен только после push/pop с восстановлением фокуса
                // поля — этот экран никуда не пушит и фокус не теряет
                saveBottomBar
            }
    }

    /// Форма категории (паритет CategoryCreateForm): название + пикер цвета.
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TextField(String(localized: .categoryFieldName), text: Binding(
                    get: { uiState.name ?? "" },
                    set: { onNameChange($0) }
                ))
                .textFieldStyle(.roundedBorder)
                // Дубликат — подсказка под полем (паритет supportingText,
                // spec «Валидация уникальности имени категории»).
                if uiState.isDuplicateName {
                    Text(String(localized: .categoryErrorDuplicate))
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                CategoryColorPicker(
                    colorArgb: uiState.colorArgb,
                    onRegenerateColorClick: onRegenerateColorClick
                )
            }
            .padding(16)
        }
    }

    /// Нижняя панель (паритет SaveBottomBar; подсказка «категория не
    /// найдена» не нужна — кнопка недостижимо disabled по canSave).
    private var saveBottomBar: some View {
        VStack(spacing: 4) {
            Button {
                onSaveClick()
            } label: {
                Text(String(localized: .entrySave))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!uiState.canSave)

            if uiState.isSaveError {
                Text(String(localized: .categorySaveError))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Пикер цвета категории (паритет CategoryColorPicker)

/// Пикер цвета: заголовок «Цвет», кнопка регенерации (правила спеки
/// `category-data` — в ViewModel) и кружок текущего цвета. Работает в обоих
/// режимах экрана — цвет виден до сохранения; `colorArgb == nil` —
/// нейтральный плейсхолдер (цвет ещё не сгенерирован/не загружен).
struct CategoryColorPicker: View {
    let colorArgb: Int32?
    let onRegenerateColorClick: () -> Void

    var body: some View {
        HStack {
            Text(String(localized: .categoryFieldColor))
            Spacer(minLength: 8)
            Button {
                onRegenerateColorClick()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .accessibilityLabel(String(localized: .categoryColorRegenerate))
            }
            Circle()
                .fill(colorArgb.map(Color.init(argb:)) ?? Color.secondary.opacity(0.4))
                .frame(width: 24, height: 24)
                .accessibilityLabel(String(localized: .categoryColorCurrent))
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension CategoryCreateScreenContent {
    static func previewState(
        name: String? = nil,
        isEditMode: Bool = false,
        isDuplicateName: Bool = false,
        isSaveError: Bool = false,
        colorArgb: Int32? = nil
    ) -> CategoryCreateUiState {
        CategoryCreateUiState(
            name: name,
            isEditMode: isEditMode,
            isDuplicateName: isDuplicateName,
            isSaveError: isSaveError,
            colorArgb: colorArgb
        )
    }
}

#Preview("Новая категория — пустая форма") {
    NavigationStack {
        CategoryCreateScreenContent(uiState: CategoryCreateScreenContent.previewState())
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая категория — дубликат имени") {
    NavigationStack {
        CategoryCreateScreenContent(
            uiState: CategoryCreateScreenContent.previewState(
                name: "PULL",
                isDuplicateName: true,
                colorArgb: -1_023_341
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Изменение категории") {
    NavigationStack {
        CategoryCreateScreenContent(
            uiState: CategoryCreateScreenContent.previewState(
                name: "Спина на тренажёре",
                isEditMode: true,
                colorArgb: -45297
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Ошибка сохранения") {
    NavigationStack {
        CategoryCreateScreenContent(
            uiState: CategoryCreateScreenContent.previewState(
                name: "Кардио",
                isSaveError: true,
                colorArgb: -1_956_067
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пикер без цвета") {
    CategoryColorPicker(colorArgb: nil, onRegenerateColorClick: {})
        .padding(16)
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
