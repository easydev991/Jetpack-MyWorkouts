import SwiftUI

// MARK: - Иконка упражнения (паритет ui/icons/ExerciseIcon.kt)

/// Единый рендер иконки упражнения по номеру: `ExerciseIcons.record(for:)` +
/// вариант цвета по теме (`colorScheme` — паритет выбора по luminance
/// surface в Android-теме). Размер по умолчанию 24 (строки каталога),
/// пикер форм передаёт 28. ContentDescription нет — название упражнения
/// озвучивается рядом стоящим текстом строки (паритет
/// `contentDescription = null`). `nil`/неизвестный номер — ничего не
/// рисует, место не резервируется (тихий fallback).
struct ExerciseIconView: View {
    let iconNumber: Int?
    var size: CGFloat = 24

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let record = ExerciseIcons.record(for: iconNumber) {
            ExerciseVectorIcon(record: record, size: size, isDark: colorScheme == .dark)
        }
    }
}

// Отрисовка одной записи иконки: все контуры масштабируются из viewport

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Иконка есть") {
    HStack(spacing: 12) {
        ExerciseIconView(iconNumber: 13) // паритет ExerciseIcons.PULLUPS
        Text("Подтягивания").font(.body)
    }
    .padding(16)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Иконки нет") {
    HStack(spacing: 12) {
        ExerciseIconView(iconNumber: nil)
        Text("Без иконки").font(.body)
    }
    .padding(16)
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
