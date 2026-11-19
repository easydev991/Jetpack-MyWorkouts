import XCTest

/// Маркетплейс-скриншоты (tasks.md 10.2, паритет сценариев Android
/// `ScreenshotsTest`): последовательный флоу 1→6 одним тестом —
/// список (сид `-screenshotSeed`) → FAB → заполненная форма →
/// сохранение («Сегодня») → Обзор: Статистика/Неделя → Рекорды/За
/// подход → Активность. К сценарию 4 в БД та же совокупность данных,
/// что у Android `overviewEntries` (сид трёх дней + запись сегодня,
/// созданная в сценарии 3).
///
/// Паттерн эталона SwiftUI-Days: без skip-гварда — флоу гоняется и в
/// `make ios-test` (snapshot() вне capture-прогона PNG не сохраняет),
/// язык прогона — `Snapshot.currentLocale` из хелпера (вне capture
/// пуст → фолбэк ru + принудительная пер-апп локаль, как в смоук-тесте).
/// Лейн `screenshots` запускает только этот класс (Snapfile
/// `only_testing`). Имена снимков = имена PNG Android.
final class ScreenshotsTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScreenshotsFlow() {
        let app = XCUIApplication()
        setupSnapshot(app)
        app.launchArguments += ["-uiTest", "-screenshotSeed"]
        // Вне capture-прогона язык симулятора неизвестен (Snapshot.currentLocale
        // пуст) — фиксируем ru: и селекторы, и кадры детерминированы.
        if Snapshot.currentLocale.isEmpty {
            app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        }
        app.launch()

        // Язык подписей хрома: capture — локаль лейна (localize_simulator),
        // обычный прогон — принудительный ru (паттерн Snapshot.currentLocale
        // эталона Days)
        let isEnglish = Snapshot.currentLocale.hasPrefix("en")
        func loc(_ ru: String, _ en: String) -> String {
            isEnglish ? en : ru
        }

        // MARK: 1 — список тренировок (фикстура трёх дней)

        // Имена каталога локале-зависимы (паритет R.string Android)
        let squats = app.staticTexts[loc("Приседания", "Squats")].firstMatch
        XCTAssertTrue(squats.waitForExistence(timeout: 15), "Список не открылся: якорная запись не найдена")
        snapshot("1-workouts-list")

        // MARK: 2 — заполненная форма создания записи

        let fab = app.buttons[loc("Добавить тренировку", "Add workout")].firstMatch
        XCTAssertTrue(fab.waitForExistence(timeout: 5), "FAB не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars[loc("Новая запись", "New entry")].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        // Упражнение «Отжимания» (точное совпадение — не путается
        // с «Отжимания на брусьях»/«на коленях», паритет Android)
        let exerciseMenu = app.buttons.containing(
            NSPredicate(format: "label CONTAINS %@", loc("Выберите упражнение", "Select an exercise"))
        ).firstMatch
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        let pushups = app.buttons[loc("Отжимания", "Push-ups")].firstMatch
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение не найдено в меню")
        pushups.tap()

        // Повторы 12, вес 5, комментарий (Подходы/дата — дефолты, паритет)
        let repsField = app.textFields[loc("Повторы (обязательно)", "Reps (mandatory)")].firstMatch
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» не найдено")
        typeInto(repsField, text: "12", in: app)

        let weightField = app.textFields[loc("Доп. вес (кг)", "Extra weight (kg)")].firstMatch
        XCTAssertTrue(weightField.waitForExistence(timeout: 5), "Поле «Доп. вес» не найдено")
        typeInto(weightField, text: "5", in: app)

        let comment = loc("пробую с утяжелением", "trying it weighted")
        let commentField = app.textFields[loc("Комментарий", "Comment")].firstMatch
        XCTAssertTrue(commentField.waitForExistence(timeout: 5), "Поле «Комментарий» не найдено")
        typeInto(commentField, text: comment, in: app, dismissAfter: false)

        // Доскролливаем комментарий в кадр и гасим IME (паритет hideIme
        // Android: кадр формы — без клавиатуры). Реворк форм (13.4):
        // комментарий многострочный — Return вставляет перенос и фокус
        // не снимает, поэтому primary — перевод фокуса на соседнее
        // однострочное поле (numberPad: Return = готово), фолбэк —
        // интерактивный dismiss свайпом контента (List/Form, iOS 16+)
        bringIntoView(commentField, in: app)
        if weightField.isHittable {
            weightField.tap()
            dismissKeyboard(in: app)
        }
        if app.keyboards.count > 0 {
            app.swipeUp(velocity: .slow)
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 2)
        }
        if app.keyboards.count > 0 {
            dismissKeyboard(in: app)
        }
        bringIntoView(commentField, in: app)
        XCTAssertEqual(app.keyboards.count, 0, "Клавиатура в кадре формы")
        snapshot("2-create-new-entry")

        // MARK: 3 — сохранение: главный список, запись в группе «Сегодня»

        let save = app.buttons[loc("Сохранить", "Save")].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка «Сохранить» не найдена")
        save.tap()
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "После сохранения не вернулись на главный")
        let savedComment = app.staticTexts[comment].firstMatch
        XCTAssertTrue(savedComment.waitForExistence(timeout: 5), "Новая запись не найдена в списке")
        snapshot("3-new-entry-saved")

        // MARK: 4 — Обзор → Статистика, период «Неделя»

        let openOverview = app.buttons[loc("Открыть обзор", "Open overview")].firstMatch
        XCTAssertTrue(openOverview.waitForExistence(timeout: 5), "Кнопка Обзора (donut) не найдена")
        openOverview.tap()
        XCTAssertTrue(
            app.navigationBars[loc("Обзор", "Overview")].waitForExistence(timeout: 5),
            "Обзор не открылся"
        )

        let statsTab = app.segmentedControls.buttons[loc("Статистика", "Stats")].firstMatch
        XCTAssertTrue(statsTab.waitForExistence(timeout: 10), "Вкладка «Статистика» не найдена")
        statsTab.tap()

        let weekPeriod = app.segmentedControls.buttons[loc("Неделя", "Week")].firstMatch
        XCTAssertTrue(weekPeriod.waitForExistence(timeout: 15), "Период «Неделя» не найден")
        weekPeriod.tap()

        // Непустое состояние (паритет assertDoesNotExist Android)
        let statsEmpty = app.staticTexts[
            loc("Нет тренировок за выбранный период", "No workouts for the selected period")
        ].firstMatch
        _ = statsEmpty.waitForNonExistence(timeout: 5)
        snapshot("4-week-stats")

        // MARK: 5 — Рекорды, режим «За подход» (дефолт, не трогаем)

        let recordsTab = app.segmentedControls.buttons[loc("Рекорды", "Records")].firstMatch
        XCTAssertTrue(recordsTab.waitForExistence(timeout: 10), "Вкладка «Рекорды» не найдена")
        recordsTab.tap()
        let recordsEmpty = app.staticTexts[loc("Нет тренировок", "No workouts")].firstMatch
        _ = recordsEmpty.waitForNonExistence(timeout: 5)
        snapshot("5-records-per-set")

        // MARK: 6 — Активность (период «Месяц» — дефолт)

        let activityTab = app.segmentedControls.buttons[loc("Активность", "Activity")].firstMatch
        XCTAssertTrue(activityTab.waitForExistence(timeout: 10), "Вкладка «Активность» не найдена")
        activityTab.tap()
        let legend = app.staticTexts[loc("Меньше", "Less")].firstMatch
        XCTAssertTrue(legend.waitForExistence(timeout: 15), "Легенда хитмапа не найдена")
        snapshot("6-activity-screen")
    }

    /// Ввод текста с координатным фолбэком фокуса (gotcha iPad: см.
    /// tapAndType смоук-теста) и снятием клавиатуры. Фокус — по поднятой
    /// клавиатуре (public API вместо KVC-ключа «hasKeyboardFocus»):
    /// typeInto глушит клавиатуру после ввода, автофокуса в формах нет —
    /// состояние «клавиатура поднята, фокус не здесь» на входе недостижимо.
    /// dismissAfter=false для многострочных полей (Return там вставляет
    /// перенос — гасить IME нужно переводом фокуса на однострочное поле).
    @MainActor
    private func typeInto(
        _ field: XCUIElement,
        text: String,
        in app: XCUIApplication,
        dismissAfter: Bool = true
    ) {
        field.tap()
        if app.keyboards.count == 0 {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        field.typeText(text)
        if dismissAfter {
            dismissKeyboard(in: app)
        }
    }

    /// Снятие клавиатуры. Тап по навбару НЕ снимает: SwiftUI не resign'ит
    /// фокус по тапу вне поля (не UIKit). Return в сфокусированное поле
    /// (XCUITest "\n" = нажатие return, символ не вставляется; в
    /// однострочном TextField завершает ввод). Фолбэк — тап по return-
    /// клавише в экранных координатах: frame клавиатуры при выключенных
    /// анимациях бывает пуст (свайп/элементные координаты по нему бросают
    /// «visible frame is empty»), экранные — не зависят.
    @MainActor
    private func dismissKeyboard(in app: XCUIApplication) {
        var attempts = 0
        while app.keyboards.count > 0, attempts < 3 {
            attempts += 1
            app.typeText("\n")
            if app.keyboards.count > 0 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.93)).tap()
            }
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 2)
        }
    }

    /// Прокрутка вниз до появления элемента в кадре (ограниченный цикл —
    /// защита от бесконечного свайпа на коротких формах).
    @MainActor
    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !element.isHittable, attempts < 6 {
            app.swipeUp(velocity: .fast)
            attempts += 1
        }
    }
}
