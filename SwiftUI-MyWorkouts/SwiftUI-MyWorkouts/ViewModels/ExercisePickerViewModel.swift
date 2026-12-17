import Foundation
import Observation
import SharedKit

/// ViewModel экрана выбора упражнения (exercise-picker-screen, паритет
/// ExercisePickerViewModel.kt, design D2): фильтрация по подстроке,
/// сортировка и отсечение архивных — в репозитории (`exercises(query)`),
/// VM — тонкий @Observable над реактивным потоком.
///
/// Смена запроса пере-подписывает поток: предыдущий коллектор
/// останавливается best-effort (прямой отмены collect из Swift без SKIE
/// нет), подписка с тем же коллектором создала бы двойную эмиссию. VM
/// создаётся LazyRouteVM на запись стека (design D1): новый инстанс —
/// пустой запрос, отдельного сброса не нужно.
@Observable
final class ExercisePickerViewModel {
    /// Поисковый запрос; экран передаёт изменения через [onQueryChange].
    private(set) var query = ""

    /// Каталог по текущему запросу (список — на стороне SQL).
    private(set) var exercises: [Exercise] = []

    /// `false` до первой (асинхронной) эмиссии Room — экран не считает
    /// каталог пустым (паритет `ExercisePickerUiState.isLoaded`).
    private(set) var isLoaded = false

    /// id выбранного на форме упражнения — галочка текущего выбора в
    /// списке; `nil` — на форме ничего не выбрано (design D4).
    let selectedExerciseId: Int64?

    private let repository: RoomWorkoutDataRepository
    private var collector: ReactiveFlowCollector?

    init(repository: RoomWorkoutDataRepository, initialSelectedId: Int64? = nil) {
        self.repository = repository
        self.selectedExerciseId = initialSelectedId
        subscribe(query: "")
    }

    deinit {
        collector?.isStopped = true
    }

    /// Обновляет поисковый запрос — каждое изменение пере-подписывает список.
    func onQueryChange(text: String) {
        guard text != query else { return }
        query = text
        subscribe(query: text)
    }

    // MARK: - Приватно

    /// Подписка на поток каталога по запросу: старый коллектор
    /// останавливается, эмиссии уходят в состояние на MainActor.
    private func subscribe(query: String) {
        collector?.isStopped = true
        let collector = ReactiveFlowCollector()
        self.collector = collector
        collector.onValue = { [weak self] value in
            guard let self else { return }
            exercises = (value as? NSArray) as? [Exercise] ?? []
            isLoaded = true
        }
        repository.exercises(query: query).collect(collector: collector) { _ in }
    }
}
