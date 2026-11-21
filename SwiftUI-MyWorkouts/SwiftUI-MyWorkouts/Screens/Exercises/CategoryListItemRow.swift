import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

// MARK: - Лейблы стандартных категорий (паритет ui/util/StandardCategoryLabels.kt)

/// Резолвит имя-ключ стандартной категории в ключ строкового ресурса
/// (`exercise_category_*`); `nil` — имя не из стандартного набора
/// (кастомная). Единственная связь «имя-ключ → label-ресурс» (паритет
/// `standardCategoryLabelResId`, контракт `StandardCategoriesTest`).
/// Хелпер живёт рядом со строкой списка (отдельного файла
/// `StandardCategoryLabels.swift` в списке файлов пакета нет); дропдаун
/// `ExerciseCreateScreen` и легенда статистики (секция 6) переиспользуют
/// `categoryLabel`.
func standardCategoryLabelKey(_ name: String) -> String? {
    switch name {
    case "PUSH": "exercise_category_push"
    case "PULL": "exercise_category_pull"
    case "LEGS": "exercise_category_legs"
    case "CORE": "exercise_category_core"
    case "CARDIO": "exercise_category_cardio"
    default: nil
    }
}

/// Отображаемое имя категории (паритет `categoryLabel` — единое для строки
/// списка, дропдауна выбора категории и легенды статистики): стандартная —
/// локализованный `exercise_category_*`, кастомная и неизвестная — имя
/// как есть.
func categoryLabel(_ name: String) -> String {
    guard let key = standardCategoryLabelKey(name) else { return name }
    return String(localized: String.LocalizationValue(key))
}

// MARK: - Строка списка категорий (паритет CategoryListItemRow.kt)

extension Color {
    /// ARGB (Int32 — паритет Kotlin `Category.colorArgb`) → SwiftUI Color.
    /// Генерация ARGB-цветов — `Utilities/CategoryColorGenerator.swift`
    /// (пакет 5.1); здесь — только отображение. `nonisolated`: чистая
    /// арифметика без состояния (прецедент CoreOutcome) — иначе MainActor-
    /// изоляция по умолчанию проекта рвёт передачу `Color.init(argb:)` как
    /// функции в не-isolated контексты (`Optional.map` в пикере цвета).
    nonisolated init(argb: Int32) {
        self.init(
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}

/// Строка списка категорий: круглый цветовой маркер 24
/// (`category.colorArgb`, без отдельного описания доступности — название
/// строки уже озвучивается) и название. Подсветка при открытом контекстном
/// меню (паритет `isSelected`) не переносится — iOS `.contextMenu` не даёт
/// колбэк открытия (visual-only отклонение, как у `ExerciseListItemRow`).
struct CategoryListItemRow: View {
    /// SharedKit.Category явно: file-private typealias `Category` ниже по
    /// файлу делал тип свойства приватным у internal-структуры (ошибка
    /// компиляции), а квалификация снимает и амбигуитет с ObjC-типдефом
    let category: SharedKit.Category

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(argb: category.colorArgb))
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(categoryLabel(category.name))
                .font(.body)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
