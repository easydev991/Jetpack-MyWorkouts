import SwiftUI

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
