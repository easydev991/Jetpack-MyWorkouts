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
/// Данные на симуляторе живут между прогонами — каждый тест
/// создаёт собственное упражнение с уникальным именем-маркером.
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

    /// Тап по кнопке сохранения при поднятой клавиатуре: сначала тап в
    /// нейтральную зону (навбар) снимает фокус с поля и опускает
    /// клавиатуру — на iPad координатный/элементный тап по «Сохранить»
    /// поверх поднятой клавиатуры синтезируется мимо кнопки (событие
    /// уходит в клавиатурное окно), форма остаётся открытой.
    @MainActor
    private func tapSave(_ save: XCUIElement, in app: XCUIApplication) {
        if app.keyboards.count > 0 {
            app.navigationBars.firstMatch.tap()
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
        }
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
            app.navigationBars["Новая запись"].waitForExistence(timeout: 10),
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
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "Главный экран не открылся")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        // Выбор упражнения открывает поля подходов/повторов (паритет смоука)
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» не найдено")
        tapAndType(repsField, text: "12", in: app)
        // iPad: элементный тап поверх поднятой клавиатуры синтезируется в
        // клавиатурное окно (gotcha tapSave ниже) — гасим клавиатуру
        // возвратом, иначе тап по шестерёнке не доходит и пуш не происходит.
        repsField.typeText("\n")

        // Пуш «Настроить экран» → возврат
        let settingsButton = app.buttons["Настроить экран"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Кнопка настроек записи не найдена")
        settingsButton.tap()
        XCTAssertTrue(
            app.navigationBars["Настроить экран"].waitForExistence(timeout: 5),
            "Экран настроек записи не открылся"
        )
        app.navigationBars.buttons.firstMatch.tap()

        // Правки живы: VM маршрута не пересоздавалась (при баге форма
        // возвращается к заглушке «Не выбрано» — поле исчезает)
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» исчезло: VM маршрута пересоздана")
        XCTAssertEqual(repsField.value as? String, "12", "Несохранённые правки формы потеряны при возврате")
    }

    @MainActor
    func testEntryCreateSmoke() {
        let app = launchTestApp()

        // 1. Запуск: главный список — FAB создания записи (accessibilityLabel
        //    паритета Android contentDescription add_workout)
        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "Главный экран не открылся: FAB не найден")

        // 2. Переход на создание записи
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        // 3. Заполнение формы: REPS-упражнение стандартного каталога.
        // Каталог локале-зависим (паритет R.string Android), launchTestApp
        // форсирует ru — «Отжимания» (точное совпадение, не «на брусьях»/
        // «на коленях»)
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()

        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let setsField = app.textFields["Подходы"]
        XCTAssertTrue(setsField.waitForExistence(timeout: 5), "Поле «Подходы» не найдено")
        tapAndType(setsField, text: "3", in: app)

        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» не найдено")
        tapAndType(repsField, text: "12", in: app)

        // Комментарий-маркер в конце формы: поле может быть ниже видимой
        // области — прокручиваем до доступности тапа
        let marker = "uitest-\(Int(Date().timeIntervalSince1970))"
        let commentField = app.textFields["Комментарий"]
        XCTAssertTrue(commentField.waitForExistence(timeout: 5), "Поле «Комментарий» не найдено")
        for _ in 0 ..< 2 where !commentField.isHittable {
            app.swipeUp()
        }
        tapAndType(commentField, text: marker, in: app)

        // 4. Сохранение: кнопка активируется, когда форма валидна (canSave)
        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка сохранения не найдена")
        expectation(
            for: NSPredicate(format: "isEnabled == true"),
            evaluatedWith: save
        )
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        // 5. Возврат на главный список с новой записью
        XCTAssertTrue(
            app.buttons["Добавить тренировку"].waitForExistence(timeout: 10),
            "Возврат на главный список не произошёл"
        )
        let markerRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", marker)
        ).firstMatch
        XCTAssertTrue(
            markerRow.waitForExistence(timeout: 10),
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
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "Главный экран не открылся: FAB не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        // Форма → пикер
        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        XCTAssertTrue(
            app.navigationBars["Упражнение"].waitForExistence(timeout: 5),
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
            createButton.waitForExistence(timeout: 2),
            "Кнопка «Создать упражнение» не найдена на экране выбора"
        )
        createButton.tap()
        XCTAssertTrue(
            app.navigationBars["Новое упражнение"].waitForExistence(timeout: 5),
            "Экран создания упражнения не открылся"
        )

        // Имя + обязательная категория (canSave, паритет createCustomExercise)
        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-ex-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)
        let categoryMenu = app.buttons["exercise_category_picker"]
        XCTAssertTrue(categoryMenu.waitForExistence(timeout: 5), "Поле выбора категории не найдено")
        categoryMenu.tap()
        let categoryItem = app.buttons["Толкающие"]
        XCTAssertTrue(categoryItem.waitForExistence(timeout: 5), "Категория «Толкающие» не найдена в меню")
        categoryItem.tap()

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        // Возврат на форму записи (пикер снят со стека)
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 10),
            "Возврат на форму записи после сохранения с пикера не произошёл"
        )
        // Созданное упражнение доставлено координатором и выбрано в поле
        let pickerButton = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(pickerButton.waitForExistence(timeout: 5), "Поле упражнения не найдено на форме записи")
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
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "Главный экран не открылся")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()
        let pushups = app.buttons["Отжимания"]
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в списке экрана выбора")
        pushups.tap()

        let setsField = app.textFields["Подходы"]
        XCTAssertTrue(setsField.waitForExistence(timeout: 5), "Поле «Подходы» не найдено")
        tapAndType(setsField, text: "3", in: app)

        // Пустое поле в Form-строке отдаёт value = плейсхолдер (не "") —
        // проверяем отсутствие утёкшего ввода «3»
        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» не найдено")
        XCTAssertNotEqual(repsField.value as? String, "3", "Ввод «Подходов» попал в поле «Повторы»")

        let commentField = app.textFields["Комментарий"]
        XCTAssertTrue(commentField.waitForExistence(timeout: 5), "Поле «Комментарий» не найдено")
        XCTAssertNotEqual(commentField.value as? String, "3", "Ввод «Подходов» попал в «Комментарий»")
    }

    // MARK: - Секция 5: exercises-флоу (tasks.md 5.4)

    /// Удаление упражнения, использованного в тренировках, — ошибка
    /// FK-защиты снекбаром без диалога (паритет Android: pre-check
    /// `HasLinkedEntries` → снекбар «Это упражнение уже используется
    /// в тренировках», упражнение остаётся в списке). Удаление —
    /// trailing-свайп строки каталога (design D3), long-press меню больше
    /// нет.
    @MainActor
    func testDeleteExerciseWithEntriesShowsError() throws {
        let app = launchTestApp()
        let name = try createCustomExercise(in: app)

        // Связываем упражнение с записью: созданная тренировка делает
        // удаление невозможным (FK-защита LinkedEntriesDeletionException)
        try createEntry(withExercise: name, in: app)

        tapTab("Упражнения", in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        guard let deleteButton = revealSwipe(row, edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки упражнения")
            return
        }
        deleteButton.tap()

        // Снекбар живёт ~3 с (SnackbarDefaults.Short) — проверяем его
        // первым: ожидание отсутствия диалога с полным таймаутом сожгло бы
        // окно жизни снекбара (гонка первого прогона теста)
        let snackbar = app.staticTexts["Это упражнение уже используется в тренировках"]
        XCTAssertTrue(
            snackbar.waitForExistence(timeout: 5),
            "Снекбар ошибки FK-защиты не показан"
        )
        // Pre-check FK: диалог удаления не показывается — сразу снекбар
        XCTAssertFalse(
            app.alerts["Удалить упражнение?"].exists,
            "FK-защита должна показывать снекбар без диалога удаления"
        )
        // Упражнение не удалено — осталось в каталоге
        XCTAssertTrue(
            row.waitForExistence(timeout: 5),
            "Упражнение с записями не должно удаляться"
        )
    }

    /// Архив → восстановление упражнения (паритет Android
    /// exercises-archive): архивация leading-свайпом строки каталога
    /// (design D3) с подтверждением-оверлеем, исчезновение из каталога,
    /// кнопка «Архив» в TopAppBar, экран архива, trailing-свайп архивной
    /// строки с кнопкой «Вернуть» (restoreButton, design D5 change'а
    /// archive-screen-swipe-actions), возврат в каталог.
    @MainActor
    func testArchiveThenRestoreExercise() throws {
        let app = launchTestApp()
        let name = try createCustomExercise(in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        guard let archiveSwipe = revealSwipe(row, edge: .leading, expecting: "archiveButton", in: app) else {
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
        if dialogTitle.waitForExistence(timeout: 3) {
            let confirm = app.buttons["Архивировать"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Архивировать» диалога не найдена")
            confirm.tap()
        }

        // Упражнение исчезло из активного каталога
        expectation(for: NSPredicate(format: "exists == 0"), evaluatedWith: row)
        waitForExpectations(timeout: 10, handler: nil)

        // Кнопка архива в TopAppBar при непустом архиве
        let archiveButton = app.buttons["Архив"]
        XCTAssertTrue(archiveButton.waitForExistence(timeout: 5), "Кнопка «Архив» не появилась в TopAppBar")
        archiveButton.tap()
        XCTAssertTrue(
            app.navigationBars["Архив"].waitForExistence(timeout: 5),
            "Экран архива не открылся"
        )

        let archivedRow = exerciseRow(name, in: app)
        XCTAssertTrue(archivedRow.waitForExistence(timeout: 10), "Упражнение не найдено в архиве")
        makeHittable(archivedRow, in: app)
        guard let restoreButton = revealSwipe(archivedRow, edge: .trailing, expecting: "restoreButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Вернуть» архивной строки")
            return
        }
        restoreButton.tap()

        // Возврат в каталог: ряд снова в активном списке. Назад —
        // системная кнопка навигации (лейбл = заголовок предыдущего
        // экрана) — ищем первую кнопку навбара, не по лейблу
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Кнопка «Назад» не найдена на экране архива")
        backButton.tap()
        XCTAssertTrue(
            row.waitForExistence(timeout: 10),
            "Восстановленное упражнение не вернулось в каталог"
        )
    }

    /// Состав свайпа архивной строки (design D5 change'а
    /// archive-screen-swipe-actions): trailing-свайп раскрывает «Вернуть»
    /// (restoreButton); long-press строки меню больше не открывает
    /// (contextMenu заменён свайпом); полный свайп действие не выполняет
    /// (allowsFullSwipe: false) — строка остаётся в архиве. Образец —
    /// testExerciseRowSwipeComposition.
    @MainActor
    func testArchivedRowSwipeComposition() throws {
        let app = launchTestApp()
        let name = try createCustomExercise(in: app)

        // Архивация: leading-свайп → «Архивировать» → оверлей подтверждения
        // (толерантен к обоим вариантам — выбор прошлых прогонов живёт в БД)
        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        guard let archiveSwipe = revealSwipe(row, edge: .leading, expecting: "archiveButton", in: app) else {
            XCTFail("Свайп вправо не раскрыл кнопку «Архивировать» строки упражнения")
            return
        }
        archiveSwipe.tap()
        let dialogTitle = app.staticTexts["Архивировать упражнение?"]
        if dialogTitle.waitForExistence(timeout: 3) {
            let confirm = app.buttons["Архивировать"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Архивировать» диалога не найдена")
            confirm.tap()
        }
        XCTAssertTrue(
            row.waitForNonExistence(timeout: 10),
            "Упражнение не исчезло из каталога после архивации"
        )

        // Экран архива из TopAppBar при непустом архиве
        let archiveButton = app.buttons["Архив"]
        XCTAssertTrue(archiveButton.waitForExistence(timeout: 5), "Кнопка «Архив» не появилась в TopAppBar")
        archiveButton.tap()
        XCTAssertTrue(
            app.navigationBars["Архив"].waitForExistence(timeout: 5),
            "Экран архива не открылся"
        )

        let archivedRow = exerciseRow(name, in: app)
        XCTAssertTrue(archivedRow.waitForExistence(timeout: 10), "Упражнение не найдено в архиве")
        makeHittable(archivedRow, in: app)

        // Trailing-свайп раскрывает кнопку «Вернуть»
        XCTAssertNotNil(
            revealSwipe(archivedRow, edge: .trailing, expecting: "restoreButton", in: app),
            "Свайп влево не раскрыл кнопку «Вернуть» архивной строки"
        )
        // Закрываем свайп тапом по строке — long-press проверяется на
        // нераскрытом ряде (образец testExerciseRowSwipeComposition)
        archivedRow.tap()
        XCTAssertTrue(
            app.buttons["restoreButton"].firstMatch.waitForNonExistence(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )

        // Long-press: ни свайп-кнопки, ни контекстного пункта «Вернуть»,
        // экран архива не закрылся
        archivedRow.press(forDuration: 1.1)
        XCTAssertTrue(
            app.buttons["restoreButton"].firstMatch.waitForNonExistence(timeout: 2),
            "Long-press открыл свайп-кнопку «Вернуть»"
        )
        XCTAssertTrue(
            app.buttons["Вернуть"].firstMatch.waitForNonExistence(timeout: 1),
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
            archivedRow.waitForExistence(timeout: 5),
            "Полный свайп выполнил возврат: строка покинула архив"
        )
        XCTAssertTrue(
            app.navigationBars["Архив"].exists,
            "Полный свайп увёл с экрана архива"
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
    func testArchiveThenRestoreCategory() throws {
        let app = launchTestApp()
        let name = try createCustomCategory(in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Категория \(name) не найдена в каталоге")
        makeHittable(row, in: app)
        guard let archiveSwipe = revealSwipe(row, edge: .leading, expecting: "archiveButton", in: app) else {
            XCTFail("Свайп вправо не раскрыл кнопку «Архивировать» строки категории")
            return
        }
        archiveSwipe.tap()

        // Подтверждение архивации категории — оверлей (толерантен к обоим
        // вариантам выбора прошлых прогонов, как в exercise-ветке)
        let dialogTitle = app.staticTexts["Архивировать категорию?"]
        if dialogTitle.waitForExistence(timeout: 3) {
            let confirm = app.buttons["Архивировать"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Архивировать» диалога не найдена")
            confirm.tap()
        }

        // Категория исчезла из активного каталога
        XCTAssertTrue(
            row.waitForNonExistence(timeout: 10),
            "Категория не исчезла из каталога после архивации"
        )

        // Экран архива из TopAppBar. Только категория в архиве —
        // categoriesList показывается напрямую (вкладки рендерятся при
        // двух непустых коллекциях, ArchivedExercisesScreen.swift:68–71,
        // content:87–100)
        let archiveButton = app.buttons["Архив"]
        XCTAssertTrue(archiveButton.waitForExistence(timeout: 5), "Кнопка «Архив» не появилась в TopAppBar")
        archiveButton.tap()
        XCTAssertTrue(
            app.navigationBars["Архив"].waitForExistence(timeout: 5),
            "Экран архива не открылся"
        )

        let archivedRow = exerciseRow(name, in: app)
        XCTAssertTrue(archivedRow.waitForExistence(timeout: 10), "Категория не найдена в архиве")
        makeHittable(archivedRow, in: app)
        guard let restoreButton = revealSwipe(archivedRow, edge: .trailing, expecting: "restoreButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Вернуть» архивной категории")
            return
        }
        restoreButton.tap()

        // Возврат в каталог: ряд снова в сегменте «Категории»
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Кнопка «Назад» не найдена на экране архива")
        backButton.tap()
        XCTAssertTrue(
            row.waitForExistence(timeout: 10),
            "Восстановленная категория не вернулась в каталог"
        )
    }

    // MARK: - Секция 4 list-swipe-actions: свайпы строк (tasks.md 4.2)

    /// Главный экран: long-press строки записи меню больше не открывает
    /// (design D2), тап открывает детали (MainScreen.swift:295–298),
    /// trailing-свайп раскрывает «Изменить» и «Удалить»
    /// (MainScreen.swift:303–310), тап «Удалить» открывает алерт
    /// подтверждения (MainScreen.swift:238–258), «Отмена» сохраняет
    /// запись. Роль .destructive кнопки удаления
    /// (SwipeActionButtons.swift:33) XCUITest не экспортирует —
    /// проверяем подпись «Удалить»; роль видна статически в коде кнопки.
    @MainActor
    func testEntryRowSwipeActionsAndTapOpensDetails() throws {
        let app = launchTestApp()
        // Единственная запись в БД после сброса: строка ищется по имени
        // упражнения (UiTestConfigurator оставляет каталог, записи пусты)
        try createEntry(withExercise: "Отжимания", in: app)

        let row = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Строка записи не найдена на главном экране")
        makeHittable(row, in: app)

        // Long-press меню не открывает: ни контекстных пунктов, ни
        // свайп-кнопок, ни алерта удаления — экран не изменился
        row.press(forDuration: 1.1)
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "Long-press открыл меню: свайп-кнопка «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["Изменить"].firstMatch.waitForNonExistence(timeout: 1),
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
            app.navigationBars["Детали записи"].waitForExistence(timeout: 5),
            "Тап по строке не открыл детали записи"
        )
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Кнопка «Назад» не найдена на экране деталей")
        backButton.tap()

        // Trailing-свайп: «Изменить» + «Удалить» по a11y-идентификаторам
        let entryRow = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(entryRow.waitForExistence(timeout: 5), "Строка записи пропала после возврата из деталей")
        makeHittable(entryRow, in: app)
        XCTAssertNotNil(
            revealSwipe(entryRow, edge: .trailing, expecting: "editButton", in: app),
            "Свайп влево не раскрыл кнопку «Изменить» строки записи"
        )
        let deleteButton = app.buttons["deleteButton"].firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 2), "Свайп влево не раскрыл кнопку «Удалить» строки записи")
        XCTAssertEqual(deleteButton.label, "Удалить", "Кнопка удаления подписана «Удалить»")

        // Тап «Удалить» из свайпа открывает алерт подтверждения
        // (дельта list-swipe-actions: «Тап „Удалить“ из свайпа открывает
        // алерт удаления»); «Отмена» закрывает алерт — запись остаётся
        deleteButton.tap()
        let alert = app.alerts["Удалить запись?"]
        XCTAssertTrue(
            alert.waitForExistence(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления записи"
        )
        let cancel = alert.buttons["Отмена"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3), "Кнопка «Отмена» алерта удаления не найдена")
        cancel.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "Алерт не закрылся после «Отмены»")
        XCTAssertTrue(
            entryRow.waitForExistence(timeout: 5),
            "Отмена алерта удаления удалила запись"
        )
    }

    /// Тап «Удалить» из свайпа строки записи + подтверждение в алерте —
    /// запись удаляется и исчезает из списка (confirm-ветка алерта;
    /// cancel-ветка — в testEntryRowSwipeActionsAndTapOpensDetails,
    /// образец confirm-ветки — testDeleteCategorySwipeConfirmRemovesRow).
    @MainActor
    func testEntryRowSwipeDeleteConfirmRemovesRow() throws {
        let app = launchTestApp()
        // Единственная запись в БД после сброса: строка ищется по имени
        // упражнения (UiTestConfigurator оставляет каталог, записи пусты)
        try createEntry(withExercise: "Отжимания", in: app)

        let entryRow = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(entryRow.waitForExistence(timeout: 10), "Строка записи не найдена на главном экране")
        makeHittable(entryRow, in: app)
        guard let deleteButton = revealSwipe(entryRow, edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки записи")
            return
        }
        deleteButton.tap()

        let alert = app.alerts["Удалить запись?"]
        XCTAssertTrue(
            alert.waitForExistence(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления записи"
        )
        let confirm = alert.buttons["Удалить"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Удалить» алерта не найдена")
        confirm.tap()

        XCTAssertTrue(
            entryRow.waitForNonExistence(timeout: 10),
            "Запись не исчезла из списка после подтверждения удаления"
        )
    }

    /// Состав свайпов строки каталога упражнений (design D3,
    /// ExerciseListItemRow.swift:30–37): кастомное — trailing «Удалить» +
    /// «Изменить» и leading «Архивировать»; стандартное — только leading
    /// (trailing не подключается). Тап по строке каталога ничего не
    /// открывает — закрывает раскрытый свайп.
    @MainActor
    func testExerciseRowSwipeComposition() throws {
        let app = launchTestApp()
        let customName = try createCustomExercise(in: app)

        // Кастомное: trailing «Удалить» + «Изменить»
        let customRow = exerciseRow(customName, in: app)
        XCTAssertTrue(customRow.waitForExistence(timeout: 10), "Упражнение \(customName) не найдено в каталоге")
        makeHittable(customRow, in: app)
        XCTAssertNotNil(
            revealSwipe(customRow, edge: .trailing, expecting: "deleteButton", in: app),
            "Свайп влево не раскрыл кнопку «Удалить» кастомного упражнения"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForExistence(timeout: 2),
            "Свайп влево не раскрыл кнопку «Изменить» кастомного упражнения"
        )
        customRow.tap()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        XCTAssertNotNil(
            revealSwipe(customRow, edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» кастомного упражнения"
        )

        // Стандартное: trailing не подключён, leading «Архивировать»
        let standardRow = exerciseRow("Скакалка", in: app)
        XCTAssertTrue(standardRow.waitForExistence(timeout: 10), "Упражнение «Скакалка» не найдено в каталоге")
        makeHittable(standardRow, in: app)
        standardRow.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У стандартного упражнения есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 1),
            "У стандартного упражнения есть свайп «Изменить»"
        )
        XCTAssertNotNil(
            revealSwipe(standardRow, edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» стандартного упражнения"
        )
    }

    /// «Последний активный» элемент каталога (ExerciseListItemRow.swift:25–37,
    /// ExercisesScreen.swift:501–503): после архивации всех прочих
    /// упражнений у кастомного остаётся только свайп «Изменить» —
    /// «Удалить» и «Архивировать» скрыты (prevent-from-archiving-all).
    /// Прочие упражнения архивируются leading-свайпом.
    @MainActor
    func testLastActiveCustomExerciseHasOnlyEditSwipe() throws {
        let app = launchTestApp()
        let name = try createCustomExercise(in: app)
        archiveAllRows(
            except: name,
            rowFormat: "(label CONTAINS 'повторы' OR label CONTAINS 'длительность')",
            overlayTitle: "Архивировать упражнение?",
            in: app
        )

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение \(name) не осталось в каталоге")
        makeHittable(row, in: app)
        XCTAssertNotNil(
            revealSwipe(row, edge: .trailing, expecting: "editButton", in: app),
            "Свайп влево не раскрыл кнопку «Изменить» последнего активного упражнения"
        )
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последнего активного упражнения «Удалить» должен быть скрыт"
        )
        row.tap()
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последнего активного упражнения «Архивировать» должен быть скрыт"
        )
    }

    /// «Последний активный» стандартное упражнение: свайпов нет вовсе —
    /// и trailing, и leading не подключены (ExerciseListItemRow.swift:40–48).
    @MainActor
    func testLastActiveStandardExerciseHasNoSwipes() {
        let app = launchTestApp()
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        archiveAllRows(
            except: "Скакалка",
            rowFormat: "(label CONTAINS 'повторы' OR label CONTAINS 'длительность')",
            overlayTitle: "Архивировать упражнение?",
            in: app
        )

        let row = exerciseRow("Скакалка", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение «Скакалка» не осталось в каталоге")
        makeHittable(row, in: app)
        row.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последнего активного упражнения есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 1),
            "У последнего активного упражнения есть свайп «Изменить»"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последнего активного упражнения есть свайп «Архивировать»"
        )
    }

    /// Состав свайпов строки категории через сегмент «Категории» каталога
    /// (design D3, ExercisesScreen.swift:408–412,
    /// CategoryListItemRow.swift:54–61): стандартная — только leading
    /// «Архивировать»; кастомная — trailing «Удалить»+«Изменить» и leading.
    @MainActor
    func testCategoryRowSwipeComposition() throws {
        let app = launchTestApp()
        let customName = try createCustomCategory(in: app)

        // Стандартная: trailing не подключён, leading «Архивировать»
        let standardRow = exerciseRow("Толкающие", in: app)
        XCTAssertTrue(standardRow.waitForExistence(timeout: 10), "Категория «Толкающие» не найдена")
        makeHittable(standardRow, in: app)
        standardRow.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У стандартной категории есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 1),
            "У стандартной категории есть свайп «Изменить»"
        )
        XCTAssertNotNil(
            revealSwipe(standardRow, edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» стандартной категории"
        )

        // Кастомная: trailing «Удалить» + «Изменить», leading «Архивировать»
        let customRow = exerciseRow(customName, in: app)
        XCTAssertTrue(customRow.waitForExistence(timeout: 10), "Категория \(customName) не найдена")
        makeHittable(customRow, in: app)
        XCTAssertNotNil(
            revealSwipe(customRow, edge: .trailing, expecting: "deleteButton", in: app),
            "Свайп влево не раскрыл кнопку «Удалить» кастомной категории"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForExistence(timeout: 2),
            "Свайп влево не раскрыл кнопку «Изменить» кастомной категории"
        )
        customRow.tap()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        XCTAssertNotNil(
            revealSwipe(customRow, edge: .leading, expecting: "archiveButton", in: app),
            "Свайп вправо не раскрыл кнопку «Архивировать» кастомной категории"
        )
    }

    /// Удаление категории, используемой в упражнении, — ошибка FK-защиты
    /// снекбаром без диалога (паритет Android: pre-check → снекбар
    /// «Эта категория уже используется в упражнении»). Удаление —
    /// trailing-свайп кастомной строки (design D3).
    @MainActor
    func testDeleteCategoryWithLinkedExerciseShowsError() throws {
        let app = launchTestApp()
        let categoryName = try createCustomCategory(in: app)
        // Упражнение в этой категории делает удаление невозможным (FK)
        try createCustomExercise(in: app, category: categoryName)

        selectCatalogSegment("Категории", in: app)
        let row = exerciseRow(categoryName, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Категория \(categoryName) не найдена")
        makeHittable(row, in: app)
        guard let deleteButton = revealSwipe(row, edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки категории")
            return
        }
        deleteButton.tap()

        let snackbar = app.staticTexts["Эта категория уже используется в упражнении"]
        XCTAssertTrue(snackbar.waitForExistence(timeout: 5), "Снекбар ошибки FK-защиты не показан")
        XCTAssertFalse(
            app.alerts["Удалить категорию?"].exists,
            "FK-защита должна показывать снекбар без диалога удаления"
        )
        XCTAssertTrue(
            row.waitForExistence(timeout: 5),
            "Категория с упражнением не должна удаляться"
        )
    }

    /// Happy-path удаления категории из свайпа (дельта list-swipe-actions:
    /// «Действия свайпа категории открывают те же алерты» — пара к
    /// testDeleteCategoryWithLinkedExerciseShowsError): trailing-свайп
    /// кастомной категории → «Удалить» → алерт «Удалить категорию?» →
    /// подтверждение «Удалить» → строка исчезла из каталога.
    @MainActor
    func testDeleteCategorySwipeConfirmRemovesRow() throws {
        let app = launchTestApp()
        let categoryName = try createCustomCategory(in: app)

        selectCatalogSegment("Категории", in: app)
        let row = exerciseRow(categoryName, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Категория \(categoryName) не найдена")
        makeHittable(row, in: app)
        guard let deleteButton = revealSwipe(row, edge: .trailing, expecting: "deleteButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Удалить» строки категории")
            return
        }
        deleteButton.tap()

        let alert = app.alerts["Удалить категорию?"]
        XCTAssertTrue(
            alert.waitForExistence(timeout: 5),
            "Тап «Удалить» из свайпа не открыл алерт удаления категории"
        )
        let confirm = alert.buttons["Удалить"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Удалить» алерта не найдена")
        confirm.tap()

        XCTAssertTrue(
            row.waitForNonExistence(timeout: 10),
            "Категория не исчезла из каталога после подтверждения удаления"
        )
    }

    /// «Последняя активная» кастомная категория: только свайп «Изменить» —
    /// «Удалить» и «Архивировать» скрыты (CategoryListItemRow.swift:49–61).
    /// Стандартные категории архивируются leading-свайпом.
    @MainActor
    func testLastActiveCustomCategoryHasOnlyEditSwipe() throws {
        let app = launchTestApp()
        let name = try createCustomCategory(in: app)
        archiveAllRows(
            except: name,
            rowFormat: "(label == 'Толкающие' OR label == 'Тянущие' OR label == 'Ноги' OR label == 'Кор' OR label == 'Кардио')",
            overlayTitle: "Архивировать категорию?",
            in: app
        )

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Категория \(name) не осталась в каталоге")
        makeHittable(row, in: app)
        XCTAssertNotNil(
            revealSwipe(row, edge: .trailing, expecting: "editButton", in: app),
            "Свайп влево не раскрыл кнопку «Изменить» последней активной категории"
        )
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последней активной категории «Удалить» должен быть скрыт"
        )
        row.tap()
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 3),
            "Свайп не закрылся после тапа по строке"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последней активной категории «Архивировать» должен быть скрыт"
        )
    }

    /// «Последняя активная» стандартная категория: свайпов нет вовсе.
    @MainActor
    func testLastActiveStandardCategoryHasNoSwipes() {
        let app = launchTestApp()
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        selectCatalogSegment("Категории", in: app)
        archiveAllRows(
            except: "Кардио",
            rowFormat: "(label == 'Толкающие' OR label == 'Тянущие' OR label == 'Ноги' OR label == 'Кор' OR label == 'Кардио')",
            overlayTitle: "Архивировать категорию?",
            in: app
        )

        let row = exerciseRow("Кардио", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Категория «Кардио» не осталась в каталоге")
        makeHittable(row, in: app)
        row.swipeLeft()
        XCTAssertTrue(
            app.buttons["deleteButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последней активной категории есть свайп «Удалить»"
        )
        XCTAssertTrue(
            app.buttons["editButton"].firstMatch.waitForNonExistence(timeout: 1),
            "У последней активной категории есть свайп «Изменить»"
        )
        row.swipeRight()
        XCTAssertTrue(
            app.buttons["archiveButton"].firstMatch.waitForNonExistence(timeout: 2),
            "У последней активной категории есть свайп «Архивировать»"
        )
    }

    /// Тап «Изменить» из свайпа открывает edit-экран (дельта
    /// list-swipe-actions: workouts-main-screen «Тап „Изменить“ из свайпа
    /// открывает редактирование», exercises-screen «Тап „Изменить“ из
    /// свайпа навигирует на edit-экран»): трейлинг-свайп строки записи —
    /// «Изменить запись» (RootView: onEditEntryClick → .entryCreate),
    /// строки каталога — «Изменить упражнение» (→ .exerciseCreate).
    /// При обрыве проводки колбэка (не тот id, потерянный замыкание)
    /// editButton остаётся видимой, но никуда не ведёт — этот тест
    /// ловит расхождение.
    @MainActor
    func testSwipeEditOpensEditScreens() throws {
        let app = launchTestApp()
        try createEntry(withExercise: "Отжимания", in: app)

        // Строка записи: trailing-свайп → «Изменить» → «Изменить запись»
        let entryRow = exerciseRow("Отжимания", in: app)
        XCTAssertTrue(entryRow.waitForExistence(timeout: 10), "Строка записи не найдена на главном экране")
        makeHittable(entryRow, in: app)
        guard let editEntryButton = revealSwipe(entryRow, edge: .trailing, expecting: "editButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Изменить» строки записи")
            return
        }
        editEntryButton.tap()
        XCTAssertTrue(
            app.navigationBars["Изменить запись"].waitForExistence(timeout: 5),
            "Тап «Изменить» из свайпа записи не открыл экран редактирования"
        )
        // Назад — по лейблу заголова предыдущего экрана: в навбаре формы
        // есть и trailing-кнопка «Настроить экран», firstMatch неоднозначен
        let backButton = app.navigationBars.buttons["Тренировки"]
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "Кнопка «Назад» не найдена на экране редактирования записи")
        backButton.tap()

        // Строка каталога: trailing-свайп → «Изменить» → «Изменить упражнение»
        let name = try createCustomExercise(in: app)
        let exerciseRowItem = exerciseRow(name, in: app)
        XCTAssertTrue(exerciseRowItem.waitForExistence(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(exerciseRowItem, in: app)
        guard let editExerciseButton = revealSwipe(exerciseRowItem, edge: .trailing, expecting: "editButton", in: app) else {
            XCTFail("Свайп влево не раскрыл кнопку «Изменить» строки каталога")
            return
        }
        editExerciseButton.tap()
        XCTAssertTrue(
            app.navigationBars["Изменить упражнение"].waitForExistence(timeout: 5),
            "Тап «Изменить» из свайпа упражнения не открыл экран редактирования"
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
    func testBackupExportImportRoundTrip() throws {
        let app = launchTestApp()

        // Данные для экспорта (кнопки экспорта/удаления скрыты при
        // пустой БД): гарантированно создаём запись с упражнением из
        // стандартного каталога (хелпер секции 5); launchTestApp форсирует
        // ru — имя каталога русское
        try createEntry(withExercise: "Отжимания", in: app)

        // Создание записи могло закрыть review-майлстоун: авто-запрос
        // оценки (~0.8 с после показа главного экрана) всплывает
        // СИСТЕМНЫМ диалогом App Store поверх контента и съедает тапы —
        // гасим его через SpringBoard (диалог не в дереве приложения).
        dismissReviewDialogIfPresent()

        // Экран «Данные приложения»: вкладка «Ещё» → кнопка списка
        tapTab("Ещё", in: app)
        let appDataButton = app.buttons["Данные приложения"]
        XCTAssertTrue(appDataButton.waitForExistence(timeout: 10), "Кнопка «Данные приложения» не найдена на экране «Ещё»")
        appDataButton.tap()
        XCTAssertTrue(
            app.navigationBars["Данные приложения"].waitForExistence(timeout: 5),
            "Экран «Данные приложения» не открылся"
        )

        // Экспорт: пикер сохранения с именем myworkouts-backup-*.json
        let exportButton = app.buttons["Создать резервную копию"]
        XCTAssertTrue(exportButton.waitForExistence(timeout: 10), "Кнопка «Создать резервную копию» не найдена")
        exportButton.tap()
        // Кнопка «Сохранить» появляется после дозагрузки remote-view листа
        // Files (до того в иерархии «Идет выполнение операции», тап по
        // ранней кнопке теряется при перерисовке) — ждём стабильности
        let saveButton = app.buttons["Сохранить"].firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 20), "Документ-пикер сохранения не открылся")
        XCTAssertTrue(
            waitForStableElement(saveButton, timeout: 15),
            "Кнопка «Сохранить» не стабилизировалась в документ-пикере"
        )
        saveButton.tap()

        // Успешный исход экспорта — алерт с одноразовым результатом
        assertSuccessAlert("Резервная копия создана", in: app)

        // Импорт: пикер файлов, экспортированный файл — в «Недавние»
        let restoreButton = app.buttons["Восстановить из резервной копии"]
        XCTAssertTrue(restoreButton.waitForExistence(timeout: 10), "Кнопка «Восстановить из резервной копии» не найдена")
        restoreButton.tap()

        let recents = app.buttons["Недавние"].firstMatch
        if recents.waitForExistence(timeout: 3) {
            recents.tap()
        }
        let backupFile = app.cells.containing(
            NSPredicate(format: "label CONTAINS %@", "myworkouts-backup")
        ).firstMatch
        XCTAssertTrue(backupFile.waitForExistence(timeout: 20), "Экспортированный файл myworkouts-backup не найден в пикере")
        backupFile.tap()

        // Успешный исход импорта — round-trip замкнулся
        assertSuccessAlert("Данные восстановлены из резервной копии", in: app)

        // Экран остался на месте (импорт без навигации)
        XCTAssertTrue(restoreButton.waitForExistence(timeout: 10), "Экран «Данные приложения» не отображается после импорта")
    }

    /// Ожидает алерт успешного исхода с заголовком [title] и закрывает его
    /// (паритет Toast Android-экрана: одноразовый результат).
    @MainActor
    private func assertSuccessAlert(_ title: String, in app: XCUIApplication) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "Алерт «\(title)» не показан")
        XCTAssertTrue(
            alert.staticTexts[title].waitForExistence(timeout: 5),
            "Заголовок алерта не «\(title)»: \(alert.label)"
        )
        alert.buttons.firstMatch.tap()
    }

    /// Закрывает системный диалог оценки App Store (запрос через
    /// `\.requestReview`, review-авто-запрос из счётчиков майлстоунов):
    /// диалог живёт в SpringBoard — из дерева приложения недоступен. На
    /// iOS 27 кнопка в иерархию SpringBoard не экспонируется (remote view),
    /// поэтому запрос быстро истекает; на версиях, где кнопка видна, диалог
    /// гасится. Под -uiTest авто-запрос гейтится в
    /// ReviewAutoRequestCoordinator — метод остаётся страховкой для ручных
    /// прогонов.
    @MainActor
    private func dismissReviewDialogIfPresent() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let notNow = springboard.buttons["Не сейчас"]
        if notNow.waitForExistence(timeout: 2) {
            notNow.tap()
        }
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
            _ = element.waitForExistence(timeout: 0.5)
        }
        return false
    }

    /// Кнопка вкладки таб-бара: на iPad iOS 27 плавающий таб-бар
    /// (`_UIFloatingTabBarItemCell`) не матчится запросом `app.tabBars`
    /// (automation type mismatch: legacy Button vs modern Cell) — фолбэк
    /// на поиск кнопки по всему дереву приложения. На iPhone обычный
    /// таб-бар находится запросом `app.tabBars` как раньше.
    @MainActor
    private func tabBarButton(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let tabBarItem = app.tabBars.buttons[title]
        if tabBarItem.exists {
            return tabBarItem
        }
        return app.buttons[title].firstMatch
    }

    /// Тап по вкладке таб-бара ([tabBarButton] учитывает iPad-вариант).
    @MainActor
    private func tapTab(_ title: String, in app: XCUIApplication) {
        let button = tabBarButton(title, in: app)
        XCTAssertTrue(
            button.waitForExistence(timeout: 5),
            "Вкладка «\(title)» не найдена в таб-баре"
        )
        button.tap()
    }

    /// Включает вкладку «Упражнения», если фильтр видимых табов (секция 6,
    /// настройка showExercisesTab, дефолт false) её скрыл: «Ещё» → тогл
    /// «Показать вкладку "Упражнения"» → вкладка появилась.
    @MainActor
    private func enableExercisesTabIfHidden(in app: XCUIApplication) {
        if tabBarButton("Упражнения", in: app).waitForExistence(timeout: 2) {
            return
        }
        tapTab("Ещё", in: app)
        let showToggle = app.buttons.containing(
            NSPredicate(format: "label CONTAINS %@", "Показать вкладку")
        ).firstMatch
        XCTAssertTrue(showToggle.waitForExistence(timeout: 5), "Тогл видимости вкладки упражнений не найден на экране «Ещё»")
        showToggle.tap()
        XCTAssertTrue(
            tabBarButton("Упражнения", in: app).waitForExistence(timeout: 5),
            "Вкладка «Упражнения» не появилась после тогла"
        )
    }

    /// Создание кастомного упражнения с уникальным именем-маркером:
    /// FAB «Добавить упражнение» → форма «Новое упражнение» → имя →
    /// «Сохранить» → возврат в каталог. [category] — выбираемая категория
    /// (параметр для FK-тестов: упражнение в конкретной категории).
    /// Возвращает имя упражнения.
    @MainActor
    private func createCustomExercise(in app: XCUIApplication, category: String = "Толкающие") throws -> String {
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)
        // Сегмент мог остаться «Категориями» после createCustomCategory
        selectCatalogSegment("Упражнения", in: app)

        let fab = app.buttons["Добавить упражнение"]
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "FAB «Добавить упражнение» не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новое упражнение"].waitForExistence(timeout: 5),
            "Экран создания упражнения не открылся"
        )

        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-ex-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)

        // Категория обязательна для canSave (паритет Android): дропдаун →
        // первая стандартная категория
        let categoryMenu = app.buttons["exercise_category_picker"]
        XCTAssertTrue(categoryMenu.waitForExistence(timeout: 5), "Поле выбора категории не найдено")
        categoryMenu.tap()
        let categoryItem = app.buttons[category]
        XCTAssertTrue(categoryItem.waitForExistence(timeout: 5), "Категория \(category) не найдена в меню")
        categoryItem.tap()

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        XCTAssertTrue(
            fab.waitForExistence(timeout: 10),
            "Возврат в каталог после сохранения не произошёл"
        )
        return name
    }

    /// Создание записи с указанным упражнением (паттерн
    /// testEntryCreateSmoke): вкладка «Тренировки» → FAB → выбор
    /// упражнения на экране выбора → подходы/повторы → «Сохранить».
    @MainActor
    private func createEntry(withExercise exerciseName: String, in app: XCUIApplication) throws {
        tapTab("Тренировки", in: app)

        let fab = app.buttons["Добавить тренировку"]
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "FAB «Добавить тренировку» не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая запись"].waitForExistence(timeout: 5),
            "Экран создания записи не открылся"
        )

        let exerciseMenu = app.buttons["entry_exercise_picker"]
        XCTAssertTrue(exerciseMenu.waitForExistence(timeout: 5), "Поле выбора упражнения не найдено")
        exerciseMenu.tap()

        let exerciseItem = app.buttons[exerciseName]
        XCTAssertTrue(exerciseItem.waitForExistence(timeout: 5), "Упражнение \(exerciseName) не найдено в списке экрана выбора")
        exerciseItem.tap()

        let setsField = app.textFields["Подходы"]
        XCTAssertTrue(setsField.waitForExistence(timeout: 5), "Поле «Подходы» не найдено")
        tapAndType(setsField, text: "1", in: app)

        let repsField = app.textFields["Повторы (обязательно)"]
        XCTAssertTrue(repsField.waitForExistence(timeout: 5), "Поле «Повторы» не найдено")
        tapAndType(repsField, text: "10", in: app)

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        XCTAssertTrue(
            app.buttons["Добавить тренировку"].waitForExistence(timeout: 10),
            "Возврат на главный список не произошёл"
        )
    }

    // MARK: - Хелперы свайпов (tasks.md 4.2)

    /// Ребро свайпа строки.
    private enum SwipeEdge {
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
    private func revealSwipe(_ row: XCUIElement, edge: SwipeEdge, expecting identifier: String, in app: XCUIApplication) -> XCUIElement? {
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

    /// Подтверждает оверлей архивации, если он показан: показ зависит от
    /// чекбокса «Больше не показывать» (живёт в БД) — толерантен к обоим
    /// вариантам (образец testArchiveThenRestoreExercise). После тапа по
    /// свайп-кнопке жест закрывается: «Архивировать» в дереве — только
    /// кнопка оверлея. [suppressNext] — при первом подтверждении включить
    /// чекбокс, чтобы массовая архивация шла без оверлея (флаг живёт
    /// до конца прогона); пропавший тогл не ломает подтверждение.
    @MainActor
    private func confirmArchiveOverlayIfPresent(title: String, suppressNext: inout Bool, in app: XCUIApplication) {
        guard app.staticTexts[title].waitForExistence(timeout: 2) else { return }
        if suppressNext {
            let dontShowAgain = app.switches["Больше не показывать"]
            if dontShowAgain.waitForExistence(timeout: 1) {
                dontShowAgain.tap()
            }
            suppressNext = false
        }
        let confirm = app.buttons["Архивировать"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "Кнопка «Архивировать» оверлея не найдена")
        confirm.tap()
        _ = app.staticTexts[title].waitForNonExistence(timeout: 5)
    }

    /// Архивирует все ряды каталога, кроме содержащих [keep] (leading-свайп
    /// → «Архивировать»): [rowFormat] — предикат лейбла ряда (упражнения —
    /// по лейблу типа измерения «повторы»/«длительность» в комбинированной
    /// a11y-подписи строки, категории — точные стандартные названия).
    /// Комбинированная строка экспонирует и дочерние тексты, поэтому
    /// «голые» подписи-суффиксы исключены предикатом; цель — самый верхний
    /// видимый кандидат, перед жестом перевычисляемый по точному лейблу:
    /// свайп по несвежему элементу после прокрутки попадает в чужой ряд.
    /// Кандидатов нет — остался только [keep]; видимых нет — прокрутка.
    /// Каталог должен быть на нужном сегменте.
    @MainActor
    private func archiveAllRows(except keep: String, rowFormat: String, overlayTitle: String, in app: XCUIApplication) {
        var suppressNext = true
        for _ in 0 ..< 60 {
            let matches = app.descendants(matching: .any).matching(
                NSPredicate(
                    format: "\(rowFormat) AND NOT label CONTAINS %@ AND NOT (label == 'повторы' OR label == 'длительность')",
                    keep
                )
            ).allElementsBoundByIndex
            if matches.isEmpty {
                break
            }
            let visible = matches.filter(\.isHittable)
            if visible.isEmpty {
                app.swipeUp()
                continue
            }
            let rowLabel = visible.first?.label ?? ""
            let candidate = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", rowLabel)
            ).firstMatch
            guard let archiveButton = revealSwipe(candidate, edge: .leading, expecting: "archiveButton", in: app) else {
                XCTFail("Свайп вправо не раскрыл «Архивировать» для ряда «\(rowLabel)»")
                return
            }
            archiveButton.tap()
            confirmArchiveOverlayIfPresent(title: overlayTitle, suppressNext: &suppressNext, in: app)
            let gone = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", rowLabel)
            ).firstMatch.waitForNonExistence(timeout: 10)
            XCTAssertTrue(gone, "Ряд «\(rowLabel)» не исчез из каталога после архивации")
        }
    }

    /// Переключение сегмента каталога «Упражнения»/«Категории» (segmented
    /// Picker, ExercisesScreen.swift:408–412).
    @MainActor
    private func selectCatalogSegment(_ title: String, in app: XCUIApplication) {
        let segment = app.segmentedControls.buttons[title]
        XCTAssertTrue(segment.waitForExistence(timeout: 5), "Сегмент «\(title)» не найден")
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
        XCTAssertTrue(fab.waitForExistence(timeout: 10), "FAB «Добавить категорию» не найден")
        fab.tap()
        XCTAssertTrue(
            app.navigationBars["Новая категория"].waitForExistence(timeout: 5),
            "Экран создания категории не открылся"
        )

        let nameField = app.textFields["Название"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Поле «Название» не найдено")
        let name = "uitest-cat-\(Int(Date().timeIntervalSince1970))"
        tapAndType(nameField, text: name, in: app)

        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Кнопка сохранения не найдена")
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: save)
        waitForExpectations(timeout: 5, handler: nil)
        tapSave(save, in: app)

        XCTAssertTrue(
            fab.waitForExistence(timeout: 10),
            "Возврат в каталог после сохранения категории не произошёл"
        )
        return name
    }
}
