@testable import SwiftUI_MyWorkouts
import Testing
import UIKit

@Suite("Тесты QuickActionService")
@MainActor
struct QuickActionServiceTests {
    private let service = QuickActionService()

    @Test("Запрос потребляется ровно один раз")
    func requestIsConsumedOnlyOnce() {
        service.requestAddWorkout()
        #expect(service.consumeAddWorkoutRequest())
        #expect(!service.consumeAddWorkoutRequest())
    }

    @Test("Новый запрос снова становится потребляемым")
    func newRequestIsConsumableAgain() {
        service.requestAddWorkout()
        #expect(service.consumeAddWorkoutRequest())
        service.requestAddWorkout()
        #expect(service.consumeAddWorkoutRequest())
    }

    @Test("Без запроса consume возвращает false")
    func consumeWithoutRequestReturnsFalse() {
        #expect(!service.consumeAddWorkoutRequest())
    }

    @Test("Счётчик запросов растёт монотонно")
    func requestCountGrowsMonotonically() {
        let initialCount = service.requestCount
        service.requestAddWorkout()
        service.requestAddWorkout()
        service.requestAddWorkout()
        #expect(service.requestCount == initialCount + 3)
    }

    @Test("Распознанный quick action создаёт запрос")
    func handleRecognizedShortcut() {
        let item = UIApplicationShortcutItem(
            type: QuickActionType.addWorkoutIdentifier,
            localizedTitle: "Add workout",
            localizedSubtitle: nil,
            icon: nil,
            userInfo: nil
        )
        #expect(service.handle(item))
        #expect(service.requestCount == 1)
        #expect(service.consumeAddWorkoutRequest())
    }

    @Test("Неизвестный quick action игнорируется")
    func handleUnknownShortcut() {
        let item = UIApplicationShortcutItem(
            type: "com.oleg991.SwiftUI-MyWorkouts.unknown",
            localizedTitle: "Unknown",
            localizedSubtitle: nil,
            icon: nil,
            userInfo: nil
        )
        #expect(!service.handle(item))
        #expect(service.requestCount == 0)
        #expect(!service.consumeAddWorkoutRequest())
    }

    @Test("Отсутствующий quick action игнорируется")
    func handleMissingShortcut() {
        #expect(!service.handle(nil))
        #expect(service.requestCount == 0)
    }
}
