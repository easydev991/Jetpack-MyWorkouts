import SharedKit

// MARK: - UiState (паритет EntryCreateUiState.kt)

/// UI State экрана создания записи о выполнении. `canSave`/`hasUnsavedChanges`
/// вычисляемые (паритет formValid/canSave/hasUnsavedChanges). `date`/
/// `openMomentMillis` без дефолтов — задаёт `EntryCreateViewModel.initialState`
/// моментом открытия экрана. let-модель: мутация — только rebuild целого
/// state (паритет Kotlin val-модели с copy()).
struct EntryCreateUiState {
    let selectedExercise: Exercise?
    /// Текст поля «Подходы» (только цифры, префилл «1»).
    let setsText: String
    /// Текст поля «Повторы» (только для REPS-упражнений).
    let repsText: String
    /// Длительность в секундах (только для TIME-упражнений).
    let durationSec: Int32?
    /// Текст поля «Доп. вес» (дефолт «0» — без доп. веса, десятичный ввод).
    let weightText: String
    /// Поле веса изменено пользователем — предзаполнение его не тронет.
    let weightTouched: Bool
    /// Дата выполнения.
    let date: LocalDate
    /// Час/минута времени выполнения; на дне открытия позднее время клэмпится.
    let hour: Int32
    let minute: Int32
    /// Момент открытия экрана (epoch millis) — граница доступных даты/времени.
    let openMomentMillis: Int64
    let comment: String
    /// Признак провала последнего сохранения.
    let isSaveError: Bool
    /// Экран открыт с `entryId != noEntryId` — режим редактирования.
    let isEditMode: Bool
    /// Есть отличия формы от загруженной записи (edit-режим).
    let hasChanges: Bool
    let isEntryMissing: Bool
    // Видимость опциональных полей (entry-settings-screen).
    let isSetsFieldVisible: Bool
    let isWeightFieldVisible: Bool
    let isDateFieldVisible: Bool
    let isTimeFieldVisible: Bool
    let isCommentFieldVisible: Bool

    init(
        selectedExercise: Exercise? = nil,
        setsText: String = "1",
        repsText: String = "",
        durationSec: Int32? = nil,
        weightText: String = "0",
        weightTouched: Bool = false,
        date: LocalDate,
        hour: Int32 = 0,
        minute: Int32 = 0,
        openMomentMillis: Int64,
        comment: String = "",
        isSaveError: Bool = false,
        isEditMode: Bool = false,
        hasChanges: Bool = false,
        isEntryMissing: Bool = false,
        isSetsFieldVisible: Bool = true,
        isWeightFieldVisible: Bool = true,
        isDateFieldVisible: Bool = true,
        isTimeFieldVisible: Bool = true,
        isCommentFieldVisible: Bool = true
    ) {
        self.selectedExercise = selectedExercise
        self.setsText = setsText
        self.repsText = repsText
        self.durationSec = durationSec
        self.weightText = weightText
        self.weightTouched = weightTouched
        self.date = date
        self.hour = hour
        self.minute = minute
        self.openMomentMillis = openMomentMillis
        self.comment = comment
        self.isSaveError = isSaveError
        self.isEditMode = isEditMode
        self.hasChanges = hasChanges
        self.isEntryMissing = isEntryMissing
        self.isSetsFieldVisible = isSetsFieldVisible
        self.isWeightFieldVisible = isWeightFieldVisible
        self.isDateFieldVisible = isDateFieldVisible
        self.isTimeFieldVisible = isTimeFieldVisible
        self.isCommentFieldVisible = isCommentFieldVisible
    }

    /// Валидная форма: упражнение выбрано, подходы ≥ 1, типозависимое поле
    /// заполнено (паритет formValid).
    private var formValid: Bool {
        guard let exercise = selectedExercise, (Int32(setsText) ?? 0) >= 1 else { return false }
        if exercise.measuredBy === ExerciseMeasuredBy.reps {
            return Int32(repsText) != nil
        }
        return durationSec != nil
    }

    /// Режим создания — валидная форма; режим редактирования — форма и
    /// отличия от записи (паритет canSave).
    var canSave: Bool {
        formValid && (!isEditMode || hasChanges)
    }

    /// «Есть что терять» при закрытии без сохранения: вес сравнивается
    /// численно, дата/время не учитываются (паритет hasUnsavedChanges).
    var hasUnsavedChanges: Bool {
        isEditMode ? canSave : createModeChanges
    }

    private var createModeChanges: Bool {
        selectedExercise != nil ||
            Int32(setsText) != 1 ||
            !repsText.isEmpty ||
            durationSec != nil ||
            (Double(weightText) ?? 0) != 0 ||
            !comment.isEmpty
    }
}
