import Foundation

// MARK: - UiState (паритет CategoryCreateUiState.kt)

/// UI State экрана создания/редактирования категории (custom-categories,
/// design Decision 7). Текстовое поле хранит сырой ввод пользователя;
/// нормализация trim() — единая точка в save. let-модель: мутация — только
/// rebuild целого state (паритет Kotlin val-модели с copy()).
struct CategoryCreateUiState {
    /// Название категории — сырой ввод (`nil` — не тронуто).
    let name: String?

    /// Экран открыт с `categoryId != -1` (режим переименования) — в том
    /// числе пока категория ещё не загружена или не найдена.
    let isEditMode: Bool

    /// Есть изменения относительно стартовой линии — имя после trim ИЛИ
    /// цвет по значению (стартовая линия: в create — blank-имя и первый
    /// сгенерированный цвет, в edit — оригинал).
    let hasChanges: Bool

    /// Имя совпадает (trim + lowercase) с другой существующей категорией —
    /// активной или архивной; в edit-режиме сама редактируемая исключена.
    let isDuplicateName: Bool

    /// При открытии edit-режима категория отсутствует в БД — кнопка
    /// «Сохранить» недостижимо disabled (паттерн isExerciseMissing).
    let isCategoryMissing: Bool

    /// Признак провала последнего сохранения.
    let isSaveError: Bool

    /// Текущий цвет кружка пикера (`nil` — ещё не сгенерирован в create или
    /// не загружен в edit — плейсхолдер цвета темы).
    let colorArgb: Int32?

    init(
        name: String? = nil,
        isEditMode: Bool = false,
        hasChanges: Bool = false,
        isDuplicateName: Bool = false,
        isCategoryMissing: Bool = false,
        isSaveError: Bool = false,
        colorArgb: Int32? = nil
    ) {
        self.name = name
        self.isEditMode = isEditMode
        self.hasChanges = hasChanges
        self.isDuplicateName = isDuplicateName
        self.isCategoryMissing = isCategoryMissing
        self.isSaveError = isSaveError
        self.colorArgb = colorArgb
    }

    /// Вычисляемая доступность сохранения (паритет canSave): имя непустое,
    /// не дубликат; в edit-режиме — изменения относительно оригинала;
    /// isCategoryMissing — защитный guard. isSaveError НЕ входит в формулу —
    /// ошибка не блокирует кнопку, только показывается.
    var canSave: Bool {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        return !(trimmed?.isEmpty ?? true)
            && !isDuplicateName
            && (!isEditMode || hasChanges)
            && !isCategoryMissing
    }
}
