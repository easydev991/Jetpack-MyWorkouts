import Foundation
import SharedKit

// MARK: - Маршруты (паритет Screen.kt)

/// Маршруты экранов приложения — enum-паритет всех 15 кейсов `Screen.kt`
/// (design D1): таб-маршруты + пуш-маршруты с path/query-аргументами.
/// Имена кейсов зеркалят имена Kotlin-object'ов; маршруты exercises-флоу —
/// реальные экраны секции 5, маршруты секции 6 (`overview`, `appearance`
/// и др.) объявлены сразу, контент — заглушки до своей секции (порядок
/// секций tasks.md — по зависимостям навигации).
enum Route: Hashable {
    case main
    case exercises
    case more
    case overview
    case overviewSettings
    case appearance
    case appData
    case entrySettings
    case archivedExercises
    /// Экран выбора упражнения для формы записи (exercise-picker-screen,
    /// design D1 — без аргументов, паритет `Screen.ExercisePicker`):
    /// результат выбора передаётся через `ExercisePickCoordinator` (D4).
    case exercisePicker
    /// `entry_create?entryId={entryId}`: `noEntryId` — создание, иначе
    /// редактирование записи (паритет Screen.EntryCreate).
    case entryCreate(entryId: Int64)
    /// `entry_detail/{entryId}` — детали записи.
    case entryDetail(entryId: Int64)
    /// `exercise_create?exerciseId={exerciseId}` (секция 5).
    case exerciseCreate(exerciseId: Int64)
    /// `exercise_detail/{exerciseId}` — детали упражнения (секция 3).
    case exerciseDetail(exerciseId: Int64)
    /// `category_create?categoryId={categoryId}` (секция 5).
    case categoryCreate(categoryId: Int64)

    /// Id «запись не передана» — режим создания (паритет
    /// `Screen.EntryCreate.NO_ENTRY_ID`).
    static let noEntryId: Int64 = -1

    /// Id «упражнение не передано» — режим создания (паритет
    /// `Screen.ExerciseCreate.NO_EXERCISE_ID`).
    static let noExerciseId: Int64 = -1

    /// Id «категория не передана» — режим создания (паритет
    /// `Screen.CategoryCreate.NO_CATEGORY_ID`).
    static let noCategoryId: Int64 = -1

    /// Route для навигации: создание записи (паритет
    /// `Screen.EntryCreate.createRoute()` с дефолтом NO_ENTRY_ID).
    static func entryCreateRoute() -> Route {
        .entryCreate(entryId: noEntryId)
    }

    /// Route для навигации: создание упражнения (паритет
    /// `Screen.ExerciseCreate.createRoute()`).
    static func exerciseCreateRoute() -> Route {
        .exerciseCreate(exerciseId: noExerciseId)
    }

    /// Route для навигации: создание категории (паритет
    /// `Screen.CategoryCreate.createRoute()`).
    static func categoryCreateRoute() -> Route {
        .categoryCreate(categoryId: noCategoryId)
    }
}
