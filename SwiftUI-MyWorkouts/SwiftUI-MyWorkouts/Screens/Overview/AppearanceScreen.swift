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
                themePickerView
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(String(localized: .appearanceTitle))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Фрагменты верстки

private extension AppearanceScreen {
    /// Ряд настройки темы: заголовок «Тема приложения» слева, выбор —
    /// системным меню-пикером (заголовок скрыт из a11y — его роль
    /// несёт лейбл пикера).
    var themePickerView: some View {
        HStack(spacing: 12) {
            Text(String(localized: .appTheme))
                .bold()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Picker(
                String(localized: .appTheme),
                selection: Binding(
                    get: { viewModel.uiState.theme },
                    set: { viewModel.updateTheme(theme: $0) }
                )
            ) {
                Text(String(localized: .light)).tag(AppTheme.light)
                Text(String(localized: .dark)).tag(AppTheme.dark)
                Text(String(localized: .system)).tag(AppTheme.system)
            }
            .accessibilityAddTraits(.isButton)
        }
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Оформление") {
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

#endif
