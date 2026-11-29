import Foundation

/// Лейблы стандартных категорий (namespace со static-функциями, паритет
/// DurationFormatter и ui/util/StandardCategoryLabels.kt): единое
/// «имя-ключ → локализованное имя» для строки списка категорий, дропдауна
/// выбора категории и легенды статистики.
enum CategoryLabels {
    /// Резолвит имя-ключ стандартной категории в ключ строкового ресурса
    /// (`exercise_category_*`); `nil` — имя не из стандартного набора
    /// (кастомная). Единственная связь «имя-ключ → label-ресурс» (паритет
    /// `standardCategoryLabelResId`, контракт `StandardCategoriesTest`).
    private static func standardCategoryLabelKey(_ name: String) -> String? {
        switch name {
        case "PUSH": "exercise_category_push"
        case "PULL": "exercise_category_pull"
        case "LEGS": "exercise_category_legs"
        case "CORE": "exercise_category_core"
        case "CARDIO": "exercise_category_cardio"
        default: nil
        }
    }

    /// Отображаемое имя категории (паритет `categoryLabel`): стандартная —
    /// локализованный `exercise_category_*`, кастомная и неизвестная — имя
    /// как есть.
    static func categoryLabel(_ name: String) -> String {
        guard let key = standardCategoryLabelKey(name) else { return name }
        return String(localized: String.LocalizationValue(key))
    }
}
