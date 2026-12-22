import SwiftUI

// MARK: - Пикер цвета категории (паритет CategoryColorPicker)

/// Пикер цвета: заголовок «Цвет», кнопка регенерации (правила спеки
/// `category-data` — в ViewModel) и кружок текущего цвета. Работает в обоих
/// режимах экрана — цвет виден до сохранения; `colorArgb == nil` —
/// нейтральный плейсхолдер (цвет ещё не сгенерирован/не загружен).
struct CategoryColorPicker: View {
    let colorArgb: Int32?
    let onRegenerateColorClick: () -> Void

    var body: some View {
        HStack {
            Text(String(localized: .categoryFieldColor))
            Spacer(minLength: 8)
            Button {
                onRegenerateColorClick()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .accessibilityLabel(String(localized: .categoryColorRegenerate))
            }
            Circle()
                .fill(colorArgb.map(Color.init(argb:)) ?? Color.secondary.opacity(0.4))
                .frame(width: 24, height: 24)
                .accessibilityLabel(String(localized: .categoryColorCurrent))
        }
    }
}
