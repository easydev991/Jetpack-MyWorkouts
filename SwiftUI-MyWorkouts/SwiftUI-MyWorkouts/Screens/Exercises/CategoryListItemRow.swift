import SharedKit
import SwiftUI

/// ObjC-типдеф `Category` (objc/runtime.h, тянется Foundation/ObjectiveC)
/// конфликтует с SharedKit.Category в разрешении имён Swift — file-local
/// typealias снимает амбигуитет в явных аннотациях типов этого файла.
private typealias Category = SharedKit.Category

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
/// строки уже озвучивается) и название.
///
/// Свайпы вместо long-press меню (design D3, паритет `ExerciseListItemRow`):
/// состав и условия — общие `CatalogSwipeRow`
/// (Components/SwipeActionButtons.swift). Колбэки — optional с nil-дефолтом:
/// архивные списки переиспользуют строку без свайпов (design Non-Goals),
/// ребро подключается только при непустом составе — пустой `.swipeActions`
/// дал бы «пустой» жест. Подсветка строки при действии (паритет
/// `isSelected`) не переносится (visual-only).
struct CategoryListItemRow: View {
    /// SharedKit.Category явно: file-private typealias `Category` ниже по
    /// файлу делал тип свойства приватным у internal-структуры (ошибка
    /// компиляции), а квалификация снимает и амбигуитет с ObjC-типдефом
    let category: SharedKit.Category
    /// nil-колбэки — свайпы не подключены (переиспользование в «Архиве»).
    /// SharedKit.Category явно — по той же причине, что у `category`.
    var onEdit: ((SharedKit.Category) -> Void)?
    var onArchive: ((SharedKit.Category) -> Void)?
    var onDelete: ((SharedKit.Category) -> Void)?
    /// Строка — единственный активный элемент каталога: скрывает
    /// «Удалить» и «Архивировать» (паритет isLastActive).
    var isLastActive = false

    var body: some View {
        CatalogSwipeRow(
            item: category,
            isCustom: category.isCustom,
            isLastActive: isLastActive,
            onEdit: onEdit,
            onArchive: onArchive,
            onDelete: onDelete,
            archiveTitle: String(localized: .categoryListMenuArchive)
        ) {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(argb: category.colorArgb))
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(CategoryLabels.categoryLabel(category.name))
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
