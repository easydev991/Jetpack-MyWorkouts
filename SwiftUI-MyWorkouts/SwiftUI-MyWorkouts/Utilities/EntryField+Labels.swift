import SharedKit

// MARK: - Названия/подсказки полей (паритет DomainEnumLabels.kt)

extension EntryField {
    /// Ключ названия опционального поля формы записи (паритет
    /// `EntryField.labelResId`). Kotlin-enum импортируется классом —
    /// switch над ним не исчерпывающий без `default`.
    var labelKey: String {
        switch self {
        case .sets: "entry_visibility_sets_label"
        case .weight: "entry_visibility_weight_label"
        case .date: "entry_visibility_date_label"
        case .time: "entry_visibility_time_label"
        default: "entry_visibility_comment_label"
        }
    }

    /// Ключ подсказки под названием поля (`nil` — без подсказки; паритет
    /// `EntryField.hintResId`: у WEIGHT/COMMENT подсказки нет).
    var hintKey: String? {
        switch self {
        case .sets: "entry_visibility_sets_hint"
        case .date: "entry_visibility_date_hint"
        case .time: "entry_visibility_time_hint"
        default: nil
        }
    }
}
