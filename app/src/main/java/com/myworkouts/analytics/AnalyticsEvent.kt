package com.myworkouts.analytics

import com.myworkouts.domain.review.ReviewErrorType

/**
 * Экраны приложения для событий screen_view. Имена enum-констант —
 * wire-значения (стабильные строки в PascalCase по маршрутам
 * `Screen.kt`, спека «Событийная модель аналитики»).
 */
enum class AppScreen {
    MainScreen,
    ExercisesScreen,
    MoreScreen,
    AppearanceScreen,
    AppDataScreen,
    ArchivedExercisesScreen,
    EntryCreateScreen,
    EntryDetailScreen,
    EntrySettingsScreen,
    ExercisePickerScreen,
    ExerciseCreateScreen,
    ExerciseDetailScreen,
    CategoryCreateScreen,
    OverviewScreen,
    OverviewSettingsScreen
}

/**
 * Типы пользовательских действий для событий user_action. Имена
 * enum-констант — wire-значения (стабильные строки UPPER_SNAKE_CASE,
 * канон — design D10).
 */
enum class UserActionType {
    CREATE,
    EDIT,
    DELETE,
    ARCHIVE,
    UNARCHIVE,
    CREATE_CATEGORY,
    EDIT_CATEGORY,
    DELETE_CATEGORY,
    ARCHIVE_CATEGORY,
    UNARCHIVE_CATEGORY,
    CREATE_BACKUP,
    RESTORE_BACKUP,
    DELETE_ALL_DATA,
    OPEN_ENTRY_CREATE,
    OPEN_ENTRY_DETAIL,
    OPEN_EXERCISE_CREATE,
    OPEN_EXERCISE_DETAIL,
    OPEN_CATEGORY_CREATE,
    OPEN_OVERVIEW,
    SELECT_THEME,
    TOGGLE_DYNAMIC_COLORS,
    TOGGLE_EXERCISES_TAB,
    TOGGLE_ENTRY_FIELD_VISIBILITY,
    ENABLE_ALL_ENTRY_FIELDS,
    SELECT_OVERVIEW_TAB,
    SELECT_CATEGORIES_TAB,
    SELECT_STATS_PERIOD,
    SELECT_STATS_WINDOW,
    SELECT_STATS_CATEGORY,
    SELECT_RECORDS_MODE,
    SELECT_ACTIVITY_PERIOD,
    TOGGLE_OVERVIEW_TAB_VISIBILITY,
    ENABLE_ALL_OVERVIEW_TABS,
    SEND_FEEDBACK
}

/**
 * Операции для событий app_error. Имена enum-констант — wire-значения
 * (стабильные строки UPPER_SNAKE_CASE, канон — design D9).
 * `CATEGORY_DELETE` переименован в `DELETE_CATEGORY` (унификация
 * формата `OPERATION_ENTITY`, prevent-from-archiving-all design
 * Decision 6; прод-релиза нет — wire-непрерывность не требуется).
 */
enum class AppErrorOperation {
    CREATE_BACKUP,
    RESTORE_BACKUP,
    DELETE_ALL_DATA,
    DELETE_EXERCISE,
    DELETE_CATEGORY,
    ARCHIVE_EXERCISE,
    ARCHIVE_CATEGORY
}

/**
 * Исходы авто-запроса review-флоу для событий review_auto_request.
 * Имена enum-констант — wire-значения (стабильные строки UPPER_SNAKE_CASE,
 * канон — `UserActionType`/`AppErrorOperation`), отдельное строковое поле
 * не вводится.
 */
enum class ReviewAutoRequestOutcome {
    SHOWN,
    ERROR
}

/**
 * События аналитики (спека «Событийная модель аналитики»): ровно четыре
 * типа — просмотр экрана, пользовательское действие, ошибка приложения,
 * авто-запрос review-флоу.
 */
sealed interface AnalyticsEvent {
    /**
     * Просмотр экрана (breadcrumbs навигации, design D3).
     *
     * @param screen экран, который просматривается
     */
    data class ScreenView(
        val screen: AppScreen
    ) : AnalyticsEvent

    /**
     * Пользовательское действие (design D10).
     *
     * @param action тип действия
     * @param value опциональное значение (SELECT_THEME — light/dark/system,
     * TOGGLE_DYNAMIC_COLORS — on/off, TOGGLE_EXERCISES_TAB — show/hide)
     */
    data class UserAction(
        val action: UserActionType,
        val value: String? = null
    ) : AnalyticsEvent

    /**
     * Ошибка приложения (design D8: итоговая ошибка операции).
     *
     * @param operation операция, в которой произошла ошибка
     * @param throwable исходное исключение
     */
    data class AppError(
        val operation: AppErrorOperation,
        val throwable: Throwable
    ) : AnalyticsEvent

    /**
     * Авто-запрос review-флоу (design D9): исход показа нативной формы
     * оценки. Номер milestone в событие не входит — wire-состав стабилен
     * и не зависит от внутренних счётчиков.
     *
     * @param outcome исход авто-запроса
     * @param errorType тип ошибки запуска SDK-флоу ([ReviewErrorType]
     * переиспользуется из `domain/review` — одна классификация ошибок на
     * домен и аналитику); заполнен только у исхода ERROR
     */
    data class ReviewAutoRequest(
        val outcome: ReviewAutoRequestOutcome,
        val errorType: ReviewErrorType? = null
    ) : AnalyticsEvent
}
