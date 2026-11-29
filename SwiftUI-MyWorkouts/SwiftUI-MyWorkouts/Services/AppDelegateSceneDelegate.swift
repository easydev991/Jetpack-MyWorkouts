import OSLog
import UIKit

/// Делегат сцены: принимает quick action, пришедшие в уже подключённую
/// сцену (warm launch). Сервис достижим только через
/// `UIApplication.shared.delegate as? AppDelegate` — каст в сцене
/// возвращал nil (лог 20.11: «warm performActionFor» без «handle:»),
/// поэтому доставка — notification: AppDelegate пересылает событие
/// сервису-владельцу.
@MainActor
final class AppDelegateSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem
    ) async -> Bool {
        Logger(subsystem: "com.oleg991.SwiftUI-MyWorkouts", category: "QuickAction")
            .debug("warm: performActionFor, type = \(shortcutItem.type, privacy: .public)")
        #if DEBUG
        QuickActionDebugLog
            .append(
                "warm performActionFor: \(shortcutItem.type), делегат приложения = \(String(describing: type(of: UIApplication.shared.delegate)))"
            )
        #endif
        NotificationCenter.default.post(
            name: .quickActionPerformed,
            object: nil,
            userInfo: ["shortcutItem": shortcutItem]
        )
        return true
    }
}
