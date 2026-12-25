import XCTest

extension XCUIElement {
    /// Ребро свайпа строки.
    enum SwipeEdge {
        /// Trailing — действия справа (жест влево).
        case trailing
        /// Leading — действия слева (жест вправо).
        case leading
    }

    /// Раскрывает свайп-действия строки и возвращает кнопку с
    /// [identifier]: XCUITest-swipe может не раскрыть кнопки с первого
    /// раза (velocity, gotcha design D3) — до 4 попыток;
    /// `allowsFullSwipe: false` у всех свайпов (design D2/D3) — полный
    /// свайп действие не выполняет, повтор безопасен. nil — кнопка так
    /// и не появилась (вызывающий тест сообщает свою причину;
    /// continueAfterFailure = false останавливает прогон).
    @MainActor
    @discardableResult
    func revealSwipe(edge: SwipeEdge, expecting identifier: String, in app: XCUIApplication) -> XCUIElement? {
        let button = app.buttons[identifier].firstMatch
        for _ in 0 ..< 4 {
            if button.exists {
                return button
            }
            switch edge {
            case .trailing:
                swipeLeft()
            case .leading:
                swipeRight()
            }
            _ = button.waitUntilExists(timeout: 1)
        }
        return button.exists ? button : nil
    }
}
