import UIKit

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
