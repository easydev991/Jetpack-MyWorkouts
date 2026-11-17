import SharedKit
import SwiftUI

/// Экран «Настроить экран» (паритет EntrySettingsScreen.kt): тогглы
/// видимости опциональных полей формы записи, кнопка «Включить все».
/// VM-обёртка над `EntrySettingsViewModel` (паритет Kotlin-VM: чтение
/// `AppSettingsDataStore.entryFieldVisibility`, сохранение переключений);
/// вся верстка — в `EntrySettingsScreenContent`.
struct EntrySettingsScreen: View {
    @State private var viewModel: EntrySettingsViewModel

    init(viewModel: EntrySettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        EntrySettingsScreenContent(
            visibility: viewModel.uiState.visibility,
            onToggleField: { viewModel.setFieldVisible(field: $0, visible: $1) },
            onEnableAll: { viewModel.enableAll() }
        )
    }
}

/// Контент экрана настройки видимости полей (паритет
/// `EntrySettingsScreenContent`): подзаголовок, список тогглов по
/// `EntryField.entries`, кнопка «Включить все» при выключенном хотя бы
/// одном поле — последний элемент скроллящегося списка.
struct EntrySettingsScreenContent: View {
    /// Видимость полей; отсутствие ключа трактуется как «поле отображается»
    /// (паритет `EntrySettingsUiState.visibility`).
    let visibility: [EntryField: Bool]
    var onToggleField: (EntryField, Bool) -> Void = { _, _ in }
    var onEnableAll: () -> Void = {}

    /// Есть хотя бы один выключенный переключатель — показать кнопку
    /// «Включить все» (паритет `EntrySettingsUiState.hasAnyDisabled`).
    private var hasAnyDisabled: Bool {
        visibility.values.contains(false)
    }

    var body: some View {
        List {
            Section {
                Text(String(localized: "entry_settings_subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)

                ForEach(EntryField.entries, id: \.name) { field in
                    toggleRow(field: field)
                }

                if hasAnyDisabled {
                    Button(action: onEnableAll) {
                        Text(String(localized: "entry_visibility_enable_all"))
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(String(localized: "entry_settings_title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Строка тоггла (паритет `SettingToggleRow`): название поля +
    /// опциональная подсказка под ним.
    private func toggleRow(field: EntryField) -> some View {
        Toggle(
            isOn: Binding(
                get: { visibility[field] ?? true },
                set: { onToggleField(field, $0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(NSLocalizedString(field.labelKey, comment: ""))
                if let hintKey = field.hintKey {
                    Text(NSLocalizedString(hintKey, comment: ""))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Названия/подсказки полей (паритет DomainEnumLabels.kt)

private extension EntryField {
    /// Ключ названия опционального поля формы записи (паритет
    /// `EntryField.labelResId`). Kotlin-enum импортируется классом —
    /// switch над ним не исчерпывающий без `default`.
    var labelKey: String {
        switch self {
        case .sets: "entry_visibility_sets_label"
        case .weight: "entry_visibility_weight_label"
        case .date: "entry_visibility_date_label"
        case .time: "entry_visibility_time_label"
        default: "entry_visibility_comment_label"
        }
    }

    /// Ключ подсказки под названием поля (`nil` — без подсказки; паритет
    /// `EntryField.hintResId`: у WEIGHT/COMMENT подсказки нет).
    var hintKey: String? {
        switch self {
        case .sets: "entry_visibility_sets_hint"
        case .date: "entry_visibility_date_hint"
        case .time: "entry_visibility_time_hint"
        default: nil
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Настроить экран — все поля включены (светлая)") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [:])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настроить экран — все поля включены (тёмная)") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [:])
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настроить экран — часть полей скрыта (светлая)") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [
            .weight: false,
            .comment: false
        ])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настроить экран — часть полей скрыта (тёмная)") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [
            .weight: false,
            .comment: false
        ])
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
