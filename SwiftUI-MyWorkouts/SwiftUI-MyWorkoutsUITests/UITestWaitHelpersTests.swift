import OSLog
import XCTest

/// Мета-тест хелперов ожиданий (`XCUIElement+Waiting.swift`): хелперы
/// заменили системные ожидания XCUITest с их секундным полом до первой
/// проверки. Проверяет, что ожидания быстрые и честные: не
/// «всегда true», возвращают `false` не раньше таймаута и замечают
/// появление/исчезновение элемента после жеста. Один запуск приложения
/// на все кейсы; длительности — в лог: по ним заметна смена поведения
/// XCUITest между версиями Xcode.
final class UITestWaitHelpersTests: XCTestCase {
    /// Отдельный канал тест-таргета: `Log` приложения недоступен
    /// (UITests не импортируют app-модуль).
    private let metaLog = Logger(subsystem: "com.oleg991.SwiftUI-MyWorkouts", category: "UiTestMeta")

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testWaitHelpersAreFastAndHonest() {
        let app = XCUIApplication()
        app.launchArguments += ["-uiTest", "-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()

        // Существующий элемент: 10 ожиданий подряд, медиана ≤ 0,5 с
        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "Главный экран не открылся: FAB не найден")
        var durations: [TimeInterval] = []
        for _ in 0 ..< 10 {
            let (found, seconds) = timed { fab.waitUntilExists(timeout: 5) }
            XCTAssertTrue(found, "Ожидание существующего элемента вернуло false")
            durations.append(seconds)
        }
        let median = durations.sorted()[durations.count / 2]
        metaLog
            .info(
                "Мета-тест ожиданий: существующий элемент — медиана \(median, format: .fixed(precision: 2), privacy: .public) с, максимум \(durations.max() ?? 0, format: .fixed(precision: 2), privacy: .public) с"
            )
        XCTAssertLessThanOrEqual(median, 0.5, "Медиана ожидания существующего элемента \(median) с > 0,5 с")

        // Появление после тапа по вкладке
        let moreNavBar = app.navigationBars["Ещё"]
        app.tabBarButton("Ещё").tap()
        let (appeared, appearedSeconds) = timed { moreNavBar.waitUntilExists(timeout: 5) }
        metaLog
            .info(
                "Мета-тест ожиданий: появление после тапа по вкладке — \(appearedSeconds, format: .fixed(precision: 2), privacy: .public) с"
            )
        XCTAssertTrue(appeared, "Экран «Ещё» не появился после тапа по вкладке")

        // Отсутствующий элемент: false не раньше таймаута
        let absent = app.staticTexts["мета-тест-ожиданий-нет-такого-элемента"]
        let (notFound, absentSeconds) = timed { absent.waitUntilExists(timeout: 1) }
        metaLog
            .info(
                "Мета-тест ожиданий: отсутствующий элемент (timeout 1) — \(absentSeconds, format: .fixed(precision: 2), privacy: .public) с"
            )
        XCTAssertFalse(notFound, "Ожидание отсутствующего элемента вернуло true")
        XCTAssertGreaterThanOrEqual(absentSeconds, 0.9, "Ожидание отсутствующего элемента вернулось через \(absentSeconds) с < 0,9 с")

        // Исчезновение после ухода с вкладки
        app.tabBarButton("Тренировки").tap()
        let (gone, goneSeconds) = timed { moreNavBar.waitUntilGone(timeout: 5) }
        metaLog
            .info(
                "Мета-тест ожиданий: исчезновение после ухода с вкладки — \(goneSeconds, format: .fixed(precision: 2), privacy: .public) с"
            )
        XCTAssertTrue(gone, "Экран «Ещё» не исчез после ухода с вкладки")
        XCTAssertLessThanOrEqual(goneSeconds, 1.5, "Ожидание исчезновения заняло \(goneSeconds) с > 1,5 с")
    }

    /// Замер вызова ожидания по монотонным часам: результат и длительность.
    @MainActor
    private func timed(_ wait: @MainActor () -> Bool) -> (result: Bool, seconds: TimeInterval) {
        let start = ProcessInfo.processInfo.systemUptime
        let result = wait()
        return (result, ProcessInfo.processInfo.systemUptime - start)
    }
}
