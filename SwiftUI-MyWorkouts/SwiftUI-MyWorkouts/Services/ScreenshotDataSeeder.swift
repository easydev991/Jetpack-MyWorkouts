#if DEBUG
import Foundation
import SharedKit

/// Сидер demo-данных маркетплейс-скриншотов (tasks.md 10.1, порт фикстуры
/// `ScreenshotsTest.baseEntries` Android): 9 записей за 3 дня поверх
/// стандартного каталога. Запускается по launch-аргументу
/// `-screenshotSeed` (только прогон `make ios-screenshots`): сброс
/// `-uiTest` уже восстановил каталог, `importData` кладёт записи с
/// матчингом по имени — имена берутся из ядра тем же резолвом, что
/// сеет каталог (паритет Android: `R.string.exercise_*` в фикстуре).
///
/// Объёмы/порядок — паритет Android (`ScreenshotsTest.kt`); даты —
/// начало календарного дня N дней назад, `createdAt` — формула Android
/// (`начало вчера + index·60с`): внутри дня записи идут
/// обратно-хронологически, последняя выполненная вверху группы.
/// Запись «сегодня» в сид не входит — её создаёт сам сценарий
/// скриншот-теста (как в Android: форма → Сохранить), к кадрам Обзора
/// данные совпадают с `overviewEntries`.
@MainActor
enum ScreenshotDataSeeder {
    /// Launch-аргумент прогона скриншотов (дублируется в тесте и Snapfile-комментарии).
    static let launchArgument = "-screenshotSeed"

    static func seedIfNeeded() {
        guard ProcessInfo.processInfo.arguments.contains(launchArgument),
              let repository = SwiftUI_MyWorkoutsApp.dependenciesForTesting?.repository else { return }

        let calendar = Calendar.current
        let now = Date()
        // Начало календарного дня N дней назад (atStartOfDay-паритет:
        // сдвиг DST не уводит запись на соседний день)
        func daysAgoStart(_ days: Int) -> Date {
            let startOfToday = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: -days, to: startOfToday) ?? startOfToday
        }
        func millis(_ date: Date) -> Int64 {
            Int64(date.timeIntervalSince1970 * 1000)
        }
        let yesterdayStartMillis = millis(daysAgoStart(1))

        func entry(
            index: Int,
            exercise: String,
            daysAgo: Int,
            sets: Int32,
            reps: Int32? = nil,
            weightKg: Double? = nil,
            durationSec: Int32? = nil,
            comment: String? = nil
        ) -> BackupEntry {
            BackupEntry(
                exerciseName: exercise,
                date: millis(daysAgoStart(daysAgo)),
                sets: sets,
                reps: reps.map { KotlinInt(int: $0) },
                weightKg: weightKg.map { KotlinDouble(double: $0) },
                durationSec: durationSec.map { KotlinInt(int: $0) },
                comment: comment,
                createdAt: yesterdayStartMillis + Int64(index) * 60000
            )
        }

        // Тот же источник, что резолв каталога ядром
        // (NSLocale.preferredLanguages): язык комментариев сходится
        // с именами каталога
        let isEnglish = NSLocale.preferredLanguages.first?.hasPrefix("en") == true
        func loc(_ ru: String, _ en: String) -> String {
            isEnglish ? en : ru
        }
        // Комментарии — паритет localizedComment Android: язык прогона
        let plankComment = loc("добиваю пресс", "finishing off the core")
        let pushupsComment = loc("новый рекорд, мощно", "new personal record, felt strong")
        // Имена упражнений — из ядра (:shared): zip шаблона и резолва
        // строит nameKey → название (соответствие по индексу, см.
        // StandardExercisesDictionaryTests). Источник тот же, что сеет
        // каталог при первом старте (резолв по NSLocale.preferredLanguages),
        // — матчинг импорта по имени сходится с каталогом гарантированно,
        // своя копия словарей сидеру не нужна. Опечатка ключа из таблицы
        // шаблона (13 позиций) падает громко — локальным
        // preconditionFailure ниже (checkNotNull резолва страхует
        // полноту словарей ядра).
        let namesByKey = Dictionary(
            uniqueKeysWithValues: zip(
                StandardExercisesTemplateKt.standardExercisesTemplate,
                StandardExercisesKt.standardExercises()
            ).map { ($0.nameKey as String, $1.name as String) }
        )
        func exercise(_ nameKey: String) -> String {
            guard let name = namesByKey[nameKey] else {
                preconditionFailure("Нет имени каталога для ключа \(nameKey)")
            }
            return name
        }

        // baseEntries: 3 дня, 9 записей, все собственного веса; брусья —
        // две записи по 1 подходу, планка — запись на время
        let baseEntries: [BackupEntry] = [
            entry(index: 0, exercise: exercise("exercise_lunges"), daysAgo: 1, sets: 2, reps: 20),
            entry(index: 1, exercise: exercise("exercise_squats"), daysAgo: 1, sets: 4, reps: 15),
            entry(index: 2, exercise: exercise("exercise_pullups"), daysAgo: 2, sets: 2, reps: 6),
            entry(index: 3, exercise: exercise("exercise_australian_pullups"), daysAgo: 2, sets: 2, reps: 12),
            entry(index: 4, exercise: exercise("exercise_crunches"), daysAgo: 2, sets: 1, reps: 30),
            entry(index: 5, exercise: exercise("exercise_plank"), daysAgo: 2, sets: 1, durationSec: 45, comment: plankComment),
            entry(index: 6, exercise: exercise("exercise_pushups"), daysAgo: 3, sets: 1, reps: 20, comment: pushupsComment),
            entry(index: 7, exercise: exercise("exercise_bars"), daysAgo: 3, sets: 1, reps: 4),
            entry(index: 8, exercise: exercise("exercise_bars"), daysAgo: 3, sets: 1, reps: 4)
        ]

        let semaphore = DispatchSemaphore(value: 0)
        // ImportDataResult из Swift — opaque-бокс (прецедент
        // DatabaseInteropSmokeTests): исход читаем по ошибке/последствиям —
        // при неудаче каталог останется пустым и скриншот-тест упадёт на
        // якоре списка (Squats), что и есть сигнал сида.
        repository.importData(categories: [], exercises: [], entries: baseEntries) { _, _ in
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 10)
    }
}
#endif
