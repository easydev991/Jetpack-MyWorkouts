import SharedKit
import SwiftUI

/// Вёрстка настроек обзора (паритет OverviewSettingsScreenBody,
/// превью-способна без VM): подзаголовок, тогглы по `OverviewTab.entries`,
/// кнопка «Включить все» при выключенной хотя бы одной вкладке.
struct OverviewSettingsScreenContent: View {
    /// Видимость вкладок; отсутствие ключа трактуется как «вкладка
    /// отображается» (`true`, паритет OverviewSettingsUiState.visibility).
    let visibility: [OverviewTab: Bool]
    var onTabToggle: (OverviewTab, Bool) -> Void = { _, _ in }
    var onEnableAll: () -> Void = {}

    /// Есть хотя бы одна выключенная вкладка — показать кнопку
    /// «Включить все» (паритет OverviewSettingsUiState.hasAnyDisabled).
    private var hasAnyDisabled: Bool {
        visibility.values.contains(false)
    }

    var body: some View {
        List {
            Section {
                Text(String(localized: .overviewSettingsSubtitle))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)

                ForEach(OverviewTab.entries, id: \.name) { tab in
                    makeToggleRowView(tab: tab)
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

private extension OverviewSettingsScreenContent {
    /// Строка тоггла видимости вкладки (паритет SettingToggleRow): guard
    /// последней включённой — внутри VM, тоггл игнорируется.
    func makeToggleRowView(tab: OverviewTab) -> some View {
        Toggle(
            isOn: Binding(
                get: { visibility[tab] ?? true },
                set: { onTabToggle(tab, $0) }
            )
        ) {
            Text(String(localized: String.LocalizationValue(tab.labelKey)))
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Настройки обзора — все вкладки включены") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [:])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настройки обзора — часть вкладок скрыта") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [.records: false, .activity: false])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
