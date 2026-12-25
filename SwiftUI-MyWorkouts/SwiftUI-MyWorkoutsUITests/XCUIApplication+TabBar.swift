import XCTest

@MainActor
extension XCUIApplication {
    /// Кнопка вкладки таб-бара: на iPad iOS 27 плавающий таб-бар
    /// (`_UIFloatingTabBarItemCell`) не матчится запросом `app.tabBars`
    /// (automation type mismatch: legacy Button vs modern Cell) — фолбэк
    /// на поиск кнопки по всему дереву приложения. На iPhone обычный
    /// таб-бар находится запросом `app.tabBars` как раньше.
    func tabBarButton(_ title: String) -> XCUIElement {
        let tabBarItem = tabBars.buttons[title]
        return tabBarItem.exists ? tabBarItem : buttons[title].firstMatch
    }
}
