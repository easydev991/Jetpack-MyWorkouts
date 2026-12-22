import SwiftUI

// MARK: - Пикер иконки (паритет ExerciseIconPickerSection)

/// Секция выбора иконки: заголовок «Иконка», ячейка «Без иконки» и сетка
/// 19 иконок по номерам `ExerciseIcons`. Сетка — `LazyVGrid` с адаптивными
/// колонками (минимум 40 на ячейку, шаг 16), иконка 36×36. Выбор
/// переключается с анимацией; выбранная ячейка неактивна — повторный тап
/// ничего не делает. Работает и при создании, и при редактировании уже
/// выбранной иконки.
struct ExerciseIconPickerSection: View {
    let selectedIconNumber: Int?
    let onIconSelect: (Int?) -> Void

    /// Адаптивные колонки: минимум 40 на ячейку + 16 между ними.
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 40), spacing: 16, alignment: .leading)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: .exerciseFieldIcon))
                .font(.headline)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: columns, spacing: 16) {
                // Ячейки — Button (доступная активация VoiceOver, паритет
                // selectable-ячеек): стиль plain — без дефолтной подсветки.
                let isNoneSelected = selectedIconNumber == nil
                Button {
                    withAnimation { onIconSelect(nil) }
                } label: {
                    ExerciseIconPickerCell(
                        selected: isNoneSelected,
                        testId: "exercise_icon_picker_cell_none"
                    ) {
                        // Лейбл a11y — на самой иконке ячейки (паритет
                        // contentDescription у ячейки «Без иконки»).
                        Image(systemName: "slash.circle")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 36, height: 36)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(String(localized: .exerciseIconPickerNoIcon))
                    }
                }
                .buttonStyle(.plain)
                .disabled(isNoneSelected)

                ForEach(ExerciseIcons.records, id: \.number) { record in
                    let isSelected = selectedIconNumber == record.number
                    Button {
                        withAnimation { onIconSelect(record.number) }
                    } label: {
                        ExerciseIconPickerCell(
                            selected: isSelected,
                            testId: "exercise_icon_picker_cell_\(record.number)"
                        ) {
                            ExerciseIconView(iconNumber: record.number, size: 36)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Ячейка сетки иконок (паритет ExerciseIconPickerCell): иконка 36×36 с
    /// внутренним отступом 8; рамка поверх контента — RoundedRectangle радиус 8,
    /// выбранная — accent 2pt, остальные — сепаратор 1pt. Обводка поверх
    /// контента — layout не сдвигает. Радио-семантика: выбранные ячейки
    /// помечаются `.isSelected`, лейбл a11y несёт контент ячейки (паритет
    /// selectableGroup/Role.RadioButton + contentDescription «Без иконки»).
    private struct ExerciseIconPickerCell<Content: View>: View {
        let selected: Bool
        let testId: String
        @ViewBuilder let content: () -> Content

        var body: some View {
            content()
                .padding(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(
                            selected ? Color.accentColor : Color.secondary,
                            lineWidth: selected ? 2 : 1
                        )
                )
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier(testId)
        }
    }
}
