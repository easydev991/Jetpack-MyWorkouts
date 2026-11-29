import OSLog
import UIKit

/// Диагностика канала доставки quick action (холодный configurationForConnecting /
/// тёплый performActionFor — единственные входы системного события).
private let quickActionLog = Logger(
    subsystem: "com.oleg991.SwiftUI-MyWorkouts",
    category: "QuickAction"
)

/// Тёплая доставка quick action из подключённой сцены (tasks.md 9.3):
/// AppDelegateSceneDelegate постит событие, AppDelegate пересылает его
/// сервису-владельцу. Прямой каст `UIApplication.shared.delegate as? AppDelegate`
/// в сцене возвращал nil (лог 20.11: «warm performActionFor» без «handle:»),
/// notification — канал без зависимости от идентичности делегата.
extension Notification.Name {
    static let quickActionPerformed = Notification.Name(
        "com.oleg991.SwiftUI-MyWorkouts.quickActionPerformed"
    )
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Владелец сервиса quick action: делегат создаётся системой в
    /// единственном экземпляре до первой отрисовки — cold-launch событие
    /// уже в нём к моменту построения SwiftUI-графа; в SwiftUI сервис
    /// доставляется environment-инъекцией из корня окна.
    let quickActionService = QuickActionService()

    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Система хранит динамические quick actions предыдущих версий после
        // обновления приложения — очищаем, чтобы они не дублировали статический.
        UIApplication.shared.shortcutItems = []
        // Тёплая доставка из сцены (см. Notification.Name.quickActionPerformed):
        // performActionFor гарантированно на main-потоке — assumeIsolated.
        NotificationCenter.default.addObserver(
            forName: .quickActionPerformed,
            object: nil,
            queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let item = note.userInfo?["shortcutItem"] as? UIApplicationShortcutItem else {
                    return
                }
                #if DEBUG
                QuickActionDebugLog.append("warm пересылка notification → сервис")
                #endif
                _ = self?.quickActionService.handle(item)
            }
        }
        return true
    }

    func application(
        _: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        // Cold launch: событие приходит в options ещё до подключения сцены.
        quickActionLog.debug("cold: configurationForConnecting, shortcutItem = \(options.shortcutItem?.type ?? "nil", privacy: .public)")
        #if DEBUG
        QuickActionDebugLog.append("cold configurationForConnecting: \(options.shortcutItem?.type ?? "nil")")
        #endif
        quickActionService.handle(options.shortcutItem)

        let configuration = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = AppDelegateSceneDelegate.self
        }
        return configuration
    }
}
