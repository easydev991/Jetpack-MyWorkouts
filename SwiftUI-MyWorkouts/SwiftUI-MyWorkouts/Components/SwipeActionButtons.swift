import SwiftUI

/// Кнопка «Изменить» для `.swipeActions` списков (design D3, образец —
/// SwiftUI-Days DaysEditButton). Заголовок — параметр: локализация в
/// вызывающем коде (`String(localized:)`), новых строк каталога нет
/// (design D5).
struct SwipeEditButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "pencil")
        }
        .accessibilityIdentifier("editButton")
    }
}

#Preview {
    SwipeEditButton(title: "Изменить") {}
}

/// Кнопка «Удалить» для `.swipeActions` списков (design D3, образец —
/// SwiftUI-Days DaysDeleteButton).
struct SwipeDeleteButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(
            title,
            systemImage: "trash",
            role: .destructive,
            action: action
        )
        .accessibilityIdentifier("deleteButton")
    }
}

#Preview {
    SwipeDeleteButton(title: "Удалить") {}
}

/// Кнопка «Архивировать» для `.swipeActions` списков упражнений и категорий
/// (design D3). Без destructive-роли и tint: архивация обратима из архива
/// и не является деструктивным действием; системный стандарт swipe-кнопки
/// без tint — серая заливка с белым текстом/иконкой (role/tint дали бы
/// красный/заданный цвет).
struct SwipeArchiveButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(
            title,
            systemImage: "archivebox",
            action: action
        )
        .accessibilityIdentifier("archiveButton")
    }
}

#Preview {
    SwipeArchiveButton(title: "Архивировать") {}
}

/// Кнопка «Вернуть» для `.swipeActions` списков архива (design D3,
/// образец — SwipeArchiveButton: обоснование отсутствия destructive-роли
/// и tint — в его doc-комментарии).
struct SwipeRestoreButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(
            title,
            systemImage: "tray.and.arrow.up",
            action: action
        )
        .accessibilityIdentifier("restoreButton")
    }
}

#Preview {
    SwipeRestoreButton(title: "Вернуть") {}
}

/// Общая композиция свайпов строки каталога (design D3, паритет старых
/// long-press меню): trailing «Удалить» + «Изменить» у кастомного, leading
/// «Архивировать» — у всех; у последнего активного «Удалить»/
/// «Архивировать» скрыты (`isLastActive`). Общая для `ExerciseListItemRow`
/// и `CategoryListItemRow` (паритет `ExerciseListItemRow.kt`/
/// `CategoryListItemRow.kt`). Ребро подключается только при непустом
/// составе — пустой `.swipeActions` дал бы «пустой» жест. Заголовки
/// «Изменить»/«Удалить» — общие ключи меню записи; заголовок
/// «Архивировать» — параметр (ключи у своих списков).
struct CatalogSwipeRow<Item, Content: View>: View {
    let item: Item
    var isCustom = false
    var isLastActive = false
    var onEdit: ((Item) -> Void)?
    var onArchive: ((Item) -> Void)?
    var onDelete: ((Item) -> Void)?
    let archiveTitle: String
    @ViewBuilder let content: () -> Content

    /// Состав trailing (только у кастомного: «Изменить» есть всегда).
    private var hasTrailingActions: Bool {
        isCustom && onEdit != nil
    }

    /// Состав leading («Архивировать» у всех, кроме последнего активного).
    private var hasLeadingActions: Bool {
        !isLastActive && onArchive != nil
    }

    var body: some View {
        if hasTrailingActions, hasLeadingActions {
            withLeadingSwipe(withTrailingSwipe(content()))
        } else if hasTrailingActions {
            withTrailingSwipe(content())
        } else if hasLeadingActions {
            withLeadingSwipe(content())
        } else {
            content()
        }
    }

    /// Trailing: порядок по образцу главного экрана (MainScreen) —
    /// «Удалить» первым, «Изменить» вторым.
    private func withTrailingSwipe(_ base: some View) -> some View {
        base.swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isLastActive, let onDelete {
                SwipeDeleteButton(title: String(localized: .entryListMenuDelete)) {
                    onDelete(item)
                }
            }
            if let onEdit {
                SwipeEditButton(title: String(localized: .entryListMenuEdit)) {
                    onEdit(item)
                }
            }
        }
    }

    private func withLeadingSwipe(_ base: some View) -> some View {
        base.swipeActions(edge: .leading, allowsFullSwipe: false) {
            if let onArchive {
                SwipeArchiveButton(title: archiveTitle) {
                    onArchive(item)
                }
            }
        }
    }
}

#Preview {
    List {
        CatalogSwipeRow(
            item: "Жим лёжа",
            isCustom: true,
            onEdit: { _ in },
            onArchive: { _ in },
            onDelete: { _ in },
            archiveTitle: "Архивировать",
            content: { Text("Жим лёжа") }
        )
        CatalogSwipeRow(
            item: "Приседания",
            isCustom: false,
            isLastActive: true,
            onArchive: { _ in },
            archiveTitle: "Архивировать",
            content: { Text("Приседания") }
        )
    }
}
