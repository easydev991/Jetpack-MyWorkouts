import SwiftUI

// MARK: - Иконки пунктов Menu (паритет leadingIcon DropdownMenuItem)

/// Растеризованные иконки упражнений для пунктов `Menu` (entry-create-меню
/// выбора упражнения, паритет `leadingIcon` DropdownMenuItem в
/// EntryCreateFields.kt): системный пункт меню принимает только `Image`,
/// поэтому векторная отрисовка снапшотится `ImageRenderer` один раз на
/// пару (номер иконки, тема) и кэшируется на жизнь процесса. Палитра
/// иконок тёмная — в тёмной теме рендерится вариант из `darkSubstitutions`
/// (светлые подстановки), иначе пункты меню невидимы. `nil`/неизвестный
/// номер — `nil` (слот иконки не занимает места, паритет Android).
@MainActor
enum ExerciseMenuIcons {
    private static var cache: [Int: [Bool: UIImage]] = [:]

    /// Иконка для пункта меню или `nil` — опция без иконки. `isDark` —
    /// вариант палитры под текущую тему экрана.
    static func image(for iconNumber: Int?, isDark: Bool) -> UIImage? {
        guard let iconNumber else { return nil }
        if let cached = cache[iconNumber]?[isDark] {
            return cached
        }
        guard let record = ExerciseIcons.record(for: iconNumber) else { return nil }
        let renderer = ImageRenderer(content: ExerciseVectorIcon(record: record, size: 24, isDark: isDark))
        renderer.scale = 3
        let image = renderer.uiImage
        cache[iconNumber, default: [:]][isDark] = image
        return image
    }
}
