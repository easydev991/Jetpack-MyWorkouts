import Foundation
import Observation
import SharedKit

// MARK: - UiState (паритет ArchivedExercisesUiState.kt)

/// Вкладка экрана «Архив» (custom-categories): хранится в VM, НЕ
/// персистится между запусками приложения. Raw-значения — имена
/// Kotlin-констант (значение события аналитики — имя в lowercase).
enum ArchivedTab: String {
    /// Список архивных упражнений.
    case exercises = "EXERCISES"

    /// Список архивных категорий.
    case categories = "CATEGORIES"
}

/// UI State экрана «Архив» — паритет ArchivedExercisesUiState.kt:
/// Loading/Success БЕЗ Error-ветки — единственный источник — офлайн
/// Room-Flow. Пустое состояние вычисляется из списков на use site.
enum ArchivedExercisesUiState {
    /// Начальное состояние до первых эмиссий репозитория.
    case loading

    /// Загруженное состояние: архив упражнений + архив категорий + выбранная
    /// вкладка (списки отсортированы на стороне SQL).
    case success(ArchivedExercisesSuccessState)
}

/// Поля Success экрана «Архив» (зеркало ArchivedExercisesUiState.Success.kt).
struct ArchivedExercisesSuccessState {
    /// Список архивных упражнений (может быть пустым).
    var exercises: [Exercise] = []

    /// Список архивных категорий (может быть пустым).
    var categories: [SharedKit.Category] = []

    /// Выбранная вкладка (переживает пересоздание view, не персистится).
    var selectedTab: ArchivedTab = .exercises
}

// MARK: - ViewModel

/// ViewModel экрана «Архив» (exercises-archive + custom-categories) — паритет
/// ArchivedExercisesViewModel.kt, design D3: тонкий @Observable над
/// реактивными потоками ядра (НЕ разовые снимки). Восстановление
/// упражнения/категории автоматически убирает его из списка без ручного
/// refresh.
///
/// Выбранная вкладка хранится в VM; при опустошении выбранной вкладки
/// выравнивается на оставшуюся непустую (обе пусты — заглушка, таб не
/// трогается). Счётчики архива отдельно не подписываются — длины списков и
/// есть счётчики (design Decision 8).
@Observable
final class ArchivedExercisesViewModel {
    private(set) var uiState: ArchivedExercisesUiState = .loading

    private let repository: RoomWorkoutDataRepository
    private let analyticsProvider: AnalyticsProvider
    private let exercisesCollector = ReactiveFlowCollector()
    private let categoriesCollector = ReactiveFlowCollector()

    // Источники состояния (MainActor) — паритет combine(exercises, categories, tab).
    private var exercises: [Exercise] = []
    private var categories: [SharedKit.Category] = []
    private var selectedTab: ArchivedTab = .exercises
    private var exercisesLoaded = false
    private var categoriesLoaded = false

    init(
        repository: RoomWorkoutDataRepository,
        analyticsProvider: AnalyticsProvider
    ) {
        self.repository = repository
        self.analyticsProvider = analyticsProvider

        // Все свойства инициализированы — можно замыкать self.
        exercisesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.exercises = (value as? NSArray) as? [Exercise] ?? []
            self.exercisesLoaded = true
            refreshUiState()
        }
        repository.archivedExercises().collect(collector: exercisesCollector) { _ in }

        categoriesCollector.onValue = { [weak self] value in
            guard let self else { return }
            self.categories = (value as? NSArray) as? [SharedKit.Category] ?? []
            self.categoriesLoaded = true
            refreshUiState()
        }
        repository.archivedCategories().collect(collector: categoriesCollector) { _ in }
    }

    deinit {
        exercisesCollector.isStopped = true
        categoriesCollector.isStopped = true
    }

    /// Выбирает вкладку архива (тап по таб-бару). Аналитика — имя вкладки в
    /// value (канон OverviewViewModel.selectTab, custom-categories design D11).
    func selectTab(tab: ArchivedTab) {
        analyticsProvider.log(
            event: .UserAction(action: .SELECT_CATEGORIES_TAB, value: tab.rawValue.lowercased())
        )
        selectedTab = tab
        refreshUiState()
    }

    /// Восстанавливает упражнение из архива: setArchived(false); список
    /// обновляется сам реактивно. Исход молча не различается — восстановление
    /// инициируется одиночным тапом без алерта, ошибка маловероятна
    /// (offline Room; паритет unarchive).
    func unarchive(id: Int64) {
        analyticsProvider.log(event: .UserAction(action: .UNARCHIVE, value: nil))
        repository.setArchived(id: id, isArchived: false) { _, _ in }
    }

    /// Восстанавливает категорию из архива (паритет unarchiveCategory,
    /// custom-categories; отдельное действие — под категорию, design D11).
    func unarchiveCategory(id: Int64) {
        analyticsProvider.log(event: .UserAction(action: .UNARCHIVE_CATEGORY, value: nil))
        repository.setCategoryArchived(id: id, isArchived: false) { _, _ in }
    }

    // MARK: - Приватно

    /// Автовыбор оставшейся непустой вкладки при опустошении выбранной
    /// (паритет combine-логики Kotlin; обе пусты — заглушка, таб не
    /// трогается). Повторное выравнивание идемпотентно. Выравнивание
    /// оценивается только по обоим загруженным спискам — как combine
    /// Android, эмитящий лишь при паре эмиссий: иначе transient-состояние
    /// «категории пришли раньше» залипает.
    private func alignSelectedTab() {
        switch selectedTab {
        case .exercises:
            if exercises.isEmpty, !categories.isEmpty {
                selectedTab = .categories
            }
        case .categories:
            if categories.isEmpty, !exercises.isEmpty {
                selectedTab = .exercises
            }
        }
    }

    /// Успешное состояние собирается из списков; до первых эмиссий обоих
    /// потоков остаёмся в Loading (паритет initialValue stateIn).
    private func refreshUiState() {
        guard exercisesLoaded, categoriesLoaded else { return }
        alignSelectedTab()
        uiState = .success(ArchivedExercisesSuccessState(
            exercises: exercises,
            categories: categories,
            selectedTab: selectedTab
        ))
    }
}
