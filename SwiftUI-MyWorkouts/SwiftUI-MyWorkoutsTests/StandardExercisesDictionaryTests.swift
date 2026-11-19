import SharedKit
import Testing

/// Тест 5.2 (tasks.md ios-convert, design D6 — отложенная верификация
/// фазы 3): словарь iosMain-резолва шаблона стандартных упражнений полон
/// (резолв локале-зависим — ru/en, названия непусты в обеих ветках).
/// Соответствие шаблона и резолва — по индексу: map в `StandardExercises.kt`
/// идёт по порядку шаблона. Сам резолв при отсутствующем ключе падает
/// checkNotNull'ом — краш теста и есть громкий сбой контракта словаря.
struct StandardExercisesDictionaryTests {
    /// Контракт набора: 13 позиций, без дублей ключей (паритет
    /// StandardExercisesTemplateTest).
    @Test("Шаблон содержит ровно 13 позиций без дублей ключей")
    func templateHasThirteenUniqueKeys() {
        let template = StandardExercisesTemplateKt.standardExercisesTemplate
        #expect(template.count == 13, "Контракт стандартного набора — 13 позиций")

        let keys = template.map { $0.nameKey as String }
        #expect(Set(keys).count == keys.count, "Ключи шаблона exercise_* без дублей")
    }

    /// Основная проверка 5.2: каждому ключу шаблона (по индексу) соответствует
    /// непустое название по локали в резолве (паритет map по порядку шаблона).
    @Test("Каждому ключу шаблона соответствует непустое название по локали в резолве — по индексу")
    func templateKeysResolveToNonEmptyLocalizedNamesByIndex() {
        let template = StandardExercisesTemplateKt.standardExercisesTemplate
        let resolved = StandardExercisesKt.standardExercises()

        #expect(resolved.count == template.count, "Резолв отображает шаблон по порядку — длины совпадают")
        for (index, item) in template.enumerated() where index < resolved.count {
            let name = resolved[index].name as String
            #expect(
                !name.isEmpty,
                "template[\(index)] «\(item.nameKey)»: название пустое"
            )
        }
    }

    /// Побочное подтверждение по-индексного соответствия: resolve копирует
    /// поля шаблона без переупорядочивания (category/measuredBy/iconNumber).
    @Test("Резолв сохраняет поля шаблона по индексу (category/measuredBy/iconNumber)")
    func resolvedPreservesTemplateFieldsByIndex() {
        let template = StandardExercisesTemplateKt.standardExercisesTemplate
        let resolved = StandardExercisesKt.standardExercises()

        for (index, item) in template.enumerated() where index < resolved.count {
            #expect(
                resolved[index].category == item.category,
                "template[\(index)] «\(item.nameKey)»: категория сохранена"
            )
            #expect(
                resolved[index].measuredBy === item.measuredBy,
                "template[\(index)] «\(item.nameKey)»: тип измерения сохранён"
            )
            #expect(
                resolved[index].iconNumber?.intValue == Int(item.iconNumber),
                "template[\(index)] «\(item.nameKey)»: номер иконки сохранён"
            )
        }
    }

    /// Дубли названий сломали бы каталог (prepopulate по имени-ключу
    /// категории + человекочитаемые названия без дублей).
    @Test("Резолв не содержит дублей названий")
    func resolvedNamesAreUnique() {
        let resolved = StandardExercisesKt.standardExercises()
        let names = resolved.map { $0.name as String }
        #expect(Set(names).count == names.count, "13 названий без дублей")
    }
}
