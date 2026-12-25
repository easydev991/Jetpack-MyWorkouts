import XCTest

extension XCUIElement {
    /// Шаг опроса: чаще — дороже снимки a11y-дерева, реже — дольше реакция.
    private static let pollInterval: TimeInterval = 0.1

    /// Ожидает появления элемента: `true` — элемент появился, `false` —
    /// истёк таймаут.
    ///
    /// Вместо `waitForExistence(timeout:)`: у XCUITest-ожидания пол ~1 с до
    /// первой проверки, а условие почти всегда выполнено уже на первом
    /// опросе. Ожидание XCTWaiter по предикату `exists` не быстрее —
    /// возвращается через ~1,1 с, поэтому опрос явный.
    @MainActor
    func waitUntilExists(timeout: TimeInterval) -> Bool {
        wait(timeout: timeout) { exists }
    }

    /// Ожидает исчезновения элемента: `true` — элемент исчез (или его уже
    /// не было), `false` — истёк таймаут. Вместо `waitForNonExistence(timeout:)`.
    @MainActor
    func waitUntilGone(timeout: TimeInterval) -> Bool {
        wait(timeout: timeout) { !exists }
    }

    /// Опрос условия до таймаута: первая проверка сразу, дальше через
    /// [pollInterval]; пауза — на run loop, чтобы проверки шли по главному потоку.
    @MainActor
    private func wait(timeout: TimeInterval, until condition: @MainActor () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        var satisfied = condition()
        while !satisfied, Date() < deadline {
            RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(Self.pollInterval)))
            satisfied = condition()
        }
        return satisfied
    }
}
