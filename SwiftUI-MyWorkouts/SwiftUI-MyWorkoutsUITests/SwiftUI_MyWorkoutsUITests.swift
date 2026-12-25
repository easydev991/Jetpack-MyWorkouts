import XCTest

/// UI-смоук секции 4 (tasks.md 4.3, design D3/D4): запуск приложения,
/// переход на создание записи (FAB), сохранение записи (форма → save →
/// возврат на главный список с новой записью).
///
/// Тест устойчив к непустому списку: сохранённая запись ищется по
/// уникальному комментарию-маркеру, а не по абсолютному числу записей.
///
/// Секция 5 (tasks.md 5.4, design D3/D4/D6): exercises-флоу — удаление
/// упражнения с записями (ошибка FK-защиты снекбаром) и архив →
/// восстановление. Подписи элементов — паритет Android
/// contentDescription/текстов (`app/src/main/res/values/strings.xml`):
/// свайпы строк «Изменить/Архивировать/Удалить» (design D3), снекбар
/// «Это упражнение уже используется в тренировках», trailing-свайп
/// архива «Вернуть» (кнопка restoreButton — свайпы как в остальных
/// списках, change archive-screen-swipe-actions).
///
/// Фикстуры тестов (кастомные упражнение и категория, запись, архивация
/// каталога до «последнего активного») готовит DEBUG-сид `UiTestSeeder`
/// по launch-аргументам через `launchTestApp(extraArguments:)`. UI-путь
/// форм остаётся предметом проверки только в smoke-тестах —
/// `testEntryCreateSmoke`, `testExerciseCreateSmoke`,
/// `testCategoryCreateSmoke` (у них имена-маркеры уникальны).
///
/// Секция 4 change'а list-swipe-actions (tasks.md 4.2): UI-тесты свайпов
/// строк — главный экран (trailing «Изменить»/«Удалить», long-press меню
/// нет, тап открывает детали) и каталог упражнений/категорий (состав по
/// типу строки и «последнему активному», FK-снекбар удаления, оверлей
/// архивации). Кнопки ищутся по a11y-идентификаторам editButton/
/// deleteButton/archiveButton (Components/SwipeActionButtons.swift),
/// состав — design D3: у кастомных строк trailing «Удалить»+«Изменить»,
/// leading «Архивировать» у всех; у последнего активного элемента
/// каталога — только «Изменить» (ExerciseListItemRow.swift:30–37).
///
/// Секция 6 (tasks.md 6.4): бэкап — экспорт → импорт round-trip через
/// UIDocumentPickerViewController (системные подписи «Сохранить»,
/// ряды «Недавние») и алерты успешного исхода «Резервная копия создана»
/// / «Данные восстановлены из резервной копии».
final class SwiftUI_MyWorkoutsUITests: XCTestCase {
    override func setUpWithError() throws {
        // Остановка на первой ошибке — смоук линейный
        continueAfterFailure = false
    }

    /// Тап по координатам центра поля + ввод текста: кастомный TextField
    /// с пустым placeholder и a11y-лейблом (паритет Android NumberEntryField)
    /// на iPad не получает клавиатурный фокус от синтезированного тапа по
    /// элементу («Neither element has keyboard focus») — тап по координатам
    /// фокусирует гарантированно.
    @MainActor
    private func tapAndType(_ field: XCUIElement, text: String, in _: XCUIApplication) {
        field.tap()
        // KVC намеренно: поля заполняются подряд — клавиатура поднята с
        // прошлого поля, app.keyboards.count фокус не различает
        // (контраст: typeInto в ScreenshotsTests), публичного ключа нет
        if field.value(forKey: "hasKeyboardFocus") as? Bool != true {
            let coord = field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            coord.tap()
        }
        field.typeText(text)
    }

    /// Тап по кнопке сохранения с поднятой клавиатурой — без обхода на
    /// обеих платформах: тап по навбару клавиатуру не снимает (SwiftUI
    /// не resign'ит фокус тапом вне поля), а «Сохранить» лежит в нижней
    /// панели, поднимаемой над клавиатурой, — тап доходит до кнопки.
    @MainActor
    private func tapSave(_ save: XCUIElement, in _: XCUIApplication) {
        save.tap()
    }

    @MainActor
    private func launchTestApp(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // Глушение анимаций app-side (UiTestConfigurator, design D6)
        app.launchArguments.append("-uiTest")
        // ru — основная локаль приложения (конвенция AGENTS.md): подписи
        // хрома детерминированы; каталог локале-зависим (секция 11) —
        // форс ru детерминирует и якоря по именам упражнений.
        app.launchArguments += ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        app.launchArguments += extraArguments
        app.launch()
        return app
    }

    /// Холодная доставка quick action «Добавить тренировку» (tasks.md 9.3,
    /// owner-репорт: приложение открывается, форма — нет): `-uiTest` +
    /// `-simulateColdQuickAction` — requestCount > 0 до первого рендера
    /// корня (тот же вызов handle(), что делает configurationForConnecting
    /// на реальном холодном старте). Критерий: форма создания открыта.
    @MainActor
    func testColdQuickActionOpensCreateForm() {
        let app = launchTestApp(extraArguments: ["-simulateColdQuickAction"])

        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 10),
            "Quick action не открыл форму создания записи"
        )
    }

    /// Правки в форме записи переживают пуш «Настроить экран» и возврат
    /// (Should 7: VM маршрута живёт в @State контейнера). До фикса VM
    /// пересоздавалась на каждый рендер корня (пуш мутирует mainPath —
    /// RootView.body пересчитывается) — несохранённые поля сбрасывались
    /// (форма возвращалась к заглушке «Не выбрано»).
    @MainActor
    func testEntryCreateEditsPersistAcrossSettingsPush() {
        let app = launchTestApp()

        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "Главный экран не открылся")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 5),
            "Экран создания записи не открылся"
        )

        // Выбор упражнения открывает поля подходов/повторов (паритет смоука)
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitUntilExists(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitUntilExists(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitUntilExists(timeout: 5), "Поле «Повторы» не найдено")
        tapAndType(repsField, text: "12", in: app)
        // iPad: элементный тап поверх поднятой клавиатуры синтезируется в
        // клавиатурное окно — гасим клавиатуру возвратом, иначе тап по
        // шестерёнке не доходит и пуш не происходит.
        repsField.typeText("\n")

        // Пуш «Настроить экран» → возврат
        let settingsButton = app.buttons["Настроить экран"]
        XCTAssertTrue(settingsButton.waitUntilExists(timeout: 5), "Кнопка настроек записи не найдена")
        settingsButton.tap()
        XCTAssertTrue(
            app.navigationBars["Настроить экран"].waitUntilExists(timeout: 5),
            "Экран настроек записи не открылся"
        )
        app.navigationBars.buttons.firstMatch.tap()

        // Правки живы: VM маршрута не пересоздавалась (при баге форма
        // возвращается к заглушке «Не выбрано» — поле исчезает)
        XCTAssertTrue(repsField.waitUntilExists(timeout: 5), "Поле «Повторы» исчезло: VM маршрута пересоздана")
        XCTAssertEqual(repsField.value as? String, "12", "Несохранённые правки формы потеряны при возврате")
    }

    @MainActor
    func testEntryCreateSmoke() {
        let app = launchTestApp()

        // 1. Запуск: главный список — FAB создания записи (accessibilityLabel
        //    паритета Android contentDescription add_workout)
        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "Главный экран не открылся: FAB не найден")

        // 2. Переход на создание записи
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 5),
            "Экран создания записи не открылся"
        )

        // 3. Заполнение формы: REPS-упражнение стандартного каталога.
        // Каталог локале-зависим (паритет R.string Android), launchTestApp
        // форсирует ru — «Отжимания» (точное совпадение, не «на брусьях»/
        // «на коленях»)
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitUntilExists(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()

        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitUntilExists(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let setsField = app.textFields["Подходы"]
        XCTAssertTrue(setsField.waitUntilExists(timeout: 5), "Поле «Подходы» не найдено")
        tapAndType(setsField, text: "3", in: app)

        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitUntilExists(timeout: 5), "Поле «Повторы» не найдено")
        tapAndType(repsField, text: "12", in: app)

        // Комментарий-маркер в конце формы: поле может быть ниже видимой
        // области — прокручиваем до доступности тапа
        let marker = "uitest-\(Int(Date().timeIntervalSince1970))"
        let commentField = app.textFields["Комментарий"]
        XCTAssertTrue(commentField.waitUntilExists(timeout: 5), "Поле «Комментарий» не найдено")
        for _ in 0 ..< 2 where !commentField.isHittable {
            app.swipeUp()
        }
        tapAndType(commentField, text: marker, in: app)

        // 4. Сохранение: кнопка активируется, когда форма валидна (canSave)
        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitUntilExists(timeout: 5), "Кнопка сохранения не найдена")
        expectation(
            for: NSPredicate(format: "isEnabled == true"),
            evaluatedWith: save
        )
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        // 5. Возврат на главный список с новой записью
        XCTAssertTrue(
            app.buttons["Добавить тренировку"].waitUntilExists(timeout: 10),
            "Возврат на главный список не произошёл"
        )
        let markerRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", marker)
        ).firstMatch
        XCTAssertTrue(
            markerRow.waitUntilExists(timeout: 10),
            "Сохранённая запись с маркером \(marker) не найдена в списке"
        )
    }

    /// Спека «Сохранение с экрана выбора возвращает на форму записи с
    /// выбранным» (exercise-picker-screen, design D4): форма → пикер →
    /// «Создать упражнение» → сохранение — снимаются и создание, и пикер
    /// (removeLast(2)), возврат на форму записи, созданное упражнение
    /// выбрано в поле. Регрессия removeLast(1) оставляет тест на пикере,
    /// регрессия доставки координатора — с пустым полем упражнения.
    /// Заполнение формы упражнения — паттерн createCustomExercise.
    @MainActor
    func testEntryCreateFromPickerCreateReturnsToFormWithSelection() {
        let app = launchTestApp()

        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "Главный экран не открылся: FAB не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 5),
            "Экран создания записи не открылся"
        )

        // Форма → пикер
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitUntilExists(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        XCTAssertTrue(
            app.navigationBars["Упражнение"].waitUntilExists(timeout: 5),
            "Экран выбора упражнения не открылся"
        )

        // Пикер → создание: секция кнопки — после списка каталога,
        // прокрутка доводит её и в дерево a11y (List виртуализует строки),
        // и в область видимости
        let createButton = app.buttons["Создать упражнение"]
        for _ in 0 ..< 4 where !createButton.exists || !createButton.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(
            createButton.waitUntilExists(timeout: 2),
            "Кнопка «Создать упражнение» не найдена на экране выбора"
        )
        createButton.tap()
        XCTAssertTrue(
            app.navigationBars["Новое упражнение"].waitUntilExists(timeout: 5),
            "Экран создания упражнения не открылся"
        )

        // Имя + обязательная категория (canSave, паритет createCustomExercise)
        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitUntilExists(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-ex-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)
        let categoryMenu = app.buttons["exercise_category_picker"]
        XCTAssertTrue(categoryMenu.waitUntilExists(timeout: 5), "Поле выбора категории не найдено")
        categoryMenu.tap()
        let categoryItem = app.buttons["Толкающие"]
        XCTAssertTrue(categoryItem.waitUntilExists(timeout: 5), "Категория «Толкающие» не найдена в меню")
        categoryItem.tap()

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitUntilExists(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        // Возврат на форму записи (пикер снят со стека)
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 10),
            "Возврат на форму записи после сохранения с пикера не произошёл"
        )
        // Созданное упражнение доставлено координатором и выбрано в поле
        let pickerButton = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(pickerButton.waitUntilExists(timeout: 5), "Поле упражнения не найдено на форме записи")
        expectation(
            for: NSPredicate(format: "label == %@", "\(name), Упражнение"),
            evaluatedWith: pickerButton
        )
        waitForExpectations(timeout: 5, handler: nil)
    }

    /// Изоляция ввода полей формы записи (регрессия Form-реворка
    /// EntryCreateScreen): ввод в «Подходы» не должен попадать в
    /// «Повторы» и «Комментарий» — при баге все TextField формы были
    /// привязаны к состоянию комментария, и текст появлялся во всех полях.
    @MainActor
    func testEntryCreateFieldInputsAreIsolated() {
        let app = launchTestApp()

        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "Главный экран не открылся")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitUntilExists(timeout: 5),
            "Экран создания записи не открылся"
        )

        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitUntilExists(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitUntilExists(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let setsField = app.textFields["Подходы"]
        XCTAssertTrue(setsField.waitUntilExists(timeout: 5), "Поле «Подходы» не найдено")
        tapAndType(setsField, text: "3", in: app)

        // Пустое поле в Form-строке отдаёт value = плейсхолдер (не "") —
        // проверяем отсутствие утёкшего ввода «3»
        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitUntilExists(timeout: 5), "Поле «Повторы» не найдено")
        XCTAssertNotEqual(repsField.value as? String, "3", "Ввод «Подходов» попал в поле «Повторы»")

        let commentField = app.textFields["Комментарий"]
        XCTAssertTrue(commentField.waitUntilExists(timeout: 5), "Поле «Комментарий» не найдено")
        XCTAssertNotEqual(commentField.value as? String, "3", "Ввод «Подходов» попал в «Комментарий»")
    }

    // MARK: - Секция 5: exercises-флоу (tasks.md 5.4)

    /// Smoke-тест формы создания упражнения: FAB «Добавить упражнение» →
    /// «Новое упражнение» → название + выбор своей категории в меню →
    /// «Сохранить» → возврат в каталог с созданным упражнением. Единственный
    /// тест, ведущий эту форму через UI: фикстуры остальных тестов готовит
    /// сид (здесь он создаёт только категорию — выбор нестандартной
    /// категории в форме больше нигде не проверяется).
    @MainActor
    func testExerciseCreateSmoke() throws {
        let category = "uitest-cat-smoke"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomCategory", category])

        let name = try createCustomExercise(in: app, category: category)
        XCTAssertTrue(
            exerciseRow(name, in: app).waitUntilExists(timeout: 5),
            "Упражнение \(name) не найдено в каталоге после сохранения"
        )
    }

    /// Smoke-тест формы создания категории: сегмент «Категории» → FAB
    /// «Добавить категорию» → «Новая категория» → название → «Сохранить»
    /// → возврат в каталог с созданной категорией. Единственный тест,
    /// ведущий эту форму через UI: фикстуры остальных тестов готовит сид.
    @MainActor
    func testCategoryCreateSmoke() throws {
        let app = launchTestApp()

        let name = try createCustomCategory(in: app)
        XCTAssertTrue(
            exerciseRow(name, in: app).waitUntilExists(timeout: 5),
            "Категория \(name) не найдена в каталоге после сохранения"
        )
    }

    /// Удаление упражнения, использованного в тренировках, — ошибка
    /// FK-защиты снекбаром без диалога (паритет Android: pre-check
    /// `HasLinkedEntries` → снекбар «Это упражнение уже используется
    /// в тренировках», упражнение остаётся в списке). Удаление —
    /// trailing-свайп строки каталога (design D3), long-press меню больше
    /// нет.
    @MainActor
    func testDeleteExerciseWithEntriesShowsError() {
        // Связанная запись делает удаление невозможным (FK-защита
        // LinkedEntriesDeletionException): упражнение и запись создаёт сид
        let name = "uitest-ex-linked"
        let app = launchTestApp(extraArguments: [
            "-uiTestCreateCustomExercise", name, "-uiTestCreateEntry", name
        ])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        guard let deleteButton = row.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки упражнения")
            return
        }
        deleteButton.tap()

        // Снекбар живёт ~3 с (SnackbarDefaults.Short) — проверяем его
        // первым: ожидание отсутствия диалога с полным таймаутом сожгло бы
        // окно жизни снекбара (гонка первого прогона теста)
        let snackbar = app.staticTexts["Это упражнение уже используется в тренировках"]
        XCTAssertTrue(
            snackbar.waitUntilExists(timeout: 5),
            "Снекбар ошибки FK-защиты не показан"
        )
        // Pre-check FK: диалог удаления не показывается — сразу снекбар
        XCTAssertFalse(
            app.alerts["Удалить упражнение?"].exists,
            "FK-защита должна показывать снекбар без диалога удаления"
        )
        // Упражнение не удалено — осталось в каталоге
        XCTAssertTrue(
            row.waitUntilExists(timeout: 5),
            "Упражнение с записями не должно удаляться"
        )
    }

    /// Архив → восстановление упражнения (паритет Android
    /// exercises-archive): архивация leading-свайпом строки каталога
    /// (design D3) с подтверждением-оверлеем, исчезновение из каталога,
    /// кнопка «Архив» в TopAppBar, экран архива, trailing-свайп архивной
    /// строки с кнопкой «Вернуть» (restoreButton, design D5 change'а
    /// archive-screen-swipe-actions), возврат в каталог. На экране
    /// архива — состав свайпов архивной строки (влито из
    /// testArchivedRowSwipeComposition, design D5): trailing-свайп
    /// раскрывает «Вернуть», тап по строке закрывает свайп, long-press
    /// меню больше не открывает (contextMenu заменён свайпом), полный
    /// свайп действие не выполняет (allowsFullSwipe: false) — строка
    /// остаётся в архиве.
    @MainActor
    func testArchiveThenRestoreExercise() {
        let name = "uitest-ex-archive"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomExercise", name])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        guard let archiveSwipe = row.revealSwipe(edge: .leading, expecting: "archiveButton", in: app) else {
            XCTFail("Свайп вправо не раскрыл кнопку «Архивировать» строки упражнения")
            return
        }
        archiveSwipe.tap()

        // Подтверждение архивации — кастомный оверлей с чекбоксом
        // «Не показывать снова» (паритет ArchiveConfirmDialog; системный
        // .alert не принимает Toggle). Показ зависит от выбора прошлых
        // прогонов (живёт в БД) — тест толерантен к обоим вариантам.
        // После тапа по свайп-кнопке жест закрывается: «Архивировать»
        // в дереве — только кнопка оверлея
        let dialogTitle = app.staticTexts["Архивировать упражнение?"]
        if dialogTitle.waitUntilExists(timeout: 3) {
            let confirm = app.buttons["Архивировать"].firstMatch
            XCTAssertTrue(confirm.waitUntilExists(timeout: 3), "Кнопка «Архивировать» диалога не найдена")
            confirm.tap()
        }

        // Упражнение исчезло из активного каталога
        expectation(for: NSPredicate(format: "exists == 0"), evaluatedWith: row)
        waitForExpectations(timeout: 10, handler: nil)

        // Кнопка архива в TopAppBar при непустом архиве
        let archiveButton = app.buttons["Архив"]
        XCTAssertTrue(archiveButton.waitUntilExists(timeout: 5), "Кнопка «Архив» не появилась в TopAppBar")
        archiveButton.tap()
        XCTAssertTrue(
            app.navigationBars["Архив"].waitUntilExists(timeout: 5),
            "Экран архива не открылся"
        )

        let archivedRow = exerciseRow(name, in: app)
        XCTAssertTrue(archivedRow.waitUntilExists(timeout: 10), "Упражнение не найдено в архиве")
        makeHittable(archivedRow, in: app)

        // Trailing-свайп раскрывает кнопку «Вернуть» (состав свайпов
        // архивной строки — влито из testArchivedRowSwipeComposition)
        guard let restoreButton = archivedRow.revealSwipe(edge: .trailing, expecting: "restoreButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Вернуть» архивной строки")
            return
        }
        // Закрываем свайп тапом по строке — long-press проверяется на
        // нераскрытом ряде (образец testExerciseRowSwipeComposition)
        archivedRow.tap()
        XCTAssertTrue(
            app.buttons["restoreButton"].firstMatch.waitUntilGone(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )

        // Long-press: ни свайп-кнопки, ни контекстного пункта «Вернуть»,
        // экран архива не закрылся
        archivedRow.press(forDuration: 1.1)
        XCTAssertTrue(
            app.buttons["restoreButton"].firstMatch.waitUntilGone(timeout: 2),
            "Long-press открыл свайп-кнопку «Вернуть»"
        )
        XCTAssertTrue(
            app.buttons["Вернуть"].firstMatch.waitUntilGone(timeout: 1),
            "Long-press открыл контекстное меню «Вернуть»"
        )
        XCTAssertTrue(
            app.navigationBars["Архив"].exists,
            "Long-press закрыл экран архива"
        )

        // Полный свайп действие не выполняет (allowsFullSwipe: false):
        // строка остаётся в архиве, навигация не ушла
        archivedRow.swipeLeft()
        XCTAssertTrue(
            archivedRow.waitUntilExists(timeout: 5),
            "Полный свайп выполнил возврат: строка покинула архив"
        )
        XCTAssertTrue(
            app.navigationBars["Архив"].exists,
            "Полный свайп увёл с экрана архива"
        )

        // Возврат строки в каталог: свайп раскрыт заново — после проверок
        // состава (тап, long-press, полный свайп) состояние строки сброшено
        guard let restoreSwipe = archivedRow.revealSwipe(edge: .trailing, expecting: "restoreButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Вернуть» архивной строки")
            return
        }
        restoreSwipe.tap()

        // Возврат в каталог: ряд снова в активном списке. Назад —
        // системная кнопка навигации (лейбл = заголовок предыдущего
        // экрана) — ищем первую кнопку навбара, не по лейблу
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitUntilExists(timeout: 5), "Кнопка «Назад» не найдена на экране архива")
        backButton.tap()
        XCTAssertTrue(
            row.waitUntilExists(timeout: 10),
            "Восстановленное упражнение не вернулось в каталог"
        )
    }

    /// Архив → восстановление категории (симметрия
    /// testArchiveThenRestoreExercise, change archive-screen-swipe-actions):
    /// архивация leading-свайпом строки сегмента «Категории» с оверлеем
    /// подтверждения, экран архива (при единственной заархивированной
    /// категории categoriesList показывается без вкладок), trailing-свайп
    /// архивной строки с кнопкой «Вернуть» (restoreButton,
    /// ArchivedExercisesScreen.swift categoriesList), возврат в каталог.
    @MainActor
    func testArchiveThenRestoreCategory() {
        let name = "uitest-cat-archive"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomCategory", name])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Категория \(name) не найдена в каталоге")
        makeHittable(row, in: app)
        guard let archiveSwipe = row.revealSwipe(edge: .leading, expecting: "archiveButton", in: app) else {
            XCTFail("Свайп вправо не раскрыл кнопку «Архивировать» строки категории")
            return
        }
        archiveSwipe.tap()

        // Подтверждение архивации категории — оверлей (толерантен к обоим
        // вариантам выбора прошлых прогонов, как в exercise-ветке)
        let dialogTitle = app.staticTexts["Архивировать категорию?"]
        if dialogTitle.waitUntilExists(timeout: 3) {
            let confirm = app.buttons["Архивировать"].firstMatch
            XCTAssertTrue(confirm.waitUntilExists(timeout: 3), "Кнопка «Архивировать» диалога не найдена")
            confirm.tap()
        }

        // Категория исчезла из активного каталога
        XCTAssertTrue(
            row.waitUntilGone(timeout: 10),
            "Категория не исчезла из каталога после архивации"
        )

        // Экран архива из TopAppBar. Только категория в архиве —
        // categoriesList показывается напрямую (вкладки рендерятся при
        // двух непустых коллекциях, ArchivedExercisesScreen.swift:68–71,
        // content:87–100)
        let archiveButton = app.buttons["Архив"]
        XCTAssertTrue(archiveButton.waitUntilExists(timeout: 5), "Кнопка «Архив» не появилась в TopAppBar")
        archiveButton.tap()
        XCTAssertTrue(
            app.navigationBars["Архив"].waitUntilExists(timeout: 5),
            "Экран архива не открылся"
        )

        let archivedRow = exerciseRow(name, in: app)
        XCTAssertTrue(archivedRow.waitUntilExists(timeout: 10), "Категория не найдена в архиве")
        makeHittable(archivedRow, in: app)
        guard let restoreButton = archivedRow.revealSwipe(edge: .trailing, expecting: "restoreButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Вернуть» архивной категории")
            return
        }
        restoreButton.tap()

        // Возврат в каталог: ряд снова в сегменте «Категории»
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitUntilExists(timeout: 5), "Кнопка «Назад» не найдена на экране архива")
        backButton.tap()
        XCTAssertTrue(
            row.waitUntilExists(timeout: 10),
            "Восстановленная категория не вернулась в каталог"
        )
    }

    // MARK: - Секция 4 list-swipe-actions: свайпы строк (tasks.md 4.2)

    /// Главный экран: long-press строки записи меню больше не открывает
    /// (design D2), тап открывает детали (MainScreen.swift:295–298),
    /// trailing-свайп раскрывает «Изменить» и «Удалить»
    /// (MainScreen.swift:303–310), тап «Удалить» открывает алерт
    /// подтверждения (MainScreen.swift:238–258): «Отмена» сохраняет
    /// запись, «Удалить» в алерте удаляет её и строка исчезает из списка
    /// (confirm-ветка алерта — влитый сценарий
    /// testEntryRowSwipeDeleteConfirmRemovesRow; образец confirm-ветки —
    /// testDeleteCategorySwipeConfirmRemovesRow). Тап «Изменить» из
    /// свайпа открывает экран редактирования (дельта list-swipe-actions
    /// workouts-main-screen «Тап „Изменить“ из свайпа открывает
    /// редактирование», RootView: onEditEntryClick → .entryCreate) —
    /// влитая половина testSwipeEditOpensEditScreens: при обрыве проводки
    /// колбэка editButton остаётся видимой, но никуда не ведёт; попутно
    /// проверяется, что форма редактирования засиженной записи открывается
    /// чистой — системная кнопка «Тренировки» вместо подмены guard'ом
    /// несохранённых изменений. Роль .destructive кнопки удаления
    /// (SwipeActionButtons.swift:33) XCUITest не экспортирует —
    /// проверяем подпись «Удалить»; роль видна статически в коде кнопки.
    @MainActor
    func testEntryRowSwipeActionsAndTapOpensDetails() {
        // Единственная запись в БД после сброса (создана сидом): строка
        // ищется по имени упражнения
        let app = launchTestApp(extraArguments: ["-uiTestCreateEntry", "Отжимания"])

        let row = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Строка записи не найдена на главном экране")
        makeHittable(row, in: app)

        // Long-press меню не открывает: ни контекстных пунктов, ни
        // свайп-кнопок, ни алерта удаления — экран не изменился
        row.press(forDuration: 1.1)
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "Long-press открыл меню: свайп-кнопка «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["Изменить"].firstMatch.waitUntilGone(timeout: 1),
            "Long-press открыл контекстное меню «Изменить»"
        )
        XCTAssertEqual(app.alerts.count, 0, "Long-press открыл алерт удаления")
        XCTAssertTrue(
            app.buttons["Добавить тренировку"].exists,
            "Long-press увёл с главного экрана"
        )

        // Тап по строке — открытие деталей (design D7)
        row.tap()
        XCTAssertTrue(
            app.navigationBars["Детали записи"].waitUntilExists(timeout: 5),
            "Тап по строке не открыл детали записи"
        )
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitUntilExists(timeout: 5), "Кнопка «Назад» не найдена на экране деталей")
        backButton.tap()

        // Trailing-свайп: «Изменить» + «Удалить» по a11y-идентификаторам
        let entryRow = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(entryRow.waitUntilExists(timeout: 5), "Строка записи пропала после возврата из деталей")
        makeHittable(entryRow, in: app)
        guard let editButton = entryRow.revealSwipe(edge: .trailing, expecting: "editButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Изменить» строки записи")
            return
        }
        let deleteButton = app.buttons["deleteButton"].firstMatch
        XCTAssertTrue(deleteButton.waitUntilExists(timeout: 2), "Свайп влево не раскрыл кнопку «Удалить» строки записи")
        XCTAssertEqual(deleteButton.label, "Удалить", "Кнопка удаления подписана «Удалить»")

        // Тап «Изменить» из свайпа открывает экран редактирования записи
        // (влито из testSwipeEditOpensEditScreens). Назад — по лейблу
        // заголовка предыдущего экрана: в навбаре формы есть и
        // trailing-кнопка «Настроить экран», firstMatch неоднозначен;
        // системная кнопка видна только у чистой формы (сид даёт дату
        // записи с точностью до минуты — guard несохранённых изменений
        // не подменяет навигацию)
        editButton.tap()
        XCTAssertTrue(
            app.navigationBars["Изменить запись"].waitUntilExists(timeout: 5),
            "Тап «Изменить» из свайпа записи не открыл экран редактирования"
        )
        let editBackButton = app.navigationBars.buttons["Тренировки"]
        XCTAssertTrue(
            editBackButton.waitUntilExists(timeout: 5),
            "Кнопка «Назад» не найдена на экране редактирования записи"
        )
        editBackButton.tap()

        // Тап «Удалить» из свайпа открывает алерт подтверждения
        // (дельта list-swipe-actions: «Тап „Удалить“ из свайпа открывает
        // алерт удаления»); «Отмена» закрывает алерт — запись остаётся.
        // Свайп раскрыт заново: после возврата из формы редактирования
        // состояние строки сброшено
        XCTAssertTrue(
            entryRow.waitUntilExists(timeout: 5),
            "Строка записи пропала после возврата из формы редактирования"
        )
        makeHittable(entryRow, in: app)
        guard let deleteSwipeButton = entryRow.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки записи")
            return
        }
        deleteSwipeButton.tap()
        let alert = app.alerts["Удалить запись?"]
        XCTAssertTrue(
            alert.waitUntilExists(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления записи"
        )
        let cancel = alert.buttons["Отмена"]
        XCTAssertTrue(cancel.waitUntilExists(timeout: 3), "Кнопка «Отмена» алерта удаления не найдена")
        cancel.tap()
        XCTAssertTrue(alert.waitUntilGone(timeout: 5), "Алерт не закрылся после «Отмены»")
        XCTAssertTrue(
            entryRow.waitUntilExists(timeout: 5),
            "Отмена алерта удаления удалила запись"
        )

        // Повторный свайп → «Удалить» → подтверждение — запись удаляется
        // и строка исчезает из списка (confirm-ветка алерта, влито из
        // testEntryRowSwipeDeleteConfirmRemovesRow). Свайп раскрыт заново:
        // после «Отмены» состояние строки сброшено
        guard let confirmDeleteButton = entryRow.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки записи")
            return
        }
        confirmDeleteButton.tap()
        let confirmAlert = app.alerts["Удалить запись?"]
        XCTAssertTrue(
            confirmAlert.waitUntilExists(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления записи"
        )
        let confirm = confirmAlert.buttons["Удалить"]
        XCTAssertTrue(confirm.waitUntilExists(timeout: 3), "Кнопка «Удалить» алерта не найдена")
        confirm.tap()
        XCTAssertTrue(
            entryRow.waitUntilGone(timeout: 10),
            "Запись не исчезла из списка после подтверждения удаления"
        )
    }

    /// Состав свайпов строки каталога упражнений (design D3,
    /// ExerciseListItemRow.swift:30–37): кастомное — trailing «Удалить» +
    /// «Изменить» и leading «Архивировать»; стандартное — только leading
    /// (trailing не подключается). Тап по строке каталога ничего не
    /// открывает — закрывает раскрытый свайп. Тап «Изменить» из свайпа
    /// кастомного открывает экран редактирования (дельта list-swipe-actions
    /// exercises-screen «Тап „Изменить“ из свайпа навигирует на
    /// edit-экран», → .exerciseCreate) — влитая половина
    /// testSwipeEditOpensEditScreens: при обрыве проводки колбэка
    /// editButton остаётся видимой, но никуда не ведёт.
    @MainActor
    func testExerciseRowSwipeComposition() {
        let customName = "uitest-ex-custom"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomExercise", customName])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        // Кастомное: trailing «Удалить» + «Изменить»
        let customRow = exerciseRow(customName, in: app)
        XCTAssertTrue(customRow.waitUntilExists(timeout: 10), "Упражнение \(customName) не найдено в каталоге")
        makeHittable(customRow, in: app)
        XCTAssertNotNil(
            customRow.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app),
            "Свайп влево не раскрыл кнопку «Удалить» кастомного упражнения"
        )
        let editButton = app.buttons["editButton"].firstMatch
        XCTAssertTrue(
            editButton.waitUntilExists(timeout: 2),
            "Свайп влево не раскрыл кнопку «Изменить» кастомного упражнения"
        )
        // Тап «Изменить» из свайпа открывает экран редактирования
        // (влито из testSwipeEditOpensEditScreens). Назад — системная
        // кнопка навигации (лейбл = заголовок предыдущего экрана) —
        // ищем первую кнопку навбара, не по лейблу
        editButton.tap()
        XCTAssertTrue(
            app.navigationBars["Изменить упражнение"].waitUntilExists(timeout: 5),
            "Тап «Изменить» из свайпа упражнения не открыл экран редактирования"
        )
        let editFormBackButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(
            editFormBackButton.waitUntilExists(timeout: 5),
            "Кнопка «Назад» не найдена на экране редактирования упражнения"
        )
        editFormBackButton.tap()
        customRow.tap()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        XCTAssertNotNil(
            customRow.revealSwipe(edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» кастомного упражнения"
        )

        // Стандартное: trailing не подключён, leading «Архивировать»
        let standardRow = exerciseRow("Скакалка", in: app)
        XCTAssertTrue(standardRow.waitUntilExists(timeout: 10), "Упражнение «Скакалка» не найдено в каталоге")
        makeHittable(standardRow, in: app)
        standardRow.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У стандартного упражнения есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 1),
            "У стандартного упражнения есть свайп «Изменить»"
        )
        XCTAssertNotNil(
            standardRow.revealSwipe(edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» стандартного упражнения"
        )
    }

    /// «Последний активный» элемент каталога (ExerciseListItemRow.swift:25–37,
    /// ExercisesScreen.swift:501–503): после архивации всех прочих
    /// упражнений у кастомного остаётся только свайп «Изменить» —
    /// «Удалить» и «Архивировать» скрыты (prevent-from-archiving-all).
    /// Упражнение создаёт и прочие архивирует сид (`UiTestSeeder`).
    @MainActor
    func testLastActiveCustomExerciseHasOnlyEditSwipe() {
        let name = "uitest-ex-last-active"
        let app = launchTestApp(extraArguments: [
            "-uiTestCreateCustomExercise", name, "-uiTestArchiveAllExercisesExcept", name
        ])
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Упражнение \(name) не осталось в каталоге")
        makeHittable(row, in: app)
        XCTAssertNotNil(
            row.revealSwipe(edge: .trailing, expecting: "editButton", in: app),
            "Свайп влево не раскрыл кнопку «Изменить» последнего активного упражнения"
        )
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последнего активного упражнения «Удалить» должен быть скрыт"
        )
        row.tap()
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последнего активного упражнения «Архивировать» должен быть скрыт"
        )
    }

    /// «Последний активный» стандартное упражнение: свайпов нет вовсе —
    /// и trailing, и leading не подключены (ExerciseListItemRow.swift:40–48).
    @MainActor
    func testLastActiveStandardExerciseHasNoSwipes() {
        let app = launchTestApp(extraArguments: ["-uiTestArchiveAllExercisesExcept", "Скакалка"])
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        let row = exerciseRow("Скакалка", in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Упражнение «Скакалка» не осталось в каталоге")
        makeHittable(row, in: app)
        row.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последнего активного упражнения есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 1),
            "У последнего активного упражнения есть свайп «Изменить»"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последнего активного упражнения есть свайп «Архивировать»"
        )
    }

    /// Состав свайпов строки категории через сегмент «Категории» каталога
    /// (design D3, ExercisesScreen.swift:408–412,
    /// CategoryListItemRow.swift:54–61): стандартная — только leading
    /// «Архивировать»; кастомная — trailing «Удалить»+«Изменить» и leading.
    @MainActor
    func testCategoryRowSwipeComposition() {
        let customName = "uitest-cat-custom"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomCategory", customName])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)

        // Стандартная: trailing не подключён, leading «Архивировать»
        let standardRow = exerciseRow("Толкающие", in: app)
        XCTAssertTrue(standardRow.waitUntilExists(timeout: 10), "Категория «Толкающие» не найдена")
        makeHittable(standardRow, in: app)
        standardRow.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У стандартной категории есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 1),
            "У стандартной категории есть свайп «Изменить»"
        )
        XCTAssertNotNil(
            standardRow.revealSwipe(edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» стандартной категории"
        )

        // Кастомная: trailing «Удалить» + «Изменить», leading «Архивировать»
        let customRow = exerciseRow(customName, in: app)
        XCTAssertTrue(customRow.waitUntilExists(timeout: 10), "Категория \(customName) не найдена")
        makeHittable(customRow, in: app)
        XCTAssertNotNil(
            customRow.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app),
            "Свайп влево не раскрыл кнопку «Удалить» кастомной категории"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilExists(timeout: 2),
            "Свайп влево не раскрыл кнопку «Изменить» кастомной категории"
        )
        customRow.tap()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        XCTAssertNotNil(
            customRow.revealSwipe(edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» кастомной категории"
        )
    }

    /// Удаление категории, используемой в упражнении, — ошибка FK-защиты
    /// снекбаром без диалога (паритет Android: pre-check → снекбар
    /// «Эта категория уже используется в упражнении»). Удаление —
    /// trailing-свайп кастомной строки (design D3).
    @MainActor
    func testDeleteCategoryWithLinkedExerciseShowsError() {
        // Упражнение в этой категории делает удаление невозможным (FK):
        // категорию и упражнение в ней создаёт сид
        let categoryName = "uitest-cat-linked"
        let app = launchTestApp(extraArguments: [
            "-uiTestCreateCustomCategory", categoryName,
            "-uiTestCreateCustomExercise", "uitest-ex-linked", "-uiTestCustomExerciseCategory", categoryName
        ])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)
        let row = exerciseRow(categoryName, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Категория \(categoryName) не найдена")
        makeHittable(row, in: app)
        guard let deleteButton = row.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки категории")
            return
        }
        deleteButton.tap()

        let snackbar = app.staticTexts["Эта категория уже используется в упражнении"]
        XCTAssertTrue(snackbar.waitUntilExists(timeout: 5), "Снекбар ошибки FK-защиты не показан")
        XCTAssertFalse(
            app.alerts["Удалить категорию?"].exists,
            "FK-защита должна показывать снекбар без диалога удаления"
        )
        XCTAssertTrue(
            row.waitUntilExists(timeout: 5),
            "Категория с упражнением не должна удаляться"
        )
    }

    /// Happy-path удаления категории из свайпа (дельта list-swipe-actions:
    /// «Действия свайпа категории открывают те же алерты» — пара к
    /// testDeleteCategoryWithLinkedExerciseShowsError): trailing-свайп
    /// кастомной категории → «Удалить» → алерт «Удалить категорию?» →
    /// подтверждение «Удалить» → строка исчезла из каталога.
    @MainActor
    func testDeleteCategorySwipeConfirmRemovesRow() {
        let categoryName = "uitest-cat-delete"
        let app = launchTestApp(extraArguments: ["-uiTestCreateCustomCategory", categoryName])

        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)
        let row = exerciseRow(categoryName, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Категория \(categoryName) не найдена")
        makeHittable(row, in: app)
        guard let deleteButton = row.revealSwipe(edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки категории")
            return
        }
        deleteButton.tap()

        let alert = app.alerts["Удалить категорию?"]
        XCTAssertTrue(
            alert.waitUntilExists(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления категории"
        )
        let confirm = alert.buttons["Удалить"]
        XCTAssertTrue(confirm.waitUntilExists(timeout: 3), "Кнопка «Удалить» алерта не найдена")
        confirm.tap()

        XCTAssertTrue(
            row.waitUntilGone(timeout: 10),
            "Категория не исчезла из каталога после подтверждения удаления"
        )
    }

    /// «Последняя активная» кастомная категория: только свайп «Изменить» —
    /// «Удалить» и «Архивировать» скрыты (CategoryListItemRow.swift:49–61).
    /// Категорию создаёт, стандартные архивирует сид (`UiTestSeeder`).
    @MainActor
    func testLastActiveCustomCategoryHasOnlyEditSwipe() {
        let name = "uitest-cat-last-active"
        let app = launchTestApp(extraArguments: [
            "-uiTestCreateCustomCategory", name, "-uiTestArchiveAllCategoriesExcept", name
        ])
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Категория \(name) не осталась в каталоге")
        makeHittable(row, in: app)
        XCTAssertNotNil(
            row.revealSwipe(edge: .trailing, expecting: "editButton", in: app),
            "Свайп влево не раскрыл кнопку «Изменить» последней активной категории"
        )
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последней активной категории «Удалить» должен быть скрыт"
        )
        row.tap()
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последней активной категории «Архивировать» должен быть скрыт"
        )
    }

    /// «Последняя активная» стандартная категория: свайпов нет вовсе.
    /// Имя стандартной категории в БД — ключ (`CARDIO`), подпись в каталоге
    /// локализуется.
    @MainActor
    func testLastActiveStandardCategoryHasNoSwipes() {
        let app = launchTestApp(extraArguments: ["-uiTestArchiveAllCategoriesExcept", "CARDIO"])
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)

        let row = exerciseRow("Кардио", in: app)
        XCTAssertTrue(row.waitUntilExists(timeout: 10), "Категория «Кардио» не осталась в каталоге")
        makeHittable(row, in: app)
        row.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последней активной категории есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitUntilGone(timeout: 1),
            "У последней активной категории есть свайп «Изменить»"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitUntilGone(timeout: 2),
            "У последней активной категории есть свайп «Архивировать»"
        )
    }

    // MARK: - Секция 6: бэкап (tasks.md 6.4)

    /// Экспорт → импорт round-trip (паритет Android AppDataScreen):
    /// «Создать резервную копию» → документ-пикер сохранения («Сохранить»)
    /// → алерт «Резервная копия создана»; «Восстановить из резервной
    /// копии» → пикер файлов (ряд экспортированного файла в «Недавние»)
    /// → алерт «Данные восстановлены из резервной копии». Успешный исход
    /// обеих операций — критерий round-trip (паритет XCUITest-сценария
    /// design D6).
    @MainActor
    func testBackupExportImportRoundTrip() {
        // Данные для экспорта (кнопки экспорта/удаления скрыты при
        // пустой БД): запись с упражнением стандартного каталога создаёт
        // сид; launchTestApp форсирует ru — имя каталога русское
        let app = launchTestApp(extraArguments: ["-uiTestCreateEntry", "Отжимания"])

        // Экран «Данные приложения»: вкладка «Ещё» → кнопка списка
        tapTab("Ещё", in: app)
        let appDataButton = app.buttons["Данные приложения"]
        XCTAssertTrue(appDataButton.waitUntilExists(timeout: 10), "Кнопка «Данные приложения» не найдена на экране «Ещё»")
        appDataButton.tap()
        XCTAssertTrue(
            app.navigationBars["Данные приложения"].waitUntilExists(timeout: 5),
            "Экран «Данные приложения» не открылся"
        )

        // Экспорт: пикер сохранения с именем myworkouts-backup-*.json
        let exportButton = app.buttons["Создать резервную копию"]
        XCTAssertTrue(exportButton.waitUntilExists(timeout: 10), "Кнопка «Создать резервную копию» не найдена")
        exportButton.tap()
        // Кнопка «Сохранить» появляется после дозагрузки remote-view листа
        // Files (до того в иерархии «Идет выполнение операции», тап по
        // ранней кнопке теряется при перерисовке) — ждём стабильности
        let saveButton = app.buttons["Сохранить"].firstMatch
        XCTAssertTrue(saveButton.waitUntilExists(timeout: 20), "Документ-пикер сохранения не открылся")
        XCTAssertTrue(
            waitForStableElement(saveButton, timeout: 15),
            "Кнопка «Сохранить» не стабилизировалась в документ-пикере"
        )
        saveButton.tap()

        // Успешный исход экспорта — алерт с одноразовым результатом
        assertSuccessAlert("Резервная копия создана", in: app)

        // Импорт: пикер файлов, экспортированный файл — в «Недавние»
        let restoreButton = app.buttons["Восстановить из резервной копии"]
        XCTAssertTrue(restoreButton.waitUntilExists(timeout: 10), "Кнопка «Восстановить из резервной копии» не найдена")
        restoreButton.tap()

        let recents = app.buttons["Недавние"].firstMatch
        if recents.waitUntilExists(timeout: 3) {
            recents.tap()
        }
        let backupFile = app.cells.containing(
            NSPredicate(format: "label CONTAINS %@", "myworkouts-backup")
        ).firstMatch
        XCTAssertTrue(backupFile.waitUntilExists(timeout: 20), "Экспортированный файл myworkouts-backup не найден в пикере")
        backupFile.tap()

        // Успешный исход импорта — round-trip замкнулся
        assertSuccessAlert("Данные восстановлены из резервной копии", in: app)

        // Экран остался на месте (импорт без навигации)
        XCTAssertTrue(restoreButton.waitUntilExists(timeout: 10), "Экран «Данные приложения» не отображается после импорта")
    }

    /// Ожидает алерт успешного исхода с заголовком [title] и закрывает его
    /// (паритет Toast Android-экрана: одноразовый результат).
    @MainActor
    private func assertSuccessAlert(_ title: String, in app: XCUIApplication) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitUntilExists(timeout: 10), "Алерт «\(title)» не показан")
        XCTAssertTrue(
            alert.staticTexts[title].waitUntilExists(timeout: 5),
            "Заголовок алерта не «\(title)»: \(alert.label)"
        )
        alert.buttons.firstMatch.tap()
    }

    // MARK: - Хелперы секции 5

    /// Ряд упражнения в списке каталога/архива: строка комбинирует
    /// детей в один a11y-элемент (`accessibilityElement(children:
    /// .combine)`, паритет ExerciseListItemRow) — подпись ряда содержит
    /// имя упражнения (паттерн маркерного поиска testEntryCreateSmoke).
    @MainActor
    private func exerciseRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", name)
        ).firstMatch
    }

    /// Прокрутка к ряду, если он ниже видимой области (маркер сортируется
    /// в конец списка).
    @MainActor
    private func makeHittable(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0 ..< 6 where !element.isHittable {
            app.swipeUp()
        }
    }

    /// Ждёт, пока элемент стабилизируется: существует, hittable и его frame
    /// не меняется между соседними сэмплами (remote-view системных листов —
    /// документ-пикер Files — дозагружается и перерисовывает nav-бар; тап
    /// по ранней кнопке теряется). Возвращает false по таймауту.
    @MainActor
    private func waitForStableElement(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        var lastFrame = CGRect.null
        while Date() < deadline {
            if element.exists, element.isHittable {
                let frame = element.frame
                if frame == lastFrame {
                    return true
                }
                lastFrame = frame
            } else {
                lastFrame = .null
            }
            // Пауза между замерами явная: ожидание существования вернулось
            // бы сразу, и цикл закрутился бы без паузы.
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    /// Тап по вкладке таб-бара ([tabBarButton] учитывает iPad-вариант).
    @MainActor
    private func tapTab(_ title: String, in app: XCUIApplication) {
        let button = app.tabBarButton(title)
        XCTAssertTrue(
            button.waitUntilExists(timeout: 5),
            "Вкладка «\(title)» не найдена в таб-баре"
        )
        button.tap()
    }

    /// Включает вкладку «Упражнения», если фильтр видимых табов (секция 6,
    /// настройка showExercisesTab, дефолт false) её скрыл: «Ещё» → тогл
    /// «Показать вкладку "Упражнения"» → вкладка появилась.
    @MainActor
    private func enableExercisesTabIfHidden(in app: XCUIApplication) {
        if app.tabBarButton("Упражнения").waitUntilExists(timeout: 2) {
            return
        }
        tapTab("Ещё", in: app)
        let showToggle = app.buttons.containing(
            NSPredicate(format: "label CONTAINS %@", "Показать вкладку")
        ).firstMatch
        XCTAssertTrue(showToggle.waitUntilExists(timeout: 5), "Тогл видимости вкладки упражнений не найден на экране «Ещё»")
        showToggle.tap()
        XCTAssertTrue(
            app.tabBarButton("Упражнения").waitUntilExists(timeout: 5),
            "Вкладка «Упражнения» не появилась после тогла"
        )
    }

    /// Создание кастомного упражнения с уникальным именем-маркером:
    /// FAB «Добавить упражнение» → форма «Новое упражнение» → имя →
    /// «Сохранить» → возврат в каталог. [category] — категория, выбираемая
    /// в меню формы. Возвращает имя упражнения.
    @MainActor
    private func createCustomExercise(in app: XCUIApplication, category: String) throws -> String {
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

        let fab = app.buttons["Добавить упражнение"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "FAB «Добавить упражнение» не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новое упражнение"].waitUntilExists(timeout: 5),
            "Экран создания упражнения не открылся"
        )

        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitUntilExists(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-ex-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)

        // Категория обязательна для canSave (паритет Android): дропдаун →
        // заданная категория
        let categoryMenu = app.buttons["exercise_category_picker"]
        XCTAssertTrue(categoryMenu.waitUntilExists(timeout: 5), "Поле выбора категории не найдено")
        categoryMenu.tap()
        let categoryItem = app.buttons[category]
        XCTAssertTrue(categoryItem.waitUntilExists(timeout: 5), "Категория \(category) не найдена в меню")
        categoryItem.tap()

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitUntilExists(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        XCTAssertTrue(
            fab.waitUntilExists(timeout: 10),
            "Возврат в каталог после сохранения не произошёл"
        )
        return name
    }

    /// Переключение сегмента каталога «Упражнения»/«Категории» (segmented
    /// Picker, ExercisesScreen.swift:408–412).
    @MainActor
    private func selectCatalogSegment(_ title: String, in app: XCUIApplication) {
        let segment = app.segmentedControls.buttons[title]
        XCTAssertTrue(segment.waitUntilExists(timeout: 5), "Сегмент «\(title)» не найден")
        segment.tap()
    }

    /// Создание кастомной категории с уникальным именем-маркером (сегмент
    /// «Категории»): FAB «Добавить категорию» → «Новая категория» →
    /// название → «Сохранить» → возврат в каталог. Возвращает имя
    /// категории.
    @MainActor
    private func createCustomCategory(in app: XCUIApplication) throws -> String {
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)

        let fab = app.buttons["Добавить категорию"]
        XCTAssertTrue(fab.waitUntilExists(timeout: 10), "FAB «Добавить категорию» не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая категория"].waitUntilExists(timeout: 5),
            "Экран создания категории не открылся"
        )

        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitUntilExists(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-cat-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitUntilExists(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        XCTAssertTrue(
            fab.waitUntilExists(timeout: 10),
            "Возврат в каталог после сохранения категории не произошёл"
        )
        return name
    }
}
