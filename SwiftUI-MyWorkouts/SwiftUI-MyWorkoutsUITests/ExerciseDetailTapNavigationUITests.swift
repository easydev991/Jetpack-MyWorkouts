import XCTest

/// UI-тест навигации деталей упражнения (change exercise-detail-screen,
/// tasks.md 3.4/3.5): тап по строке каталога открывает экран просмотра
/// («Упражнение»); у стандартного упражнения тулбар без кнопок
/// («Изменить»/«Удалить» — только кастомному); после возврата свайпы
/// строки живы (раскрывается свайп-кнопка).
final class ExerciseDetailTapNavigationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTapRowOpensExerciseDetailAndSwipesStayAlive() {
        let app = XCUIApplication()
        app.launchArguments.append("-uiTest")
        app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launch()

        // Вкладка «Упражнения» по умолчанию скрыта (showExercisesTab,
        // дефолт false, паритет enableExercisesTabIfHidden секции 6):
        // «Ещё» → тогл «Показать вкладку "Упражнения"».
        if !app.tabBars.buttons["Упражнения"].waitForExistence(timeout: 2),
           !app.buttons["Упражнения"].firstMatch.waitForExistence(timeout: 1) {
            let moreTab = app.tabBars.buttons["Ещё"].firstMatch.exists
                ? app.tabBars.buttons["Ещё"].firstMatch
                : app.buttons["Ещё"].firstMatch
            moreTab.tap()
            let showToggle = app.buttons.containing(
                NSPredicate(format: "label CONTAINS %@", "Показать вкладку")
            ).firstMatch
            XCTAssertTrue(showToggle.waitForExistence(timeout: 5), "Тогл видимости вкладки упражнений не найден на экране «Ещё»")
            showToggle.tap()
        }

        let tab = app.tabBars.buttons["Упражнения"].exists
            ? app.tabBars.buttons["Упражнения"]
            : app.buttons["Упражнения"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "Корень не открылся")
        tab.tap()

        // Строка стандартного упражнения из prepopulate-набора
        // («Отжимания на коленях» — уникальный лейбл, не путается с
        // «Отжимания»/«Отжимания на брусьях»)
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Отжимания на коленях")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Каталог упражнений не открылся")

        // Тап по строке — экран просмотра
        row.tap()
        XCTAssertTrue(
            app.navigationBars["Упражнение"].waitForExistence(timeout: 5),
            "Экран деталей упражнения не открылся"
        )

        // Стандартное упражнение — тулбар без кнопок (a11y-подписи
        // entry_list_menu_edit/entry_list_menu_delete)
        XCTAssertFalse(
            app.buttons["Изменить"].exists,
            "У стандартного упражнения не должно быть кнопки «Изменить»"
        )
        XCTAssertFalse(
            app.buttons["Удалить"].exists,
            "У стандартного упражнения не должно быть кнопки «Удалить»"
        )

        // Возврат системной back-кнопкой — свайпы строки живы
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Возврат в каталог не произошёл")
        let swipeAlive = revealSwipe(row, expecting: "editButton", in: app) != nil
            || revealSwipe(row, expecting: "archiveButton", edge: .leading, in: app) != nil
        XCTAssertTrue(swipeAlive, "Свайпы строки каталога перестали работать")
    }

    /// Ребро свайпа строки: trailing — жест влево, leading — вправо
    /// (паритет хелпера секции 5).
    private enum SwipeEdge {
        case trailing
        case leading
    }

    /// Раскрывает свайп-действия строки до 4 попыток (XCUITest-swipe
    /// может не раскрыть кнопки с первого раза — gotcha design D3
    /// list-swipe-actions; allowsFullSwipe: false — повтор безопасен).
    /// nil — кнопка так и не появилась.
    @MainActor
    private func revealSwipe(
        _ row: XCUIElement,
        expecting identifier: String,
        edge: SwipeEdge = .trailing,
        in app: XCUIApplication
    ) -> XCUIElement? {
        let button = app.buttons[identifier].firstMatch
        for _ in 0 ..< 4 {
            if button.exists {
                return button
            }
            switch edge {
            case .trailing:
                row.swipeLeft()
            case .leading:
                row.swipeRight()
            }
            _ = button.waitForExistence(timeout: 1)
        }
        return button.exists ? button : nil
    }
}
