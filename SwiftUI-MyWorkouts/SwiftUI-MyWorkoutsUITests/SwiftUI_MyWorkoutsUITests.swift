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
/// контекстное меню «Изменить/Архивировать/Удалить», снекбар
/// «Это упражнение уже используется в тренировках», меню архива
/// «Вернуть». Данные на симуляторе живут между прогонами — каждый тест
/// создаёт собственное упражнение с уникальным именем-маркером.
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
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в меню")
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
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в меню")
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
        XCTAssertTrue(pushups.waitForExistence(timeout: 5), "Упражнение «Отжимания» не найдено в меню")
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
    /// в тренировках», упражнение остаётся в списке).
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
        row.press(forDuration: 1.1)

        let deleteMenu = app.buttons["Удалить"]
        XCTAssertTrue(deleteMenu.waitForExistence(timeout: 5), "Пункт «Удалить» контекстного меню не найден")
        deleteMenu.tap()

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
    /// exercises-archive): архивация через контекстное меню с
    /// подтверждением, исчезновение из каталога, кнопка «Архив» в
    /// TopAppBar, экран архива, меню «Вернуть», возврат в каталог.
    @MainActor
    func testArchiveThenRestoreExercise() throws {
        let app = launchTestApp()
        let name = try createCustomExercise(in: app)

        let row = exerciseRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Упражнение \(name) не найдено в каталоге")
        makeHittable(row, in: app)
        row.press(forDuration: 1.1)

        let archiveMenu = app.buttons["Архивировать"]
        XCTAssertTrue(archiveMenu.waitForExistence(timeout: 5), "Пункт «Архивировать» контекстного меню не найден")
        archiveMenu.tap()

        // Подтверждение архивации — кастомный оверлей с чекбоксом
        // «Не показывать снова» (паритет ArchiveConfirmDialog; системный
        // .alert не принимает Toggle). Показ зависит от выбора прошлых
        // прогонов (живёт в БД) — тест толерантен к обоим вариантам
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
        archivedRow.press(forDuration: 1.1)

        let restoreMenu = app.buttons["Вернуть"]
        XCTAssertTrue(restoreMenu.waitForExistence(timeout: 5), "Пункт «Вернуть» контекстного меню не найден")
        restoreMenu.tap()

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
    /// «Сохранить» → возврат в каталог. Возвращает имя упражнения.
    @MainActor
    private func createCustomExercise(in app: XCUIApplication) throws -> String {
        enableExercisesTabIfHidden(in: app)
        tapTab("Упражнения", in: app)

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
        let categoryItem = app.buttons["Толкающие"]
        XCTAssertTrue(categoryItem.waitForExistence(timeout: 5), "Категория «Толкающие» не найдена в меню")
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
    /// упражнения в меню → подходы/повторы → «Сохранить».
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
        XCTAssertTrue(exerciseItem.waitForExistence(timeout: 5), "Упражнение \(exerciseName) не найдено в меню")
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
}
