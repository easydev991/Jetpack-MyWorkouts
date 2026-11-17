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
    var showExercisesTab: Bool = false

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
                    appearanceButton
                    appDataButton
                    exercisesTabButton
                    feedbackButton
                    githubButton
                    appVersionFooter
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(NSLocalizedString("more_title", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            NSLocalizedString("feedback_no_email_client", comment: ""),
            isPresented: $isNoEmailClientAlertVisible
        ) {}
    }

    // MARK: Элементы

    private var appearanceButton: some View {
        Button(
            NSLocalizedString("appearance_title", comment: ""),
            action: onNavigateAppearance
        )
    }

    private var appDataButton: some View {
        Button(
            NSLocalizedString("app_data", comment: ""),
            action: onNavigateAppData
        )
    }

    /// Кнопка видимости вкладки «Упражнения» (more-screen, design
    /// Decision 8): текст зависит от состояния.
    private var exercisesTabButton: some View {
        Button(
            NSLocalizedString(
                showExercisesTab ? "more_exercises_tab_hide" : "more_exercises_tab_show",
                comment: ""
            )
        ) {
            onShowExercisesTab(show: !showExercisesTab)
        }
    }

    private var feedbackButton: some View {
        Button(
            NSLocalizedString("feedback_send", comment: ""),
            action: sendFeedback
        )
    }

    private var githubButton: some View {
        Button(
            NSLocalizedString("github_button", comment: ""),
            action: openGitHub
        )
    }

    private var appVersionFooter: some View {
        Text(appVersionText)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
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
        let subject = String(
            format: NSLocalizedString("feedback_subject", comment: ""),
            appDisplayName
        )
        let body = String(
            format: NSLocalizedString("feedback_body", comment: ""),
            UIDevice.current.systemVersion,
            appVersion
        )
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
                NSLog("MoreScreen: Не удалось открыть страницу GitHub")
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
        String(
            format: NSLocalizedString("app_version", comment: ""),
            appVersion
        )
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Ещё — светлая") {
    NavigationStack {
        MoreScreen(showExercisesTab: true)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Ещё — тёмная") {
    NavigationStack {
        MoreScreen(showExercisesTab: false)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
