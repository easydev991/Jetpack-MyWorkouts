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
