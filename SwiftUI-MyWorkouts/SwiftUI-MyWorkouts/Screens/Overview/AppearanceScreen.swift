import SharedKit
import SwiftUI

/// Экран «Оформление приложения» (tasks.md 6.4, паритет
/// AppearanceScreen.kt): выбор темы — светлая/тёмная/системная в порядке
/// Android-экрана. Секция динамических цветов не переносится (design
/// D4): Material You не применим на iOS, ключ DataStore
/// `use_dynamic_colors` игнорируется.
///
/// Вёрстка — системный паттерн настройки на некарточном контенте:
/// заголовок секции слева (жирный), справа — `Picker` со стилем меню
/// (компактная кнопка с текущим значением); контент — `ScrollView` с
/// ведущим выравниванием и стандартным паддингом, скролл без отскока,
/// когда контент помещается (`scrollBounceBehavior(.basedOnSize)`).
struct AppearanceScreen: View {
    @State private var viewModel: AppearanceViewModel

    init(viewModel: AppearanceViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                themePicker
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(NSLocalizedString("appearance_title", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Ряд настройки темы: заголовок «Тема приложения» слева, выбор —
    /// системным меню-пикером (заголовок скрыт из a11y — его роль
    /// несёт лейбл пикера).
    private var themePicker: some View {
        HStack(spacing: 12) {
            Text(NSLocalizedString("app_theme", comment: ""))
                .bold()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Picker(
                NSLocalizedString("app_theme", comment: ""),
                selection: Binding(
                    get: { viewModel.uiState.theme },
                    set: { viewModel.updateTheme(theme: $0) }
                )
            ) {
                Text(NSLocalizedString("light", comment: "")).tag(AppTheme.light)
                Text(NSLocalizedString("dark", comment: "")).tag(AppTheme.dark)
                Text(NSLocalizedString("system", comment: "")).tag(AppTheme.system)
            }
            .accessibilityAddTraits(.isButton)
        }
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Оформление — светлая") {
    NavigationStack {
        AppearanceScreen(
            viewModel: AppearanceViewModel(
                dataStore: nil,
                analyticsProvider: NoopAnalyticsProvider()
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Оформление — тёмная") {
    NavigationStack {
        AppearanceScreen(
            viewModel: AppearanceViewModel(
                dataStore: nil,
                analyticsProvider: NoopAnalyticsProvider()
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
