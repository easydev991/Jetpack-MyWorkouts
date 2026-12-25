#if DEBUG
import Foundation
import OSLog
import SharedKit

/// Сидер состояния UI-тестов: готовит каталог и фикстуры через порт
/// репозитория по launch-аргументам вместо подготовки фикстур через UI
/// (формы создания, архивация свайпами). Работает только вместе с
/// `-uiTest` — после сброса БД `UiTestConfigurator`; порядок — сначала
/// создание, затем архивация: «оставить» может быть только что созданным
/// объектом.
///
/// Аргументы (`<имя>` — элемент argv сразу за флагом):
/// `-uiTestCreateCustomCategory <имя>`,
/// `-uiTestCreateCustomExercise <имя>` (категория —
/// `-uiTestCustomExerciseCategory <имя>`, без него первая стандартная),
/// `-uiTestCreateEntry <имя упражнения>` (1 подход, 10 повторов, дата с
/// точностью до минуты — как у сохранённой через форму),
/// `-uiTestArchiveAllExercisesExcept <имя>`,
/// `-uiTestArchiveAllCategoriesExcept <имя>`. Имена — как в БД: у
/// стандартных категорий это ключи (`PUSH`…`CARDIO`), не подписи каталога.
///
/// Имени «оставить» нет среди активных — архивация пропускается целиком
/// (защита от «заархивировать всё»). Сбой любой операции не фатален:
/// приложение стартует, UI-тест падает на своём якоре, причина — в логе.
@MainActor
enum UiTestSeeder {
    /// Бюджет сида: App.init блокирован до отдачи UI.
    private static let timeout: DispatchTimeInterval = .seconds(10)

    /// Цвет кастомной категории фиксирован: тесты его не проверяют.
    /// nonisolated: из фоновой задачи сида чтение main-actor-константы
    /// ждёт заблокированного main.
    private nonisolated static let categoryColorArgb = Int32(bitPattern: 0xFF69_F0AE)

    /// Канал завершения suspend-операций порта.
    private typealias Completion = @Sendable (Any?, (any Error)?) -> Void

    /// [repository] по умолчанию — корень процесса (резолв в теле, не в
    /// значении по умолчанию: то вычисляется в контексте вызывающего);
    /// явный репозиторий — для unit-тестов на in-memory БД.
    static func seedIfNeeded(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        repository: RoomWorkoutDataRepository? = nil
    ) {
        // Гейт здесь, а не в ядре: launchArg — main-actor-константа
        // UiTestConfigurator, из фоновой задачи ядро за ней ждало бы main
        guard arguments.contains(UiTestConfigurator.launchArg),
              let repository = repository ?? SwiftUI_MyWorkoutsApp.dependenciesForTesting?.repository else { return }
        let semaphore = DispatchSemaphore(value: 0)
        // detached: main заблокирован семафором, ядру сида нельзя хопать на него
        Task.detached {
            let messages = await seed(arguments: arguments, repository: repository)
            for message in messages {
                Log.uiTest.error("Сид UI-тестов: \(message, privacy: .public)")
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + timeout)
    }

    /// Применяет аргументы сида к [repository]; возвращает сообщения о
    /// сбоях для лога. Гейт `-uiTest` — в [seedIfNeeded]. Ядро целиком
    /// без main actor: вызывается из фоновой задачи при заблокированном main.
    nonisolated static func seed(
        arguments: [String],
        repository: RoomWorkoutDataRepository
    ) async -> [String] {
        var failures: [String] = []
        let now = Int64(Date().timeIntervalSince1970 * 1000)

        if let name = value(after: "-uiTestCreateCustomCategory", in: arguments) {
            await perform(&failures, "Категория «\(name)» не создана") { completion in
                repository.addCategory(name: name, colorArgb: categoryColorArgb, completionHandler: completion)
            }
        }
        if let name = value(after: "-uiTestCreateCustomExercise", in: arguments) {
            let categories: [SharedKit.Category] = await firstValues(of: repository.categories())
            // Категория — названная аргументом, без него — первая стандартная.
            // Названной нет среди активных — упражнение не создаётся: фикстура
            // не должна уйти «куда попало».
            let named = value(after: "-uiTestCustomExerciseCategory", in: arguments)
            let category: SharedKit.Category? = if let named {
                categories.first { $0.name == named }
            } else {
                categories.first(where: { !$0.isCustom })
            }
            if let category {
                let exercise = Exercise(
                    id: 0,
                    name: name,
                    category: category.name,
                    isCustom: true,
                    comment: nil,
                    createdAt: now,
                    measuredBy: .reps,
                    isArchived: false,
                    iconNumber: nil
                )
                await perform(&failures, "Упражнение «\(name)» не создано") { completion in
                    repository.addExercise(exercise: exercise, completionHandler: completion)
                }
            } else {
                failures.append(
                    named.map { "Упражнение «\(name)» не создано: категории «\($0)» нет среди активных" }
                        ?? "Упражнение «\(name)» не создано: в каталоге нет стандартной категории"
                )
            }
        }
        if let name = value(after: "-uiTestCreateEntry", in: arguments) {
            let exercises: [Exercise] = await firstValues(of: repository.exercises(query: ""))
            if let exercise = exercises.first(where: { $0.name == name }) {
                let entry = ExerciseEntry(
                    id: 0,
                    exerciseId: exercise.id,
                    workoutId: nil,
                    date: entryDate(now),
                    sets: 1,
                    reps: KotlinInt(int: 10),
                    weightKg: nil,
                    durationSec: nil,
                    comment: nil,
                    createdAt: now,
                    modifiedAt: now
                )
                await perform(&failures, "Запись «\(name)» не создана") { completion in
                    repository.addEntry(entry: entry, completionHandler: completion)
                }
            } else {
                failures.append("Запись «\(name)» не создана: упражнения нет в каталоге")
            }
        }
        if let keep = value(after: "-uiTestArchiveAllExercisesExcept", in: arguments) {
            let active: [Exercise] = await firstValues(of: repository.exercises(query: ""))
            await archiveAll(except: keep, active: active.map { ($0.id, $0.name) }, failures: &failures) { id, completion in
                repository.setArchived(id: id, isArchived: true, completionHandler: completion)
            }
        }
        if let keep = value(after: "-uiTestArchiveAllCategoriesExcept", in: arguments) {
            let active: [SharedKit.Category] = await firstValues(of: repository.categories())
            await archiveAll(except: keep, active: active.map { ($0.id, $0.name) }, failures: &failures) { id, completion in
                repository.setCategoryArchived(id: id, isArchived: true, completionHandler: completion)
            }
        }
        return failures
    }

    // MARK: - Приватно

    /// Элемент argv сразу за [flag]; флаг без значения — аргумент отсутствует.
    private nonisolated static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.endIndex else { return nil }
        return arguments[index + 1]
    }

    /// Дата записи — как у сохранённой через форму: дата + час:минута, без
    /// секунд и миллисекунд (entryDateMillis `EntryCreateViewModel`). Форма
    /// редактирования пересобирает дату тем же способом и сверяет с
    /// оригиналом: запись с датой «как есть» открылась бы «грязной».
    private nonisolated static func entryDate(_ now: Int64) -> Int64 {
        let calendar = Calendar.current
        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: Double(now) / 1000)
        )
        let seconds = calendar.date(from: components)?.timeIntervalSince1970 ?? 0
        return Int64(seconds * 1000)
    }

    /// Архивирует все активные, кроме [keep]. Имени «оставить» нет среди
    /// активных — каталог не трогаем: иначе остался бы пустым (или ядро
    /// урезало бы последнюю строку) — «заархивировать всё» маскировалось
    /// бы опечаткой в аргументе.
    private nonisolated static func archiveAll(
        except keep: String,
        active: [(id: Int64, name: String)],
        failures: inout [String],
        archive: (Int64, @escaping Completion) -> Void
    ) async {
        guard active.contains(where: { $0.name == keep }) else {
            failures.append("Архивация пропущена: «\(keep)» нет среди активных — иначе опустел бы весь каталог")
            return
        }
        for item in active where item.name != keep {
            await perform(&failures, "Архивация «\(item.name)» не выполнена") { completion in
                archive(item.id, completion)
            }
        }
    }

    /// Исход suspend-операции порта: failure приходит opaque-боксом
    /// Result, различает его `CoreOutcome`.
    private nonisolated static func perform(
        _ failures: inout [String],
        _ what: String,
        _ call: (@escaping Completion) -> Void
    ) async {
        let (value, error) = await withCheckedContinuation { continuation in
            call { value, error in
                continuation.resume(returning: (value, error))
            }
        }
        let outcome = CoreOutcome(error: error, outcome: value)
        if outcome.isFailure {
            failures.append("\(what): \(outcome.exceptionDescription)")
        }
    }

    /// Первый снимок потока каталога. Снимки `getAllExercises`/
    /// `getAllCategories` не годятся: их Result из Swift — opaque-бокс,
    /// список недоступен. Аналог `FlowCollectors.firstFlowValue`, но
    /// nonisolated: тот изолирован main actor, который на время сида
    /// заблокирован семафором. Поток не эмитил — пустой список.
    private nonisolated static func firstValues<T>(of flow: any Flow) async -> [T] {
        let value = await withCheckedContinuation { continuation in
            let collector = FlowFirstValueCollector()
            flow.collect(collector: collector) { _ in
                continuation.resume(returning: collector.didEmit ? collector.value : nil)
            }
        }
        return (value as? NSArray)?.compactMap { $0 as? T } ?? []
    }
}
#endif
