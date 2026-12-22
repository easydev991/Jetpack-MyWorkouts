import SharedKit
import SwiftUI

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
                Text(String(localized: .entrySettingsSubtitle))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)

                ForEach(EntryField.entries, id: \.name) { field in
                    makeToggleRowView(field: field)
                }

                if hasAnyDisabled {
                    Button {
                        onEnableAll()
                    } label: {
                        Text(String(localized: .entryVisibilityEnableAll))
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(String(localized: .entrySettingsTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Фрагменты верстки

private extension EntrySettingsScreenContent {
    /// Строка тоггла (паритет `SettingToggleRow`): название поля +
    /// опциональная подсказка под ним.
    func makeToggleRowView(field: EntryField) -> some View {
        Toggle(
            isOn: Binding(
                get: { visibility[field] ?? true },
                set: { onToggleField(field, $0) }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: String.LocalizationValue(field.labelKey)))
                if let hintKey = field.hintKey {
                    Text(String(localized: String.LocalizationValue(hintKey)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Настроить экран — все поля включены") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [:])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настроить экран — часть полей скрыта") {
    NavigationStack {
        EntrySettingsScreenContent(visibility: [
            .weight: false,
            .comment: false
        ])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
