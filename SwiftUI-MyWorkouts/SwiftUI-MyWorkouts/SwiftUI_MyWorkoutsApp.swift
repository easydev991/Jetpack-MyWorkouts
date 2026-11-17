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
        // FirebaseApp.configure() в Android-приложении): GoogleService-Info.plist
        // из bundle (в репо не хранится — .gitignore). Без плиста configure()
        // бросает NSException — свежий клон не должен падать на старте:
        // в debug телеметрия всё равно Noop, в release плист ставится
        // вместе с подписью.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        // Прогрев: БД открывается при первом старте (prepopulate стандартного
        // набора), файлы DataStore создаются — верификация tasks.md 2.3
        // (workout_database/*.preferences_pb в NSDocumentDirectory).
        dependencies.warmUp()
        // UI-тесты/скриншот-прогон: глушение анимаций по launch-аргументу
        // (tasks.md 4.3/7.5, design D6)
        UiTestConfigurator.configureIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            // Тело приложения — корневая навигация (tasks.md 4.2): TabView
            // 3 табов + NavigationStack с enum-паритетом маршрутов Screen.kt
            // (бывшая обёртка ContentView.swift, удалена как чистое
            // делегирование). Зависимости композиционного корня —
            // environment-DI: экраны читают их через
            // `@Environment(AppDependencies.self)`.
            RootView(dependencies: dependencies)
                .environment(dependencies)
        }
    }
}
