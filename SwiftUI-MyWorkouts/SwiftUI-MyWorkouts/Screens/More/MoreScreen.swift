import OSLog
import SwiftUI
import UIKit

/// Экран «Ещё» (tasks.md 6.4, паритет MoreScreen.kt) — точка входа в
/// дополнительные настройки: переходы «Оформление приложения» и «Данные
/// приложения», тогл видимости вкладки «Упражнения» (паритет
/// `ExercisesTabToggle`), обратная связь, GitHub и версия приложения.
///
/// Вёрстка — системный паттерн экрана действий: центрированный по
/// вертикали плоский стек кнопок `.borderedProminent` (интервал 16,
/// порядок: переходы → тогл вкладки → обратная связь → GitHub), ниже —
/// версия приложения вторичным цветом по центру. Скролл без отскока,
/// когда контент помещается (`scrollBounceBehavior(.basedOnSize)`).
///
/// Экран без ViewModel (паритет Android: состояние и запись — выше по
/// потоку, в корне): получает `showExercisesTab` + колбэк, навигацию
/// прокидывает колбэками (маршруты корня — пакет 3). Параметры с
/// дефолтами — компиляция текущего корня (`MoreScreen()`) и превью;
/// реальные биндинги задаёт RootView.
///
/// Кнопки «Оценить приложение»/«Поделиться приложением» (flavor rustore
/// на Android) не переносятся: RuStore-ссылки Android-пакета
/// `com.myworkouts` на iOS-бандл не действуют.
struct MoreScreen: View {
    /// Видимость вкладки «Упражнения» (настройка, паритет collectAsState в RootScreen).
    var showExercisesTab = false

    /// Тогл видимости вкладки: запись в `dataStore.showExercisesTab` — за колбэком (корень).
    var onShowExercisesTabChange: (Bool) -> Void = { _ in }

    /// Переход к «Оформлению приложения» (маршрут корня).
    var onNavigateAppearance: () -> Void = {}

    /// Переход к «Данным приложения» (маршрут корня).
    var onNavigateAppData: () -> Void = {}

    /// Алерт «почтовый клиент не найден» (паритет feedback_no_email_client).
    @State private var isNoEmailClientAlertVisible = false

    /// Провайдер аналитики из environment (tap-события экрана, design D10):
    /// инъекция — `.environment(\.analyticsService)` в корне окна,
    /// Noop-дефолт накрывает превью и isolated-рендеры без инъекции.
    @Environment(\.analyticsService) private var analytics

    var body: some View {
        ScrollView {
            ZStack {
                Spacer().containerRelativeFrame([.vertical])
                VStack(spacing: 16) {
                    appearanceButtonView
                    appDataButtonView
                    exercisesTabButtonView
                    feedbackButtonView
                    githubButtonView
                    appVersionFooterView
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(String(localized: .moreTitle))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            String(localized: .feedbackNoEmailClient),
            isPresented: $isNoEmailClientAlertVisible
        ) {}
    }

    // MARK: Действия

    /// Тогл вкладки: действие логируется на тапе; value — итоговое
    /// состояние вкладки show/hide (design D10).
    private func onShowExercisesTab(show: Bool) {
        analytics.log(
            event: .UserAction(action: .TOGGLE_EXERCISES_TAB, value: show ? "show" : "hide")
        )
        onShowExercisesTabChange(show)
    }

    /// Отправляет отзыв по электронной почте (паритет sendFeedback):
    /// тап логируется, письмо уходит через почтовый клиент устройства.
    private func sendFeedback() {
        analytics.log(
            event: .UserAction(action: .SEND_FEEDBACK, value: nil)
        )
        let subject = String(localized: .feedbackSubject(appDisplayName))
        let body = String(localized: .feedbackBody(UIDevice.current.systemVersion, appVersion))
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "easy_dev991@mail.ru"
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = components.url else { return }
        UIApplication.shared.open(url) { opened in
            if !opened {
                Task { @MainActor in
                    isNoEmailClientAlertVisible = true
                }
            }
        }
    }

    /// Открывает страницу репозитория проекта в системном браузере
    /// (more-screen-github-link); при отсутствии обработчика логирует
    /// ошибку без падения (паритет openUrl).
    private func openGitHub() {
        guard let url = URL(string: "https://github.com/easydev991/Jetpack-MyWorkouts") else {
            return
        }
        UIApplication.shared.open(url) { opened in
            if !opened {
                Log.appData.error("Не удалось открыть страницу GitHub")
            }
        }
    }

    // MARK: Приватно

    private var appDisplayName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? ""
    }

    /// Версия приложения из Bundle (паритет BuildConfig.VERSION_NAME).
    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var appVersionText: String {
        String(localized: .appVersion(appVersion))
    }
}

// MARK: - Фрагменты верстки

private extension MoreScreen {
    var appearanceButtonView: some View {
        Button(
            String(localized: .appearanceTitle),
            action: onNavigateAppearance
        )
    }

    var appDataButtonView: some View {
        Button(
            String(localized: .appData),
            action: onNavigateAppData
        )
    }

    /// Кнопка видимости вкладки «Упражнения» (more-screen, design
    /// Decision 8): текст зависит от состояния.
    var exercisesTabButtonView: some View {
        Button(
            String(localized: showExercisesTab ? "more_exercises_tab_hide" : "more_exercises_tab_show")
        ) {
            onShowExercisesTab(show: !showExercisesTab)
        }
    }

    var feedbackButtonView: some View {
        Button(
            String(localized: .feedbackSend),
            action: sendFeedback
        )
    }

    var githubButtonView: some View {
        Button(
            String(localized: .githubButton),
            action: openGitHub
        )
    }

    var appVersionFooterView: some View {
        Text(appVersionText)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Ещё") {
    NavigationStack {
        MoreScreen(showExercisesTab: true)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Ещё") {
    NavigationStack {
        MoreScreen(showExercisesTab: false)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
