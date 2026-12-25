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
        if !app.tabBars.buttons["Упражнения"].waitUntilExists(timeout: 2),
           !app.buttons["Упражнения"].firstMatch.waitUntilExists(timeout: 1) {
            let moreTab = app.tabBars.buttons["Ещё"].firstMatch.exists
                ? app.tabBars.buttons["Ещё"].firstMatch
                : app.buttons["Ещё"].firstMatch
            moreTab.tap()
            let showToggle = app.buttons.containing(
                NSPredicate(format: "label CONTAINS %@", "Показать вкладку")
            ).firstMatch
            XCTAssertTrue(showToggle.waitUntilExists(timeout: 5), "Тогл видимости вкладки упражнений не найден на экране «Ещё»")
            showToggle.tap()
        }

        let tab = app.tabBarButton("Упражнения")
        XCTAssertTrue(tab.waitUntilExists(timeout: 10), "Корень не открылся")
        tab.tap()

        // Строка стандартного упражнения из prepopulate-набора
        // («Отжимания на коленях» — уникальный лейбл, не путается с
        // «Отжимания»/«Отжимания на брусьях»)
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "Отжимания на коленях")
        ).firstMatch
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Каталог упражнений не открылся")

        // Тап по строке — экран просмотра
        row.tap()
        XCTAssertTrue(
            app.navigationBars["Упражнение"].waitUntilExists(timeout: 5),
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
        XCTAssertTrue(row.waitUntilExists(timeout: 5), "Возврат в каталог не произошёл")
        let swipeAlive = row.revealSwipe(edge: .trailing, expecting: "editButton", in: app) != nil
            || row.revealSwipe(edge: .leading, expecting: "archiveButton", in: app) != nil
        XCTAssertTrue(swipeAlive, "Свайпы строки каталога перестали работать")
    }
}
