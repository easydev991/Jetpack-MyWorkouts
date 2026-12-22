import SwiftUI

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
            makeLeadingSwipeView(base: makeTrailingSwipeView(base: content()))
        } else if hasTrailingActions {
            makeTrailingSwipeView(base: content())
        } else if hasLeadingActions {
            makeLeadingSwipeView(base: content())
        } else {
            content()
        }
    }
}

private extension CatalogSwipeRow {
    /// Trailing: порядок по образцу главного экрана (MainScreen) —
    /// «Удалить» первым, «Изменить» вторым.
    func makeTrailingSwipeView(base: some View) -> some View {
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

    func makeLeadingSwipeView(base: some View) -> some View {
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
