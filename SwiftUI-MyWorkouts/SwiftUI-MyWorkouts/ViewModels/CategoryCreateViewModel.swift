import Foundation
import Observation
import SharedKit

// MARK: - ViewModel

/// ViewModel экрана категории: создание (FAB вкладки «Категории»,
/// `categoryId == -1`) и обновление существующей (`categoryId != -1`) —
/// паритет CategoryCreateViewModel.kt, design D3.
///
/// Источник существующих имён — реактивное объединение активных и архивных
/// категорий: дубликат, созданный в другой сессии, ловится без пересоздания
/// экрана. В edit-режиме категория загружается по id из эмиссии того же
/// реактивного потока — в отличие от ExerciseCreateViewModel, боксинг
/// suspend-Result ядра здесь не мешает (списки вместо getCategory).
///
/// Цвет (custom-categories-color-change): в create стартовый цвет
/// генерируется при первой эмиссии списка категорий, в edit кружок
/// предзаполняется исходным colorArgb; onRegenerateColorClick регенерирует
/// от цветов всех известных категорий. Генератор — injectable seam (дефолт —
/// generateCategoryColor из Utilities/CategoryColorGenerator.swift со
/// случайным источником; тесты инжектят детерминированную заглушку).
@Observable
final class CategoryCreateViewModel {
    /// Id отсутствующей категории — режим создания (паритет
    /// `Screen.CategoryCreate.NO_CATEGORY_ID`).
    static let noCategoryId: Int64 = -1

    /// UI State экрана: состояние ввода формы. Сеттер — тестовый seam
    /// (паттерн EntryCreateViewModel/ExerciseCreateViewModel).
    var uiState: CategoryCreateUiState

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider
    private let categoryId: Int64
    private let categoryColorGenerator: ([Int32]) -> Int32

    /// Загруженная категория edit-режима: `nil` — режим создания.
    private var originalCategory: SharedKit.Category?

    /// Стартовая линия цвета для hasChanges: первый сгенерированный цвет
    /// в create / исходный colorArgb категории в edit.
    private var originalColorArgb: Int32?

    /// Снимок всех известных категорий (активные + архивные) для проверки
    /// уникальности имени.
    private var knownCategories: [SharedKit.Category] = []

    private var activeCategories: [SharedKit.Category] = []
    private var archivedCategories: [SharedKit.Category] = []

    /// Идёт сохранение: эмиссии списка категорий не пересчитывают
    /// derived-флаги — иначе переэмиссия Room с только что созданной
    /// категорией помечает её же имя дублем (вспышка ошибки под полем
    /// до закрытия экрана).
    private var isSaving = false

    private var activeLoaded = false
    private var archivedLoaded = false

    private let activeCollector = ReactiveFlowCollector()
    private let archivedCollector = ReactiveFlowCollector()

    init(
        repository: RoomWorkoutDataRepository,
        categoryId: Int64 = CategoryCreateViewModel.noCategoryId,
        analyticsProvider: AnalyticsProvider,
        categoryColorGenerator: @escaping ([Int32]) -> Int32 = {
            CategoryColorGenerator.generateCategoryColor(existingColors: $0, random: { Double.random(in: 0 ..< 1) })
        }
    ) {
        self.repository = repository
        self.categoryId = categoryId
        self.analyticsProvider = analyticsProvider
        self.categoryColorGenerator = categoryColorGenerator
        self.uiState = CategoryCreateUiState(isEditMode: categoryId != CategoryCreateViewModel.noCategoryId)

        // Все свойства инициализированы — можно замыкать self.
        activeCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.activeCategories = (value as? NSArray) as? [SharedKit.Category] ?? []
            self.activeLoaded = true
            consumeCategories()
        }
        repository.categories().collect(collector: activeCollector) { _ in }

        archivedCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.archivedCategories = (value as? NSArray) as? [SharedKit.Category] ?? []
            self.archivedLoaded = true
            consumeCategories()
        }
        repository.archivedCategories().collect(collector: archivedCollector) { _ in }
    }

    deinit {
        activeCollector.isStopped = true
        archivedCollector.isStopped = true
    }

    // MARK: - Ввод (паритет onXChange)

    /// Ввод названия; сбрасывает ошибку сохранения. Перепроверка дубликата
    /// выполняется по актуальному списку имён в updateState.
    func onNameChange(text: String) {
        updateState {
            CategoryCreateUiState(
                name: text,
                isEditMode: uiState.isEditMode,
                hasChanges: uiState.hasChanges,
                isDuplicateName: uiState.isDuplicateName,
                isCategoryMissing: uiState.isCategoryMissing,
                isSaveError: false,
                colorArgb: uiState.colorArgb
            )
        }
    }

    /// Регенерация цвета кружка (custom-categories-color-change): новый цвет
    /// от цветов всех известных категорий — активных и архивных. Сбрасывает
    /// ошибку сохранения (паттерн onXChange).
    func onRegenerateColorClick() {
        updateState {
            CategoryCreateUiState(
                name: uiState.name,
                isEditMode: uiState.isEditMode,
                hasChanges: uiState.hasChanges,
                isDuplicateName: uiState.isDuplicateName,
                isCategoryMissing: uiState.isCategoryMissing,
                isSaveError: false,
                colorArgb: generateColor()
            )
        }
    }

    // MARK: - Сохранение

    /// Сохраняет форму: в create-режиме — addCategory с trim()-именем и
    /// цветом пикера, в edit-режиме — updateCategory по id оригинала с
    /// актуальным цветом (транзакция обновляет и упражнения). Если цвет ещё
    /// не сгенерирован (имя введено раньше первой эмиссии — практически
    /// исключено), генерируется на месте. Исход проверяется реактивно (бокс
    /// kotlin.Result непрозрачен): create — количество известных категорий
    /// выросло; edit — у категории с id оригинала появилось новое имя.
    /// Успех → onSaved (навигация назад), провал → isSaveError; на время
    /// сохранения реактивный пересчёт производных флагов приостанавливается
    /// (isSaving).
    func save(onSaved: @escaping () -> Void) {
        guard uiState.canSave else { return }
        isSaving = true
        let original = originalCategory
        let name = uiState.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let colorArgb = uiState.colorArgb ?? generateColor()
        let knownCountBefore = knownCategories.count
        // CREATE_CATEGORY/EDIT_CATEGORY — по наличию оригинала; на вызове
        // операции (design D10, канон ExerciseCreateViewModel.save)
        let action = original != nil ? AnalyticsEvent.UserActionType.EDIT_CATEGORY : AnalyticsEvent.UserActionType.CREATE_CATEGORY
        analyticsProvider.log(event: .UserAction(action: action, value: nil))
        if let original {
            repository.updateCategory(id: original.id, newName: name, colorArgb: colorArgb) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    let combined = await self.firstKnownCategories()
                    if error == nil,
                       let combined,
                       combined.contains(where: { $0.id == original.id && $0.name == name }) {
                        onSaved()
                    } else {
                        self.finishSaveFailure()
                    }
                }
            }
        } else {
            repository.addCategory(name: name, colorArgb: colorArgb) { [weak self] _, error in
                Task { @MainActor in
                    guard let self else { return }
                    let combined = await self.firstKnownCategories()
                    if error == nil, let combined, combined.count > knownCountBefore {
                        onSaved()
                    } else {
                        self.finishSaveFailure()
                    }
                }
            }
        }
    }

    // MARK: - Приватно

    /// Генерирует цвет от цветов всех известных категорий (правила — спека
    /// category-data).
    private func generateColor() -> Int32 {
        categoryColorGenerator(knownCategories.map(\.colorArgb))
    }

    /// Свежий снимок объединённого списка (активные + архивные) — первые
    /// эмиссии обоих потоков (прецедент реактивной проверки исхода в
    /// EntryCreateViewModel.save).
    private func firstKnownCategories() async -> [SharedKit.Category]? {
        let active = await FlowCollectors.firstFlowValue(of: repository.categories())
        let archived = await FlowCollectors.firstFlowValue(of: repository.archivedCategories())
        guard let activeCategories = (active as? NSArray) as? [SharedKit.Category],
              let archivedList = (archived as? NSArray) as? [SharedKit.Category]
        else { return nil }
        return activeCategories + archivedList
    }

    /// Провал — экран остаётся открытым, реактивный пересчёт дублей
    /// восстанавливается (spec «Валидация уникальности»).
    private func finishSaveFailure() {
        isSaving = false
        uiState = CategoryCreateUiState(
            name: uiState.name,
            isEditMode: uiState.isEditMode,
            hasChanges: uiState.hasChanges,
            isDuplicateName: uiState.isDuplicateName,
            isCategoryMissing: uiState.isCategoryMissing,
            isSaveError: true,
            colorArgb: uiState.colorArgb
        )
    }

    /// Объединённая обработка эмиссий списков (паритет combine + collect
    /// Kotlin): известные категории, загрузка оригинала edit-режима,
    /// стартовый цвет create-режима, пересчёт derived-флагов. Запускается
    /// только после первых эмиссий обоих потоков — паритет combine.
    private func consumeCategories() {
        guard activeLoaded, archivedLoaded else { return }
        knownCategories = activeCategories + archivedCategories
        if categoryId != CategoryCreateViewModel.noCategoryId, originalCategory == nil {
            guard let found = knownCategories.first(where: { $0.id == categoryId }) else {
                // Категории нет — подсказка не нужна, кнопка недостижимо disabled
                uiState = CategoryCreateUiState(
                    name: uiState.name,
                    isEditMode: uiState.isEditMode,
                    hasChanges: uiState.hasChanges,
                    isDuplicateName: uiState.isDuplicateName,
                    isCategoryMissing: true,
                    isSaveError: uiState.isSaveError,
                    colorArgb: uiState.colorArgb
                )
                return
            }
            originalCategory = found
            originalColorArgb = found.colorArgb
            uiState = CategoryCreateUiState(
                name: found.name,
                isEditMode: uiState.isEditMode,
                hasChanges: uiState.hasChanges,
                isDuplicateName: uiState.isDuplicateName,
                isCategoryMissing: uiState.isCategoryMissing,
                isSaveError: uiState.isSaveError,
                colorArgb: found.colorArgb
            )
        } else if categoryId == CategoryCreateViewModel.noCategoryId, uiState.colorArgb == nil {
            // Create: стартовый цвет — при первой эмиссии (Room Flow эмитит
            // мгновенно — до интеракции пользователя); вход — цвета всех
            // известных категорий
            let generated = generateColor()
            originalColorArgb = generated
            uiState = CategoryCreateUiState(
                name: uiState.name,
                isEditMode: uiState.isEditMode,
                hasChanges: uiState.hasChanges,
                isDuplicateName: uiState.isDuplicateName,
                isCategoryMissing: uiState.isCategoryMissing,
                isSaveError: uiState.isSaveError,
                colorArgb: generated
            )
        }
        // Пересчёт hasChanges/isDuplicateName по актуальному списку; во
        // время сохранения пропускается — эмиссия с только что созданной
        // категорией иначе помечает её имя дублем
        if !isSaving {
            recomputeDerived()
        }
    }

    /// Единая точка мутации состояния (let-модель): замена state на
    /// пересобранный инстанс, затем пересчёт hasChanges (сравнением trim()-
    /// имени со стартовой линией, БЕЗ lowercase — он только в проверке
    /// уникальности, ИЛИ цвета по значению) и isDuplicateName (trim+
    /// lowercase по актуальному списку известных категорий, исключая саму
    /// редактируемую).
    private func updateState(rebuild: () -> CategoryCreateUiState) {
        uiState = rebuild()
        recomputeDerived()
    }

    /// Пересчёт производных флагов hasChanges/isDuplicateName (общая часть
    /// updateState и consumeCategories) — rebuild целого state.
    private func recomputeDerived() {
        let original = originalCategory
        let originalName = original?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let draftName = uiState.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalizedName = uiState.name?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let hasChanges = draftName != originalName || uiState.colorArgb != originalColorArgb
        let isDuplicateName = normalizedName.map { normalized in
            knownCategories.contains { existing in
                existing.id != original?.id
                    && existing.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }
        } ?? false
        uiState = CategoryCreateUiState(
            name: uiState.name,
            isEditMode: uiState.isEditMode,
            hasChanges: hasChanges,
            isDuplicateName: isDuplicateName,
            isCategoryMissing: uiState.isCategoryMissing,
            isSaveError: uiState.isSaveError,
            colorArgb: uiState.colorArgb
        )
    }
}
