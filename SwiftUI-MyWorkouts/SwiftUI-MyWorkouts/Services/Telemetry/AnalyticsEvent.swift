import SharedKit

/// События аналитики (паритет sealed interface AnalyticsEvent): ровно
/// четыре типа — просмотр экрана, пользовательское действие, ошибка
/// приложения, авто-запрос review-флоу. Имена кейсов = имена Kotlin
/// data-классов. Словарь событий вложен в неймспейс AnalyticsEvent —
/// паритет единого Kotlin-файла AnalyticsEvent.kt (перечисления
/// AppScreen/UserActionType/AppErrorOperation/ReviewAutoRequestOutcome
/// в нём top-level, wire-значения кейсов при вложении не меняются).
enum AnalyticsEvent {
    /// Просмотр экрана (breadcrumbs навигации, design D3).
    case ScreenView(screen: AppScreen)

    /// Пользовательское действие (design D10); `value` — опциональное
    /// значение (SELECT_THEME — light/dark/system, TOGGLE_DYNAMIC_COLORS —
    /// on/off, TOGGLE_EXERCISES_TAB — show/hide).
    case UserAction(action: UserActionType, value: String?)

    /// Ошибка приложения (design D8: итоговая ошибка операции).
    case AppError(operation: AppErrorOperation, throwable: KotlinThrowable)

    /// Авто-запрос review-флоу (design D9); `errorType` — тип ошибки
    /// запуска SDK-флоу (ReviewErrorType из domain/review), заполнен
    /// только у исхода ERROR.
    case ReviewAutoRequest(outcome: ReviewAutoRequestOutcome, errorType: ReviewErrorType?)

    /// Экраны приложения для событий screen_view (паритет
    /// app/src/main/java/com/myworkouts/analytics/AnalyticsEvent.kt). Имена
    /// кейсов = имена Kotlin-констант = wire-значения (стабильные строки
    /// PascalCase, спека «Событийная модель аналитики»).
    enum AppScreen: String {
        case MainScreen
        case ExercisesScreen
        case MoreScreen
        case AppearanceScreen
        case AppDataScreen
        case ArchivedExercisesScreen
        case EntryCreateScreen
        case EntryDetailScreen
        case EntrySettingsScreen
        case ExercisePickerScreen
        case ExerciseCreateScreen
        case ExerciseDetailScreen
        case CategoryCreateScreen
        case OverviewScreen
        case OverviewSettingsScreen
    }

    /// Типы пользовательских действий для событий user_action (паритет
    /// AnalyticsEvent.kt). Имена кейсов — wire-значения UPPER_SNAKE_CASE
    /// (канон — design D10).
    enum UserActionType: String {
        case CREATE
        case EDIT
        case DELETE
        case ARCHIVE
        case UNARCHIVE
        case CREATE_CATEGORY
        case EDIT_CATEGORY
        case DELETE_CATEGORY
        case ARCHIVE_CATEGORY
        case UNARCHIVE_CATEGORY
        case CREATE_BACKUP
        case RESTORE_BACKUP
        case DELETE_ALL_DATA
        case OPEN_ENTRY_CREATE
        case OPEN_ENTRY_DETAIL
        case OPEN_EXERCISE_CREATE
        case OPEN_EXERCISE_DETAIL
        case OPEN_CATEGORY_CREATE
        case OPEN_OVERVIEW
        case SELECT_THEME
        case TOGGLE_DYNAMIC_COLORS
        case TOGGLE_EXERCISES_TAB
        case TOGGLE_ENTRY_FIELD_VISIBILITY
        case ENABLE_ALL_ENTRY_FIELDS
        case SELECT_OVERVIEW_TAB
        case SELECT_CATEGORIES_TAB
        case SELECT_STATS_PERIOD
        case SELECT_STATS_WINDOW
        case SELECT_STATS_CATEGORY
        case SELECT_RECORDS_MODE
        case SELECT_ACTIVITY_PERIOD
        case TOGGLE_OVERVIEW_TAB_VISIBILITY
        case ENABLE_ALL_OVERVIEW_TABS
        case SEND_FEEDBACK
    }

    /// Операции для событий app_error (паритет AnalyticsEvent.kt). Имена
    /// кейсов — wire-значения UPPER_SNAKE_CASE (канон — design D9;
    /// `CATEGORY_DELETE` переименован в `DELETE_CATEGORY`, прод-релиза нет).
    enum AppErrorOperation: String {
        case CREATE_BACKUP
        case RESTORE_BACKUP
        case DELETE_ALL_DATA
        case DELETE_EXERCISE
        case DELETE_CATEGORY
        case ARCHIVE_EXERCISE
        case ARCHIVE_CATEGORY
    }

    /// Исходы авто-запроса review-флоу для событий review_auto_request
    /// (паритет AnalyticsEvent.kt). Имена кейсов — wire-значения
    /// UPPER_SNAKE_CASE, отдельное строковое поле не вводится.
    enum ReviewAutoRequestOutcome: String {
        case SHOWN
        case ERROR
    }
}
