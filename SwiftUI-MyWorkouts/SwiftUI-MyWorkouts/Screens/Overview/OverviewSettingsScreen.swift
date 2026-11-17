import SharedKit
import SwiftUI

/*
 * Экран настроек обзора (паритет OverviewSettingsScreen.kt): подзаголовок,
 * тогглы видимости вкладок, кнопка «Включить все», пока выключена хотя бы
 * одна вкладка. UI не владеет состоянием — запрет выключения последней
 * вкладки обеспечивает VM (тоггл игнорируется, spec).
 */

/// Экран настроек обзора: VM-обёртка над `OverviewSettingsViewModel` —
/// подписка на `uiState`, делегирование тогглов (паритет VM-обёртки
/// EntrySettingsScreen).
struct OverviewSettingsScreen: View {
    @State private var viewModel: OverviewSettingsViewModel

    init(viewModel: OverviewSettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        OverviewSettingsScreenContent(
            visibility: viewModel.uiState.visibility,
            onTabToggle: { viewModel.setTabVisible(tab: $0, visible: $1) },
            onEnableAll: { viewModel.enableAll() }
        )
    }
}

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
                Text(String(localized: "overview_settings_subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)

                ForEach(OverviewTab.entries, id: \.name) { tab in
                    toggleRow(tab: tab)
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

    /// Строка тоггла видимости вкладки (паритет SettingToggleRow): guard
    /// последней включённой — внутри VM, тоггл игнорируется.
    private func toggleRow(tab: OverviewTab) -> some View {
        Toggle(
            isOn: Binding(
                get: { visibility[tab] ?? true },
                set: { onTabToggle(tab, $0) }
            )
        ) {
            Text(NSLocalizedString(tab.labelKey, comment: ""))
        }
    }
}

// MARK: - Ключи названий вкладок (паритет DomainEnumLabels.kt)

private extension OverviewTab {
    /// Ключ названия вкладки обзора.
    var labelKey: String {
        switch self {
        case .stats: "overview_tab_stats"
        case .records: "overview_tab_records"
        default: "overview_tab_activity"
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Настройки обзора — все вкладки включены (светлая)") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [:])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настройки обзора — все вкладки включены (тёмная)") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [:])
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настройки обзора — часть вкладок скрыта (светлая)") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [.records: false, .activity: false])
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Настройки обзора — часть вкладок скрыта (тёмная)") {
    NavigationStack {
        OverviewSettingsScreenContent(visibility: [.records: false, .activity: false])
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
