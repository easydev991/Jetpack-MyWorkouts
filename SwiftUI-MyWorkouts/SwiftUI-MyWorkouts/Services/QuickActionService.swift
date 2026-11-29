import Foundation
import Observation
import OSLog
import UIKit

private let quickActionLog = Logger(
    subsystem: "com.oleg991.SwiftUI-MyWorkouts",
    category: "QuickAction"
)

/// Сервис доставки запроса «Добавить тренировку» из quick action
/// лаунчера (паритет ShortcutLaunchEffect Android; структура — эталон
/// SwiftUI-Days). Без синглтона: единственный инстанс владеет
/// `AppDelegate` (система создаёт делегат в одном экземпляре до
/// построения SwiftUI-графа), в SwiftUI доставляется
/// environment-инъекцией из корня окна.
@MainActor
@Observable
final class QuickActionService {
    /// Монотонный счётчик запросов: подписчики всегда видят факт запроса.
    private(set) var requestCount = 0
    /// Запрос ещё не потреблён.
    private var isPending = false

    func requestAddWorkout() {
        requestCount += 1
        isPending = true
    }

    /// Возвращает true ровно один раз на каждый запрос.
    func consumeAddWorkoutRequest() -> Bool {
        guard isPending else { return false }
        isPending = false
        return true
    }

    /// Единственная точка маппинга системного shortcut в доменное действие.
    /// Возвращает true, если событие распознано и обработано.
    @discardableResult
    func handle(_ shortcutItem: UIApplicationShortcutItem?) -> Bool {
        let handled = shortcutItem.flatMap { QuickActionType(shortcutType: $0.type) } != nil
        quickActionLog.debug("handle: type = \(shortcutItem?.type ?? "nil", privacy: .public), распознан = \(handled, privacy: .public)")
        #if DEBUG
        QuickActionDebugLog.append("handle: type = \(shortcutItem?.type ?? "nil"), распознан = \(handled)")
        #endif
        guard let shortcutItem, let type = QuickActionType(shortcutType: shortcutItem.type) else { return false }
        switch type {
        case .addWorkout:
            requestAddWorkout()
            quickActionLog.debug("handle: запрос зафиксирован, requestCount = \(self.requestCount, privacy: .public)")
            return true
        }
    }
}
