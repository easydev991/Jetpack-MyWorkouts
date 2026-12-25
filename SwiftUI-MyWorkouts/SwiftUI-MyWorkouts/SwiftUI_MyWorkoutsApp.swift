import FirebaseCore
import SwiftUI

@main
struct SwiftUI_MyWorkoutsApp: App {
    /// Composition root процесса (ios-convert tasks.md 2.3, design D2):
    /// сборка зависимостей над SharedKit по образцу Android
    /// `MyWorkoutsApplication` — по одному инстансу БД/DataStore/репозитория
    /// на процесс. Единственная инициализация [AppDependencies]: потребители
    /// получают зависимости через environment (`.environment(dependencies)`)
    /// и init-параметры — глобальных ссылок на корень продакшн-код не читает.
    private let dependencies = AppDependencies()

    /// Делегат приложения — владелец `QuickActionService`: принимает
    /// cold-launch quick action в `configurationForConnecting` (до
    /// построения SwiftUI-графа) и настраивает сцену для warm-событий
    /// (tasks.md 9.2).
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    #if DEBUG
    /// Инстанс корня app-хоста для unit-тестов — write-once ссылка,
    /// устанавливается единственный раз из composition root'а. Нужна
    /// интеграционному тесту сброса счётчиков review (`AppDataViewModelTests`):
    /// реальный `ReviewCountersDataStore` из Swift на temp-файле не собрать
    /// (`PreferenceDataStoreFactory` не экспортирована в SharedKit), а второй
    /// инстанс `AppDependencies` в процессе невозможен — DataStore бросает
    /// `IllegalStateException` на второй create для того же файла. Продакшн-
    /// код и превью ссылку не читают: превью создают собственные инстансы.
    static var dependenciesForTesting: AppDependencies?
    #endif

    init() {
        #if DEBUG
        Self.dependenciesForTesting = dependencies
        #endif
        // Firebase-конфигурация один раз до прогрева (tasks.md 3.3, паритет
        // FirebaseApp.configure() в Android-приложении и эталоне Days):
        // GoogleService-Info.plist лежит в папке исходников — folder-sync
        // включает его в бандл (в репо не хранится — .gitignore). Без плиста
        // configure() бросает NSException — на новой машине файл нужно
        // скачать из Firebase-консоли ДО первого запуска (паритет Days).
        // Preview-агент Xcode исключён: SDK (Crashlytics/Analytics) в среде
        // превью крэшит процесс на старте — телеметрия в превью не нужна.
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" {
            FirebaseApp.configure()
        }
        // Прогрев: БД открывается при первом старте (prepopulate стандартного
        // набора), файлы DataStore создаются — верификация tasks.md 2.3
        // (workout_database/*.preferences_pb в NSDocumentDirectory).
        dependencies.warmUp()
        // UI-тесты/скриншот-прогон: глушение анимаций по launch-аргументу
        // (tasks.md 4.3/7.5, design D6); сид demo-данных — строго ПОСЛЕ
        // сброса -uiTest (importData поверх восстановленного каталога,
        // tasks.md 10.1). Ограда обязательна: оба типа целиком #if DEBUG,
        // в Release-конфигурации символы не существуют
        #if DEBUG
        UiTestConfigurator.configureIfNeeded()
        ScreenshotDataSeeder.seedIfNeeded()
        UiTestSeeder.seedIfNeeded()
        // Симуляция холодной доставки quick action: requestCount > 0 ДО
        // первого рендера корня — тот же вызов, что делает
        // configurationForConnecting на реальном холодном старте
        // (UI-тест testColdQuickActionOpensCreateForm)
        if ProcessInfo.processInfo.arguments.contains("-simulateColdQuickAction") {
            appDelegate.quickActionService.handle(
                UIApplicationShortcutItem(
                    type: QuickActionType.addWorkoutIdentifier,
                    localizedTitle: "Add workout",
                    localizedSubtitle: nil,
                    icon: nil,
                    userInfo: nil
                )
            )
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            // Тело приложения — корневая навигация (tasks.md 4.2): TabView
            // 3 табов + NavigationStack с enum-паритетом маршрутов Screen.kt
            // (бывшая обёртка ContentView.swift, удалена как чистое
            // делегирование). Зависимости композиционного корня —
            // environment-DI: экраны читают их через
            // `@Environment(AppDependencies.self)`. Провайдер аналитики —
            // отдельный environment-ключ для tap-событий view-слоя
            // (`@Environment(\.analyticsService)`, design D10): без инъекции
            // в корне окна экраны молча получают Noop-дефолт и release-
            // события экранов теряются.
            RootView(dependencies: dependencies)
                .environment(dependencies)
                .environment(appDelegate.quickActionService)
                .environment(\.analyticsService, dependencies.analyticsProvider)
        }
    }
}
