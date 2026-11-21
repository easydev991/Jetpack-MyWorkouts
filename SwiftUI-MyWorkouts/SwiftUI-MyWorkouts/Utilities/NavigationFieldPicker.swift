import SwiftUI

// MARK: - Переиспользуемый пикер поля с пушем экрана выбора (13.1, design D10.1)

/// Опция пикера поля: значение-тег, отображаемый лейбл, опциональная
/// иконка пункта (паритет leadingIcon DropdownMenuItem — иконка перед
/// названием; `nil` — строка без иконки, слот не занимает).
struct FieldPickerOption<Option: Hashable> {
    let value: Option
    let label: String
    var icon: UIImage?
}

/// Пикер поля формы с пушем системного экрана выбора (утверждённый
/// владельцем вариант 4 прототипа 13.1, эталонный паттерн «Длительность»):
/// `Picker(.navigationLink)` — система сама пушит экран со списком опций
/// (или wheel для длинных наборов) с галочкой выбранного. Пустой выбор
/// показывает заглушку «Не выбрано»; nil-строка условная — существует,
/// только пока ничего не выбрано, поэтому после выбора заглушка исчезает
/// со списка опций (сброс на этих экранах не нужен: запись сбрасывается
/// удалением). Сохранение с заглушкой невозможно — валидация `canSave`
/// на стороне VM (`selectedExercise != nil` / `durationSec != nil` /
/// `categoryName != nil`).
///
/// Компонент без собственного оформления строки: внутри `Form`/`List`
/// рендерится системной строкой; на экранах с кастомной версткой
/// оборачивается в `OutlinedFieldBox` (паритет остальных полей формы).
struct NavigationFieldPicker<Option: Hashable>: View {
    /// Заголовок (лейбл строки в `Form`/пушнутого экрана; на кастомных
    /// экранах передаётся пустым — подпись даёт обёртка поля).
    let title: String
    @Binding var selection: Option?
    let options: [FieldPickerOption<Option>]

    /// Заглушка пустого состояния — условная nil-строка (см. выше).
    private let placeholder = String(localized: "field_not_selected")

    var body: some View {
        Picker(title, selection: selectionBinding) {
            if selection == nil {
                Text(placeholder).tag(Option?.none)
            }
            ForEach(options, id: \.value) { option in
                optionRow(option)
                    .tag(option.value as Option?)
            }
        }
        .pickerStyle(.navigationLink)
    }

    /// Строка опции: с иконкой (Label) или только текст.
    @ViewBuilder
    private func optionRow(_ option: FieldPickerOption<Option>) -> some View {
        if let icon = option.icon {
            Label {
                Text(option.label)
            } icon: {
                Image(uiImage: icon)
            }
        } else {
            Text(option.label)
        }
    }

    private var selectionBinding: Binding<Option?> {
        Binding(
            get: { selection },
            set: { selection = $0 }
        )
    }
}

#if DEBUG
#Preview("NavigationFieldPicker") {
    struct Demo: View {
        @State private var selection: String?
        var body: some View {
            Form {
                NavigationFieldPicker(
                    title: "Пример",
                    selection: Binding(get: { selection }, set: { selection = $0 }),
                    options: [
                        FieldPickerOption(value: "one", label: "Первый"),
                        FieldPickerOption(value: "two", label: "Второй")
                    ]
                )
            }
            .navigationTitle("Демо")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    return NavigationStack { Demo() }
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
