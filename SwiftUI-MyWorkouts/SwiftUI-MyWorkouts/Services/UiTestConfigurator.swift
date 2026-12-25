#if DEBUG
import OSLog
import SharedKit
import UIKit

/// Конфигурация приложения для UI-тестов и скриншот-прогона: включается
/// launch-аргументом `-uiTest` (tasks.md 4.3/7.5, design D6). Отключает
/// UIView-анимации и ускоряет CA-часы окон ×100: глобальный UIView-флаг
/// не действует на Core Animation-переходы (NavigationStack, алерты,
/// клавиатура) — без ускорения XCUITest ждёт quiescence после каждого
/// взаимодействия и тапает «в середине анимации».
enum UiTestConfigurator {
    /// Launch-аргумент включения UITest-режима.
    static let launchArg = "-uiTest"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArg)
    }

    /// Только с main-потока: внутри трогаются окна и CA-часы.
    @MainActor
    static func configureIfNeeded() {
        guard isEnabled else { return }
        resetDatabaseIfNeeded()
        disableAnimations()
    }

    /// Сброс БД перед прогоном UI-тестов: каталог упражнений растёт с
    /// каждым прогоном (тесты создают uitest-ex-*), SwiftUI Menu на iOS 27
    /// виртуализует опции — раздутый каталог выталкивает стандартные
    /// упражнения (Push-ups и др.) из accessibility-окна меню, и тесты
    /// перестают их находить. `deleteAllData` ядра очищает все таблицы;
    /// prepopulate при первом создании БД вернул 13 стандартных — они
    /// остаются на месте (удаление только содержимого, схема не трогается).
    /// Ожидание завершения — семафор: App.init и так блокирует запуск до
    /// отдачи UI; сбой сброса не фатален (тесты толерантны к мусору, а
    /// полный suite начинается с чистой установки).
    private static func resetDatabaseIfNeeded() {
        // Реальный корень процесса: хук ставится в App.init до
        // configureIfNeeded(). Второй AppDependencies здесь создал бы
        // второе Room-соединение к тому же файлу БД — инвалидация Room
        // локальна для соединения, и очистка не дошла бы до настоящего
        // репозитория приложения (потенциальный flaky UI-тестов).
        guard let repository = SwiftUI_MyWorkoutsApp.dependenciesForTesting?.repository else {
            Log.uiTest.error("хук dependenciesForTesting не установлен — сброс БД пропущен")
            return
        }
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            _ = await withCheckedContinuation { (continuation: CheckedContinuation<Any?, Never>) in
                repository.deleteAllData(completionHandler: { result, _ in
                    continuation.resume(returning: result)
                })
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 5)
    }

    /// Подписка одна на процесс (configureIfNeeded вызывается один раз
    /// из App.init); блок ничего не захватывает — observer живёт весь
    /// процесс намеренно: покрывает окна, созданные позже.
    @MainActor
    private static func disableAnimations() {
        UIView.setAnimationsEnabled(false)

        NotificationCenter.default.addObserver(
            forName: UIWindow.didBecomeVisibleNotification,
            object: nil,
            // nil — синхронная доставка на потоке-отправителе (main)
            queue: nil
        ) { notification in
            (notification.object as? UIWindow)?.layer.speed = 100
        }

        // Уже созданные окна — обходом; сцены без окна отбрасываются
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.layer.speed = 100
            }
        }
    }
}
#endif
