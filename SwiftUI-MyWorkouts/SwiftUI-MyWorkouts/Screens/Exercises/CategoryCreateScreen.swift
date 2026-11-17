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

    @State private var showConfirmDialog = false

    var body: some View {
        form
            .navigationTitle(
                uiState.isEditMode
                    ? String(localized: "category_edit_title")
                    : String(localized: "category_create_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            // Системная back-кнопка (и свайп назад) — стандарт; кастомная
            // стрелка с подтверждением появляется только при несохранённых
            // изменениях (скрытие системной кнопки отключает и поп-жест).
            .navigationBarBackButtonHidden(uiState.hasChanges)
            .toolbar {
                if uiState.hasChanges {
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

    /// Единая точка закрытия (стрелка и подтверждение back): паритет
    /// attemptClose по `hasChanges` (имя или цвет отличаются от стартовой
    /// линии).
    private func attemptClose() {
        if uiState.hasChanges {
            showConfirmDialog = true
        } else {
            onBackClick()
        }
    }

    /// Форма категории (паритет CategoryCreateForm): название + пикер цвета.
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TextField(String(localized: "category_field_name"), text: Binding(
                    get: { uiState.name ?? "" },
                    set: { onNameChange($0) }
                ))
                .textFieldStyle(.roundedBorder)
                // Дубликат — подсказка под полем (паритет supportingText,
                // spec «Валидация уникальности имени категории»).
                if uiState.isDuplicateName {
                    Text(String(localized: "category_error_duplicate"))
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
            Button(action: onSaveClick) {
                Text(String(localized: "entry_save"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!uiState.canSave)

            if uiState.isSaveError {
                Text(String(localized: "category_save_error"))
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
            Text(String(localized: "category_field_color"))
            Spacer(minLength: 8)
            Button(action: onRegenerateColorClick) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .accessibilityLabel(String(localized: "category_color_regenerate"))
            }
            Circle()
                .fill(colorArgb.map(Color.init(argb:)) ?? Color.secondary.opacity(0.4))
                .frame(width: 24, height: 24)
                .accessibilityLabel(String(localized: "category_color_current"))
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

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

#Preview("Новая категория — пустая форма (светлая)") {
    NavigationStack {
        CategoryCreateScreenContent(uiState: CategoryCreateScreenContent.previewState())
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая категория — пустая форма (тёмная)") {
    NavigationStack {
        CategoryCreateScreenContent(uiState: CategoryCreateScreenContent.previewState())
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая категория — дубликат имени (светлая)") {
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

#Preview("Изменение категории (тёмная)") {
    NavigationStack {
        CategoryCreateScreenContent(
            uiState: CategoryCreateScreenContent.previewState(
                name: "Спина на тренажёре",
                isEditMode: true,
                colorArgb: -45297
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Ошибка сохранения (светлая)") {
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

#Preview("Пикер без цвета (тёмная)") {
    CategoryColorPicker(colorArgb: nil, onRegenerateColorClick: {})
        .padding(16)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
