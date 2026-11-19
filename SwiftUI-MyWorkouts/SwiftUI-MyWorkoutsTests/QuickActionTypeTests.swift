import Foundation
@testable import SwiftUI_MyWorkouts
import Testing

@Suite("Тесты QuickActionType")
struct QuickActionTypeTests {
    @Test("Известный тип shortcut-а маппится в addWorkout")
    func knownShortcutTypeMapsToAddWorkout() throws {
        let type = try #require(QuickActionType(shortcutType: "com.oleg991.SwiftUI-MyWorkouts.addWorkout"))
        #expect(type == .addWorkout)
    }

    @Test("Идентификатор типа shortcut-а закреплён")
    func addWorkoutIdentifierIsStable() {
        #expect(QuickActionType.addWorkoutIdentifier == "com.oleg991.SwiftUI-MyWorkouts.addWorkout")
    }

    @Test("Статический shortcut в Info.plist использует закреплённый идентификатор типа")
    func staticShortcutTypeMatchesPlist() throws {
        let shortcutItems = try #require(
            Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems") as? [[String: Any]]
        )
        let shortcut = try #require(shortcutItems.first)
        let type = try #require(shortcut["UIApplicationShortcutItemType"] as? String)
        #expect(type == QuickActionType.addWorkoutIdentifier)
    }

    @Test("Неизвестный тип shortcut-а отбрасывается", arguments: [
        "",
        "addWorkout",
        "com.oleg991.SwiftUI-MyWorkouts.unknown"
    ])
    func unknownShortcutTypeIsDiscarded(shortcutType: String) {
        #expect(QuickActionType(shortcutType: shortcutType) == nil)
    }
}
