import SwiftUI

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
