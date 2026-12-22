import SwiftUI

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
